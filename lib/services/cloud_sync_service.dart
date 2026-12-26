import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/app_models.dart';
import 'app_log.dart';
import 'clerk_auth_service.dart';
import '../platform/app_data_store.dart';
import '../platform/sync_stamp_store.dart';
import 'database_service.dart';
import 'security_service.dart';
import 'settings_sync_plan.dart';
import 'sync_stamp_service.dart';

class CloudSyncResult {
  final bool ok;
  final String message;

  /// Settings merged from the server, when the pull changed anything locally.
  /// The caller owns `AppSettings`, so the merge is handed back instead of
  /// being written from here.
  final AppSettings? settings;

  /// True when the server holds rows this device cannot open. Uploads of the
  /// encrypted tables are paused until the passphrase is entered, so a device
  /// that cannot read the ciphertext never overwrites it with plaintext.
  final bool needsPassphrase;

  /// Rows that were skipped because their text could not be encrypted.
  ///
  /// Non-zero means the round-trip was partial: those rows stayed on the
  /// device rather than being uploaded in the clear (#35).
  final int encryptionFailures;

  CloudSyncResult(
    this.ok,
    this.message, {
    this.settings,
    this.needsPassphrase = false,
    this.encryptionFailures = 0,
  });
}

/// What the account's encrypted rows look like to a candidate passphrase.
class RemoteEncryptionScan {
  const RemoteEncryptionScan({
    required this.ok,
    required this.message,
    this.sampleVerified = false,
    this.sampled = false,
    this.anyEncryptedRows = false,
  });

  /// False when the scan could not run (offline, signed out, no project).
  final bool ok;

  /// Why the scan could not run. Empty on success.
  final String message;

  /// Whether the account holds any ciphertext at all.
  final bool anyEncryptedRows;

  /// Whether a sampled ciphertext opened with the passphrase.
  final bool sampleVerified;

  /// Whether there was a sample to try at all.
  final bool sampled;
}

class CloudSyncService {
  /// Rows read per request. Supabase caps responses at 1000 rows by default,
  /// so we page through the table with Range headers.
  static const int pageSize = 500;

  /// True when the server may have more rows after a page of [rowsReturned].
  static bool hasMoreRows(int rowsReturned, {int page = pageSize}) =>
      rowsReturned >= page;

  /// First row index (0-based) for a page.
  static int pageOffset(int pageIndex, {int page = pageSize}) =>
      pageIndex * page;

  /// True when the local copy must be uploaded.
  /// A missing remote row always means "upload".
  static bool localIsNewer(int localUpdatedAt, int? remoteUpdatedAt) =>
      remoteUpdatedAt == null || localUpdatedAt > remoteUpdatedAt;

  /// True when the remote copy must be applied locally.
  /// A missing local row always means "download".
  static bool remoteIsNewer(int remoteUpdatedAt, int? localUpdatedAt) =>
      localUpdatedAt == null || remoteUpdatedAt > localUpdatedAt;

  /// Which copy wins when both sides carry the same stamp.
  ///
  /// Two devices can stamp the same millisecond. Letting the pull order decide
  /// would leave them disagreeing forever, so the row with the lexicographically
  /// greater id wins: every device computes the same answer from the same rows.
  static bool remoteWinsTie(String localId, String remoteId) =>
      remoteId.compareTo(localId) > 0;

  /// Whether a pulled row replaces the local one.
  ///
  /// A missing local row always applies. Equal stamps are settled by
  /// [remoteWinsTie] rather than by arrival order.
  static bool shouldApplyRemote({
    required int remoteUpdatedAt,
    required int? localUpdatedAt,
    required String localId,
    required String remoteId,
  }) {
    if (localUpdatedAt == null) return true;
    if (remoteUpdatedAt != localUpdatedAt) {
      return remoteUpdatedAt > localUpdatedAt;
    }
    return remoteWinsTie(localId, remoteId);
  }

  /// Key for the (date, hour) slot a journal entry occupies.
  static String entrySlotKey(String date, int hour) => '$date|$hour';

  /// Converts one server row into a local entry (decrypts text when E2EE is on).
  static JournalEntry entryFromRemote(
    Map<String, dynamic> row,
    AppSettings settings,
  ) {
    final deletedAt = (row['deleted_at'] as num?)?.toInt();
    final rawText = (row['text'] as String?) ?? '';
    String text;
    if (deletedAt != null) {
      text = '';
    } else if (settings.e2eeEnabled && settings.e2eePassphrase.trim().isNotEmpty) {
      text = SecurityService.decryptText(rawText, settings.e2eePassphrase);
    } else {
      text = rawText;
    }
    return JournalEntry(
      id: row['id'] as String,
      date: row['date'] as String,
      hour: (row['hour'] as num).toInt(),
      text: text,
      category: row['category'] as String? ?? 'عمل',
      mood: row['mood'] as String?,
      source: row['source'] as String? ?? JournalEntry.sourceUser,
      observedAt: (row['observed_at'] as num?)?.toInt(),
      goalId: row['goal_id'] as String?,
      updatedAt: (row['updated_at'] as num?)?.toInt() ?? 0,
      deletedAt: deletedAt,
    );
  }

  /// Prefixes the app has ever written for an encrypted text, oldest first.
  static const List<String> encryptedPrefixes = ['ENC::', 'ENC2::', 'ENC3::'];

  /// Whether a stored text is ciphertext rather than the user's words.
  ///
  /// ENC3 is the authenticated format added for #57; ENC and ENC2 are still
  /// readable, so the guard has to know all three.
  static bool looksEncrypted(String text) {
    for (final prefix in encryptedPrefixes) {
      if (text.startsWith(prefix)) return true;
    }
    return false;
  }

  /// Decides what a pulled text may become locally.
  ///
  /// Ciphertext is only written once it has been decrypted successfully. With
  /// no passphrase, or with a passphrase that does not open it, the row is
  /// refused outright: storing raw ciphertext would show the user garbage, and
  /// storing an error placeholder would overwrite their real text.
  static ({String? text, bool needsPassphrase}) guardPulledText(
    String raw,
    AppSettings settings,
  ) {
    if (!looksEncrypted(raw)) return (text: raw, needsPassphrase: false);
    final passphrase = settings.e2eePassphrase.trim();
    // The switch decides whether this device *writes* ciphertext. It does not
    // decide whether it can *read* what is already there: turning E2EE off
    // while the account holds encrypted rows used to make every one of them
    // unreadable and pin sync in needsPassphrase for good (#35).
    if (passphrase.isEmpty) {
      return (text: null, needsPassphrase: true);
    }
    final opened = SecurityService.decryptText(raw, passphrase);
    if (opened == SecurityService.failedDecryptMessage) {
      return (text: null, needsPassphrase: true);
    }
    return (text: opened, needsPassphrase: false);
  }

  /// [entryFromRemote] with the E2EE guard applied: a row whose text cannot be
  /// opened is refused instead of being stored as ciphertext.
  static ({JournalEntry? entry, bool needsPassphrase}) entryFromRemoteGuarded(
    Map<String, dynamic> row,
    AppSettings settings,
  ) {
    final deletedAt = (row['deleted_at'] as num?)?.toInt();
    if (deletedAt != null) {
      return (entry: entryFromRemote(row, settings), needsPassphrase: false);
    }
    final raw = (row['text'] as String?) ?? '';
    final guarded = guardPulledText(raw, settings);
    if (guarded.text == null) {
      return (entry: null, needsPassphrase: guarded.needsPassphrase);
    }
    final copy = Map<String, dynamic>.from(row)..['text'] = guarded.text;
    return (entry: entryFromRemote(copy, settings), needsPassphrase: false);
  }

  /// Counts the account's encrypted rows and tries the first one, without the
  /// network: [entryRows] and [sessionRows] are what [scanRemoteEncryption]
  /// fetched.
  ///
  /// Split out so the rule "a passphrase is only accepted when it opens a
  /// sample of what the account already holds" can be tested on rows the test
  /// encrypted itself.
  static RemoteEncryptionScan evaluateRemoteRows({
    required List<Map<String, dynamic>> entryRows,
    required List<Map<String, dynamic>> sessionRows,
    required String passphrase,
  }) {
    final pass = passphrase.trim();
    var anyEncrypted = false;
    String? sample;
    for (final row in entryRows) {
      final text = (row['text'] as String?) ?? '';
      if (!looksEncrypted(text)) continue;
      anyEncrypted = true;
      sample ??= text;
    }
    for (final row in sessionRows) {
      final text = (row['task_text'] as String?) ?? '';
      if (!looksEncrypted(text)) continue;
      anyEncrypted = true;
      sample ??= text;
    }
    var verified = false;
    if (sample != null && pass.isNotEmpty) {
      final opened = SecurityService.decryptText(sample, pass);
      verified = opened != SecurityService.failedDecryptMessage;
    }
    return RemoteEncryptionScan(
      ok: true,
      message: '',
      anyEncryptedRows: anyEncrypted,
      sampleVerified: verified,
      sampled: sample != null,
    );
  }

  /// Reads the account's rows and reports what a candidate passphrase opens.
  ///
  /// Used by the onboarding setup and by a passphrase change: both have to
  /// know whether the account holds ciphertext before they touch the secret
  /// store, and whether the passphrase in hand opens it.
  static Future<RemoteEncryptionScan> scanRemoteEncryption({
    required AppSettings settings,
    required String passphrase,
  }) async {
    final baseUrl = settings.supabaseUrl.trim().replaceAll(RegExp(r'/$'), '');
    final anonKey = settings.supabaseAnonKey.trim();
    if (baseUrl.isEmpty || anonKey.isEmpty) {
      return const RemoteEncryptionScan(
        ok: false,
        message: 'أضف رابط Supabase والمفتاح (Anon Key) من الإعدادات أولاً.',
      );
    }
    final accessToken = await ClerkAuthService.instance.sessionToken();
    if (ClerkAuthService.isConfigured && accessToken == null) {
      return const RemoteEncryptionScan(
        ok: false,
        message: 'سجّل الدخول بحسابك (Clerk) أولاً عشان نتحقق من كلمة المرور.',
      );
    }
    try {
      final headers = settings.supabaseHeaders(accessToken: accessToken);
      final userId = Uri.encodeComponent(settings.syncUserId);
      final entryFetch = await fetchAllRows(
        baseUrl,
        'saaty_entries?user_id=eq.$userId&select=id,text,updated_at',
        headers,
      );
      final entryRows = entryFetch.rows;
      if (entryRows == null) {
        return RemoteEncryptionScan(
          ok: false,
          message: entryFetch.missingTable
              ? 'جدول saaty_entries غير موجود على Supabase — نفّذ ملفات SQL الموجودة في مجلد supabase/migrations.'
              : 'تعذر قراءة السحابة. تأكد من الاتصال ومن تنفيذ ملفات مجلد supabase/migrations.',
        );
      }
      // A project that predates the sessions table has nothing to count there,
      // which is not an error for this check: the scan is a pre-flight
      // diagnostic and the sync's own step is what reports the table missing
      // (#130).
      final sessionFetch = await fetchAllRows(
        baseUrl,
        'saaty_pomodoro_sessions?user_id=eq.$userId'
            '&select=id,task_text,updated_at',
        headers,
      );
      final sessionRows = sessionFetch.rows ?? const <Map<String, dynamic>>[];
      return evaluateRemoteRows(
        entryRows: entryRows,
        sessionRows: sessionRows,
        passphrase: passphrase,
      );
    } catch (e, st) {
      logError('e2eeScan', e, st);
      return RemoteEncryptionScan(
        ok: false,
        message: connectionFailureMessage(e),
      );
    }
  }

  /// Converts one local entry into a server row (encrypts text when E2EE is on).
  ///
  /// Throws [E2eeEncryptionException] when the text must be encrypted and
  /// cannot be. Callers drop the row: a row that could not be encrypted must
  /// not travel in the clear.
  static Map<String, dynamic> entryToRemote(
    JournalEntry entry,
    AppSettings settings,
  ) {
    final json = entry.toCloudJson();
    json['deleted_at'] = entry.deletedAt;
    json['user_id'] = settings.syncUserId;
    if (entry.deletedAt != null) {
      // Tombstone: never keep the text on the server.
      json['text'] = '';
    } else if (settings.e2eeEnabled && settings.e2eePassphrase.trim().isNotEmpty) {
      json['text'] = SecurityService.encryptText(
        entry.text,
        settings.e2eePassphrase,
      );
    }
    return json;
  }

  /// Converts one server goal row into a local [Goal].
  static Goal goalFromRemote(Map<String, dynamic> row) {
    final rawMs = row['milestones'];
    final milestones = <GoalMilestone>[];
    if (rawMs is List) {
      for (final item in rawMs) {
        if (item is Map<String, dynamic>) {
          milestones.add(GoalMilestone.fromDbMap(item));
        }
      }
    }
    final loggedHours = (row['logged_hours'] as num?)?.toInt() ?? 0;
    final remoteLoggedMinutes = (row['logged_minutes'] as num?)?.toInt();
    final milestoneMinutes =
        milestones.fold<int>(0, (sum, m) => sum + m.spentMinutes);
    final effectiveMinutes = (remoteLoggedMinutes != null &&
            remoteLoggedMinutes > 0)
        ? (remoteLoggedMinutes > milestoneMinutes
            ? remoteLoggedMinutes
            : milestoneMinutes)
        : (loggedHours * 60 > milestoneMinutes
            ? loggedHours * 60
            : milestoneMinutes);
    return Goal(
      id: row['id'] as String,
      title: row['title'] as String? ?? 'هدف',
      category: row['category'] as String? ?? 'عمل',
      targetHours: (row['target_hours'] as num?)?.toInt() ?? 10,
      loggedHours: loggedHours,
      loggedMinutes: effectiveMinutes,
      deadline: row['deadline'] as String?,
      lastWorkedDate: row['last_worked_date'] as String?,
      milestones: milestones,
      updatedAt: (row['updated_at'] as num?)?.toInt() ?? 0,
      deletedAt: (row['deleted_at'] as num?)?.toInt(),
    );
  }

  /// Converts one server health row into a local [HealthLog].
  static HealthLog healthFromRemote(Map<String, dynamic> row) => HealthLog(
        date: row['date'] as String,
        sleepHours: (row['sleep_hours'] as num?)?.toDouble(),
        steps: (row['steps'] as num?)?.toInt() ?? 0,
        activityMinutes: (row['activity_minutes'] as num?)?.toInt() ?? 0,
        updatedAt: (row['updated_at'] as num?)?.toInt() ?? 0,
      );

  /// Resolves a pulled entry that would land on an occupied (date, hour) slot.
  ///
  /// `upsertEntry` clears the slot by hard-deleting whatever holds it, which
  /// loses the deletion: the other device would upload its row again on the
  /// next sync and the entry would come back. The loser becomes an empty
  /// tombstone instead, so the removal travels like any other change.
  static ({JournalEntry? winner, JournalEntry? tombstone})
      resolveJournalCollision({
    required JournalEntry incoming,
    required JournalEntry existing,
    required int now,
  }) {
    if (incoming.id == existing.id || existing.isDeleted) {
      return (winner: incoming, tombstone: null);
    }
    final incomingWins = shouldApplyRemote(
      remoteUpdatedAt: incoming.updatedAt,
      localUpdatedAt: existing.updatedAt,
      localId: existing.id,
      remoteId: incoming.id,
    );
    if (!incomingWins) return (winner: null, tombstone: null);
    return (
      winner: incoming,
      tombstone: existing.copyWith(text: '', deletedAt: now, updatedAt: now),
    );
  }

  /// Converts one local session into a server row (encrypts `task_text`).
  ///
  /// Throws [E2eeEncryptionException] on the same terms as [entryToRemote].
  static Map<String, dynamic> pomodoroToRemote(
    PomodoroSession session,
    AppSettings settings,
  ) {
    final row = session.toDbMap();
    row['user_id'] = settings.syncUserId;
    // The column is jsonb, so it takes the list itself rather than the string
    // SQLite stores.
    row['segments_json'] = session.segments.isEmpty
        ? null
        : session.segments.map((s) => s.toJson()).toList();
    row['is_manual'] = session.isManual;
    row['hard_mode'] = session.hardMode;
    if (session.isDeleted) {
      // Tombstone: never keep the task text on the server.
      row['task_text'] = '';
    } else if (settings.e2eeEnabled &&
        settings.e2eePassphrase.trim().isNotEmpty) {
      row['task_text'] = SecurityService.encryptText(
        session.taskText,
        settings.e2eePassphrase,
      );
    }
    return row;
  }

  /// Converts one server session row into a local [PomodoroSession], with the
  /// E2EE guard applied to `task_text`.
  static ({PomodoroSession? session, bool needsPassphrase}) pomodoroFromRemote(
    Map<String, dynamic> row,
    AppSettings settings,
  ) {
    final deletedAt = (row['deleted_at'] as num?)?.toInt();
    var taskText = (row['task_text'] as String?) ?? '';
    if (deletedAt == null) {
      final guarded = guardPulledText(taskText, settings);
      if (guarded.text == null) return (session: null, needsPassphrase: true);
      taskText = guarded.text!;
    } else {
      taskText = '';
    }
    return (
      session: PomodoroSession(
        id: row['id'] as String,
        date: row['date'] as String,
        startedAt: (row['started_at'] as num?)?.toInt() ?? 0,
        durationMinutes: (row['duration_minutes'] as num?)?.toInt() ?? 25,
        // No `?? 0`: a row written before the column has no planned length,
        // and inventing one would make a guess look like a measurement.
        plannedMinutes: (row['planned_minutes'] as num?)?.toInt(),
        // The telemetry fields, read the same way (#92). Postgres has no
        // implicit zero, so a pushed null comes back null, and a measured zero
        // comes back zero. Every fallback added here would turn "not measured"
        // into a measurement on the way in from the server.
        pauseCount: (row['pause_count'] as num?)?.toInt(),
        totalPauseSec: (row['total_pause_sec'] as num?)?.toInt(),
        awayCount: (row['away_count'] as num?)?.toInt(),
        awaySec: (row['away_sec'] as num?)?.toInt(),
        endedReason: row['ended_reason'] as String?,
        breakSkipped: (row['break_skipped'] as num?) == null
            ? null
            : (row['break_skipped'] as num).toInt() == 1,
        localHour: (row['local_hour'] as num?)?.toInt(),
        dayOfWeek: (row['day_of_week'] as num?)?.toInt(),
        energyRating: (row['energy_rating'] as num?)?.toInt(),
        telemetrySource: row['telemetry_source'] as String?,
        suggestedMinutes: (row['suggested_minutes'] as num?)?.toInt(),
        longestFocusSec: (row['longest_focus_sec'] as num?)?.toInt(),
        timeToFirstPauseSec: (row['time_to_first_pause_sec'] as num?)?.toInt(),
        sessionsTodayBefore: (row['sessions_today_before'] as num?)?.toInt(),
        focusMinutesTodayBefore:
            (row['focus_minutes_today_before'] as num?)?.toInt(),
        utcOffsetMin: (row['utc_offset_min'] as num?)?.toInt(),
        telemetryVersion: (row['telemetry_version'] as num?)?.toInt(),
        unfocusedSec: (row['unfocused_sec'] as num?)?.toInt(),
        platform: row['platform'] as String?,
        handoffCount: (row['handoff_count'] as num?)?.toInt(),
        goalId: row['goal_id'] as String?,
        milestoneId: row['milestone_id'] as String?,
        taskText: taskText,
        isManual: _asBool(row['is_manual']),
        xpEarned: (row['xp_earned'] as num?)?.toInt() ?? 0,
        hardMode: _asBool(row['hard_mode']),
        segments: decodePomodoroSegments(row['segments_json']),
        updatedAt: (row['updated_at'] as num?)?.toInt() ??
            (row['started_at'] as num?)?.toInt(),
        deletedAt: deletedAt,
      ),
      needsPassphrase: false,
    );
  }

  /// The sessions a pull should write, given what this device already holds.
  ///
  /// Pulling a session writes the session row and nothing else. The minutes a
  /// session earned travel on the goal row, so crediting them here as well
  /// would count the same focus twice on every device that pulls.
  static ({List<PomodoroSession> toWrite, bool needsPassphrase})
      planPomodoroPull({
    required List<Map<String, dynamic>> remoteRows,
    required List<PomodoroSession> localSessions,
    required AppSettings settings,
  }) {
    final localById = <String, PomodoroSession>{
      for (final session in localSessions) session.id: session,
    };
    final toWrite = <PomodoroSession>[];
    var needsPassphrase = false;
    for (final row in remoteRows) {
      final id = row['id'] as String?;
      if (id == null) continue;
      final remoteUpdatedAt = (row['updated_at'] as num?)?.toInt() ?? 0;
      if (!shouldApplyRemote(
        remoteUpdatedAt: remoteUpdatedAt,
        localUpdatedAt: localById[id]?.updatedAt,
        localId: id,
        remoteId: id,
      )) {
        continue;
      }
      final parsed = pomodoroFromRemote(row, settings);
      if (parsed.needsPassphrase) {
        needsPassphrase = true;
        continue;
      }
      toWrite.add(parsed.session!);
    }
    return (toWrite: toWrite, needsPassphrase: needsPassphrase);
  }

  /// Writes the sessions a pull decided on. Deliberately touches no goal.
  static Future<void> applyPomodoroPull(
    AppDataStore data,
    List<PomodoroSession> sessions,
  ) async {
    for (final session in sessions) {
      await data.insertPomodoroSession(session);
    }
  }

  /// Converts one local countdown into a server row.
  ///
  /// A tombstone keeps no title on the server, the same way a deleted entry
  /// keeps no text: the row exists to carry the delete, not the words.
  static Map<String, dynamic> countdownToRemote(
    Countdown countdown,
    AppSettings settings,
  ) {
    final row = countdown.toDbMap();
    row['user_id'] = settings.syncUserId;
    if (countdown.isDeleted) row['title'] = '';
    return row;
  }

  /// Converts one server countdown row into a local [Countdown].
  static Countdown countdownFromRemote(Map<String, dynamic> row) => Countdown(
        id: row['id'] as String,
        title: (row['title'] as String?) ?? '',
        date: (row['date'] as String?) ?? '',
        emoji: row['emoji'] as String?,
        position: (row['position'] as num?)?.toInt() ?? 0,
        updatedAt: (row['updated_at'] as num?)?.toInt() ?? 0,
        deletedAt: (row['deleted_at'] as num?)?.toInt(),
      );

  /// The countdowns a pull should write, given what this device already holds.
  /// The last-write-wins rule is the shared one, so a remote tombstone removes
  /// the local row exactly like a local delete travels the other way.
  static List<Countdown> planCountdownPull({
    required List<Map<String, dynamic>> remoteRows,
    required List<Countdown> localCountdowns,
  }) {
    final localById = <String, Countdown>{
      for (final countdown in localCountdowns) countdown.id: countdown,
    };
    final toWrite = <Countdown>[];
    for (final row in remoteRows) {
      final id = row['id'] as String?;
      if (id == null) continue;
      final remoteUpdatedAt = (row['updated_at'] as num?)?.toInt() ?? 0;
      if (!shouldApplyRemote(
        remoteUpdatedAt: remoteUpdatedAt,
        localUpdatedAt: localById[id]?.updatedAt,
        localId: id,
        remoteId: id,
      )) {
        continue;
      }
      toWrite.add(countdownFromRemote(row));
    }
    return toWrite;
  }

  /// Converts one local habit into a server row.
  ///
  /// A tombstone keeps no name on the server, the same way a deleted entry
  /// keeps no text: the row exists to carry the delete, not the words (#103).
  static Map<String, dynamic> habitToRemote(Habit habit, AppSettings settings) {
    final row = habit.toDbMap();
    row['user_id'] = settings.syncUserId;
    if (habit.isDeleted) row['name'] = '';
    return row;
  }

  /// Converts one server habit row into a local [Habit].
  static Habit habitFromRemote(Map<String, dynamic> row) => Habit(
        id: row['id'] as String,
        name: (row['name'] as String?) ?? '',
        emoji: row['emoji'] as String?,
        targetPerWeek: (row['target_per_week'] as num?)?.toInt() ?? 7,
        position: (row['position'] as num?)?.toInt() ?? 0,
        archivedAt: (row['archived_at'] as num?)?.toInt(),
        updatedAt: (row['updated_at'] as num?)?.toInt() ?? 0,
        deletedAt: (row['deleted_at'] as num?)?.toInt(),
      );

  /// The habits a pull should write, given what this device already holds.
  static List<Habit> planHabitPull({
    required List<Map<String, dynamic>> remoteRows,
    required List<Habit> localHabits,
  }) {
    final localById = <String, Habit>{
      for (final habit in localHabits) habit.id: habit,
    };
    final toWrite = <Habit>[];
    for (final row in remoteRows) {
      final id = row['id'] as String?;
      if (id == null) continue;
      final remoteUpdatedAt = (row['updated_at'] as num?)?.toInt() ?? 0;
      if (!shouldApplyRemote(
        remoteUpdatedAt: remoteUpdatedAt,
        localUpdatedAt: localById[id]?.updatedAt,
        localId: id,
        remoteId: id,
      )) {
        continue;
      }
      toWrite.add(habitFromRemote(row));
    }
    return toWrite;
  }

  /// Converts one local habit check-in into a server row.
  static Map<String, dynamic> habitCheckinToRemote(
    HabitCheckin checkin,
    AppSettings settings,
  ) {
    final row = checkin.toDbMap();
    row['user_id'] = settings.syncUserId;
    return row;
  }

  /// Converts one server check-in row into a local [HabitCheckin].
  static HabitCheckin habitCheckinFromRemote(Map<String, dynamic> row) =>
      HabitCheckin(
        id: row['id'] as String,
        habitId: (row['habit_id'] as String?) ?? '',
        date: (row['date'] as String?) ?? '',
        updatedAt: (row['updated_at'] as num?)?.toInt() ?? 0,
        deletedAt: (row['deleted_at'] as num?)?.toInt(),
      );

  /// The check-ins a pull should write. Same last-write-wins rule as every
  /// other row, so an un-tick travels as a tombstone in both directions.
  static List<HabitCheckin> planHabitCheckinPull({
    required List<Map<String, dynamic>> remoteRows,
    required List<HabitCheckin> localCheckins,
  }) {
    final localById = <String, HabitCheckin>{
      for (final checkin in localCheckins) checkin.id: checkin,
    };
    final toWrite = <HabitCheckin>[];
    for (final row in remoteRows) {
      final id = row['id'] as String?;
      if (id == null) continue;
      final remoteUpdatedAt = (row['updated_at'] as num?)?.toInt() ?? 0;
      if (!shouldApplyRemote(
        remoteUpdatedAt: remoteUpdatedAt,
        localUpdatedAt: localById[id]?.updatedAt,
        localId: id,
        remoteId: id,
      )) {
        continue;
      }
      toWrite.add(habitCheckinFromRemote(row));
    }
    return toWrite;
  }

  static bool _asBool(Object? value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    return false;
  }

  /// Reads every row of [pathAndQuery] in pages of [pageSize] using Range.
  ///
  /// The outcome is typed (#130). A table that is not on the project, a request
  /// that failed, and a table with no rows used to collapse into `null`
  /// together, so an absent table looked like an empty one and the sync called
  /// itself healthy while a whole table was never pulled.
  @visibleForTesting
  static Future<RemoteFetch> fetchAllRows(
    String baseUrl,
    String pathAndQuery,
    Map<String, String> headers, {
    http.Client? client,
  }) async {
    final rows = <Map<String, dynamic>>[];
    for (var pageIndex = 0; pageIndex < 2000; pageIndex++) {
      final start = pageOffset(pageIndex);
      final end = start + pageSize - 1;
      final uri = Uri.parse('$baseUrl/rest/v1/$pathAndQuery');
      final pageHeaders = {
        ...headers,
        'Range-Unit': 'items',
        'Range': '$start-$end',
      };
      final res = await (client == null
              ? http.get(uri, headers: pageHeaders)
              : client.get(uri, headers: pageHeaders))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200 && res.statusCode != 206) {
        return isMissingTableResponse(res.statusCode, res.body)
            ? const RemoteFetch.missingTable()
            : RemoteFetch.failed(res.statusCode);
      }
      final pageRows = (jsonDecode(res.body) as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .toList();
      rows.addAll(pageRows);
      if (!hasMoreRows(pageRows.length)) break;
    }
    return RemoteFetch.rows(rows);
  }

  /// PostgREST answers 404 for a table it cannot find, with `42P01` (Postgres
  /// "undefined_table") or `PGRST205` (not in the schema cache) in the body.
  /// Anything else - a 500, a rejected key, a timeout - is a failure, not an
  /// absence, and the two get different messages.
  @visibleForTesting
  static bool isMissingTableResponse(int statusCode, String body) =>
      statusCode == 404 ||
      body.contains('42P01') ||
      body.contains('PGRST205');

  /// The message for a sync that pulled everything it could but not everything
  /// the project has (#130): which tables are absent, which could not be read,
  /// where the SQL lives, and that the rest did sync. A red state that reads as
  /// "nothing went to the cloud" would be a worse lie than the green one this
  /// replaces.
  @visibleForTesting
  static String syncGapMessage({
    required List<String> missingTables,
    required List<String> unreadableTables,
  }) {
    final parts = <String>[];
    if (missingTables.isNotEmpty) {
      parts.add(
        'جداول غير موجودة على Supabase: ${missingTables.join(' و')} — نفّذ ملفات SQL الموجودة في مجلد supabase/migrations',
      );
    }
    if (unreadableTables.isNotEmpty) {
      parts.add('جداول تعذّرت قراءتها: ${unreadableTables.join(' و')}');
    }
    return 'المزامنة ناقصة: ${parts.join(' • ')}. باقي البيانات تمت مزامنتها.';
  }

  /// A transport failure, in words the user can act on.
  ///
  /// A DNS failure used to reach the screen as
  /// `ClientException with SocketException: Failed host lookup: ... errno = 11001`,
  /// pasted into the Arabic message. That is a stack trace in the user's face:
  /// the cause is one sentence, and the exception itself belongs in the log,
  /// where the caller already writes it.
  @visibleForTesting
  static String connectionFailureMessage(Object error) {
    final detail = error.toString();
    if (error is SocketException || error is http.ClientException) {
      final unresolved = detail.contains('11001') ||
          detail.contains('Failed host lookup') ||
          detail.contains('No such host');
      if (unresolved) {
        return 'تعذر الوصول إلى Supabase: الجهاز مش قادر يلاقي اسم المضيف ده. '
            'اتأكد من الرابط في الإعدادات ومن اتصال الإنترنت أو الـ DNS.';
      }
      return 'تعذر الاتصال بالسحابة. اتأكد من اتصال الإنترنت ومن الرابط في الإعدادات.';
    }
    return 'تعذر الاتصال بالسحابة: $error';
  }

  /// Keeps the two causes of a table that did not arrive apart (#130).
  static void _notePullGap(
    RemoteFetch fetch,
    String table,
    List<String> missingTables,
    List<String> unreadableTables,
  ) {
    if (fetch.missingTable) {
      missingTables.add(table);
    } else {
      unreadableTables.add(table);
    }
  }

  static Future<CloudSyncResult> syncWithSupabase(
    AppSettings settings, {
    SyncStampStore stampStore = const SharedPreferencesSyncStampStore(),
  }) async {
    final baseUrl = settings.supabaseUrl.trim().replaceAll(RegExp(r'/$'), '');
    final anonKey = settings.supabaseAnonKey.trim();
    if (baseUrl.isEmpty || anonKey.isEmpty) {
      return CloudSyncResult(
        false,
        'أضف رابط Supabase والمفتاح (Anon Key) من الإعدادات أولاً.',
      );
    }
    if (settings.e2eeEnabled && settings.e2eePassphrase.trim().isEmpty) {
      return CloudSyncResult(false, 'أضف كلمة مرور التشفير أولاً.');
    }

    final accessToken = await ClerkAuthService.instance.sessionToken();
    if (ClerkAuthService.isConfigured && accessToken == null) {
      return CloudSyncResult(
        false,
        'سجّل الدخول بحسابك (Clerk) من الإعدادات أولاً لتشغيل المزامنة.',
      );
    }

    try {
      final headers = settings.supabaseHeaders(accessToken: accessToken);
      final userId = Uri.encodeComponent(settings.syncUserId);
      // Tables this pull could not deliver, split by cause (#130): a table
      // that is not on the project at all, and one that exists but could not
      // be read.
      final missingTables = <String>[];
      final unreadableTables = <String>[];
      final pushErrors = <String>[];
      var needsPassphrase = false;

      // ---------- 1. Journal entries (paged) ----------
      final entriesFetch = await fetchAllRows(
        baseUrl,
        'saaty_entries?user_id=eq.$userId&select=*',
        headers,
      );
      final remoteRows = entriesFetch.rows;
      if (remoteRows == null) {
        // Every later step merges against these rows, so a journal table that
        // did not arrive stops the run here, and the message says which of the
        // two causes it was (#130).
        final authError =
            entriesFetch.statusCode == 401 || entriesFetch.statusCode == 403;
        return CloudSyncResult(
          false,
          entriesFetch.missingTable
              ? syncGapMessage(
                  missingTables: const ['saaty_entries'],
                  unreadableTables: const [],
                )
              : authError
              ? 'تعذّر التحقق من جلسة الحساب مع الخادم (${entriesFetch.statusCode}). تأكد من تسجيل الدخول وربط Clerk مع Supabase.'
              : 'فشل تنزيل البيانات. تأكد من الاتصال بالإنترنت وإعدادات الخادم.',
        );
      }
      final remoteById = <String, Map<String, dynamic>>{
        for (final row in remoteRows) row['id'] as String: row,
      };

      // Merge by updated_at. The newest copy of each entry wins; an equal stamp
      // is settled by id, so both devices settle on the same row.
      final localAll = await DatabaseService.instance.getAllEntriesForSync();
      final localById = <String, JournalEntry>{
        for (final entry in localAll) entry.id: entry,
      };
      final localBySlot = <String, JournalEntry>{
        for (final entry in localAll)
          if (!entry.isDeleted)
            entrySlotKey(entry.date, entry.hour): entry,
      };
      final now = DateTime.now().millisecondsSinceEpoch;

      var pulled = 0;
      for (final row in remoteRows) {
        final id = row['id'] as String;
        final local = localById[id];
        final remoteUpdatedAt = (row['updated_at'] as num?)?.toInt() ?? 0;
        if (!shouldApplyRemote(
          remoteUpdatedAt: remoteUpdatedAt,
          localUpdatedAt: local?.updatedAt,
          localId: id,
          remoteId: id,
        )) {
          continue;
        }
        // A row this device cannot open is refused, not stored as ciphertext.
        final guarded = entryFromRemoteGuarded(row, settings);
        if (guarded.entry == null) {
          needsPassphrase = true;
          continue;
        }
        final incoming = guarded.entry!;
        final occupying = incoming.isDeleted
            ? null
            : localBySlot[entrySlotKey(incoming.date, incoming.hour)];
        if (occupying == null || occupying.id == incoming.id) {
          await DatabaseService.instance.upsertEntry(incoming);
          localById[incoming.id] = incoming;
          if (!incoming.isDeleted) {
            localBySlot[entrySlotKey(incoming.date, incoming.hour)] = incoming;
          } else {
            localBySlot.remove(entrySlotKey(incoming.date, incoming.hour));
          }
          pulled++;
          continue;
        }
        final resolved = resolveJournalCollision(
          incoming: incoming,
          existing: occupying,
          now: now,
        );
        if (resolved.tombstone != null) {
          await DatabaseService.instance.upsertEntry(resolved.tombstone!);
          localById[resolved.tombstone!.id] = resolved.tombstone!;
          localBySlot.remove(
            entrySlotKey(resolved.tombstone!.date, resolved.tombstone!.hour),
          );
        }
        if (resolved.winner != null) {
          await DatabaseService.instance.upsertEntry(resolved.winner!);
          localById[resolved.winner!.id] = resolved.winner!;
          localBySlot[entrySlotKey(incoming.date, incoming.hour)] =
              resolved.winner!;
        }
        if (resolved.winner != null || resolved.tombstone != null) pulled++;
      }

      // Uploads of the encrypted tables wait for the passphrase: a device that
      // cannot read the server's ciphertext must not overwrite it with
      // plaintext. Goals, health and prefs keep syncing.
      final toPush = <Map<String, dynamic>>[];
      var encryptionFailures = 0;
      if (!needsPassphrase) {
        for (final local in localById.values) {
          final remoteUpdatedAt =
              (remoteById[local.id]?['updated_at'] as num?)?.toInt();
          if (localIsNewer(local.updatedAt, remoteUpdatedAt)) {
            try {
              toPush.add(entryToRemote(local, settings));
            } on E2eeEncryptionException catch (e, st) {
              // Fail closed: the row stays on the device and the round-trip
              // says so, instead of uploading the user's words in the clear.
              logError('cloudSyncEncrypt', e, st);
              encryptionFailures++;
            }
          }
        }
      }

      if (toPush.isNotEmpty) {
        final pushRes = await http.post(
          Uri.parse('$baseUrl/rest/v1/saaty_entries'),
          headers: headers,
          body: jsonEncode(toPush),
        ).timeout(const Duration(seconds: 15));
        if (pushRes.statusCode >= 300) {
          return CloudSyncResult(
            false,
            'فشل رفع السجلات (${pushRes.statusCode}). تأكد من تنفيذ ملفات مجلد supabase/migrations.',
          );
        }
      }

      // ---------- 2. Goals ----------
      var goalChanges = 0;
      final remoteGoalFetch = await fetchAllRows(
        baseUrl,
        'saaty_goals?user_id=eq.$userId&select=*',
        headers,
      );
      final remoteGoalRows = remoteGoalFetch.rows;
      if (remoteGoalRows == null) {
        _notePullGap(
          remoteGoalFetch,
          'saaty_goals',
          missingTables,
          unreadableTables,
        );
      } else {
        final remoteGoalsById = <String, Map<String, dynamic>>{
          for (final row in remoteGoalRows) row['id'] as String: row,
        };
        final localGoals =
            await DatabaseService.instance.getAllGoalsForSync();
        final localGoalsById = <String, Goal>{
          for (final g in localGoals) g.id: g,
        };

        final goalsToPush = <Map<String, dynamic>>[];
        for (final local in localGoals) {
          final remoteUpdatedAt =
              (remoteGoalsById[local.id]?['updated_at'] as num?)?.toInt();
          if (localIsNewer(local.updatedAt, remoteUpdatedAt)) {
            goalsToPush.add(local.toCloudJson(userId: settings.syncUserId));
          }
        }
        for (final row in remoteGoalRows) {
          final id = row['id'] as String;
          final local = localGoalsById[id];
          final remoteUpdatedAt = (row['updated_at'] as num?)?.toInt() ?? 0;
          if (shouldApplyRemote(
            remoteUpdatedAt: remoteUpdatedAt,
            localUpdatedAt: local?.updatedAt,
            localId: id,
            remoteId: id,
          )) {
            await DatabaseService.instance.upsertGoal(goalFromRemote(row));
            goalChanges++;
          }
        }
        if (goalsToPush.isNotEmpty) {
          final res = await http.post(
            Uri.parse('$baseUrl/rest/v1/saaty_goals'),
            headers: headers,
            body: jsonEncode(goalsToPush),
          ).timeout(const Duration(seconds: 15));
          if (res.statusCode >= 300) {
            logError('cloudSyncGoalsPush', '${res.statusCode}', null);
            pushErrors.add('الأهداف (${res.statusCode})');
          } else {
            goalChanges += goalsToPush.length;
          }
        }
      }

      // ---------- 3. Health logs ----------
      var healthChanges = 0;
      final remoteHealthFetch = await fetchAllRows(
        baseUrl,
        'saaty_health_logs?user_id=eq.$userId&select=*',
        headers,
      );
      final remoteHealthRows = remoteHealthFetch.rows;
      if (remoteHealthRows == null) {
        _notePullGap(
          remoteHealthFetch,
          'saaty_health_logs',
          missingTables,
          unreadableTables,
        );
      } else {
        final remoteHealthByDate = <String, Map<String, dynamic>>{
          for (final row in remoteHealthRows) row['date'] as String: row,
        };
        final localHealth =
            await DatabaseService.instance.getAllHealthLogs();
        final localHealthByDate = <String, HealthLog>{
          for (final h in localHealth) h.date: h,
        };
        final healthToPush = <Map<String, dynamic>>[];
        for (final local in localHealth) {
          final remoteUpdatedAt =
              (remoteHealthByDate[local.date]?['updated_at'] as num?)?.toInt();
          if (localIsNewer(local.updatedAt, remoteUpdatedAt)) {
            healthToPush.add(local.toCloudJson(userId: settings.syncUserId));
          }
        }
        for (final row in remoteHealthRows) {
          final date = row['date'] as String;
          final local = localHealthByDate[date];
          final remoteUpdatedAt = (row['updated_at'] as num?)?.toInt() ?? 0;
          if (remoteIsNewer(remoteUpdatedAt, local?.updatedAt)) {
            await DatabaseService.instance
                .upsertHealthLog(healthFromRemote(row));
            healthChanges++;
          }
        }
        if (healthToPush.isNotEmpty) {
          final res = await http.post(
            Uri.parse(
              '$baseUrl/rest/v1/saaty_health_logs?on_conflict=user_id,date',
            ),
            headers: headers,
            body: jsonEncode(healthToPush),
          ).timeout(const Duration(seconds: 15));
          if (res.statusCode >= 300) {
            logError('cloudSyncHealthPush', '${res.statusCode}', null);
            pushErrors.add('سجلات الصحة (${res.statusCode})');
          } else {
            healthChanges += healthToPush.length;
          }
        }
      }

      // ---------- 4. Preferences and wallet ----------
      // One row per user with two independent stamps. Only the syncedPrefs and
      // wallet buckets travel: device-local settings and secrets stay here.
      var prefsChanges = 0;
      AppSettings? mergedSettings;
      final remotePrefsFetch = await fetchAllRows(
        baseUrl,
        'saaty_user_prefs?user_id=eq.$userId&select=*',
        headers,
      );
      final remotePrefsRows = remotePrefsFetch.rows;
      if (remotePrefsRows == null) {
        _notePullGap(
          remotePrefsFetch,
          'saaty_user_prefs',
          missingTables,
          unreadableTables,
        );
      } else {
        final stamps = await stampStore.load();
        final plan = SettingsSyncPlan.plan(
          local: settings,
          remoteRow: remotePrefsRows.isEmpty ? null : remotePrefsRows.first,
          localPrefsUpdatedAt: stamps.prefsUpdatedAt,
          lastPrefsDigest: stamps.prefsDigest,
          localWalletUpdatedAt: stamps.walletUpdatedAt,
          lastWalletDigest: stamps.walletDigest,
          now: DateTime.now().millisecondsSinceEpoch,
        );
        if (plan.push) {
          final res = await http.post(
            Uri.parse('$baseUrl/rest/v1/saaty_user_prefs?on_conflict=user_id'),
            headers: headers,
            body: jsonEncode([
              {
                'user_id': settings.syncUserId,
                'prefs': plan.prefs,
                'wallet': plan.wallet,
                'prefs_updated_at': plan.prefsUpdatedAt,
                'wallet_updated_at': plan.walletUpdatedAt,
              }
            ]),
          ).timeout(const Duration(seconds: 15));
          if (res.statusCode >= 300) {
            logError('cloudSyncPrefsPush', '${res.statusCode}', null);
            pushErrors.add('الإعدادات (${res.statusCode})');
          } else {
            prefsChanges++;
          }
        }
        if (plan.appliedRemote) {
          mergedSettings = plan.settings;
          prefsChanges++;
        }
        await stampStore.save(
          SyncStamps(
            prefsUpdatedAt: plan.prefsUpdatedAt,
            prefsDigest: plan.prefsDigest,
            walletUpdatedAt: plan.walletUpdatedAt,
            walletDigest: plan.walletDigest,
          ),
        );
      }

      // ---------- 5. Pomodoro sessions ----------
      // Sessions carry the tombstone and the LWW stamp; their minutes reach
      // the goals through the goal rows, never through the session pull.
      var pomodoroChanges = 0;
      final remotePomodoroFetch = await fetchAllRows(
        baseUrl,
        'saaty_pomodoro_sessions?user_id=eq.$userId&select=*',
        headers,
      );
      final remotePomodoroRows = remotePomodoroFetch.rows;
      if (remotePomodoroRows == null) {
        _notePullGap(
          remotePomodoroFetch,
          'saaty_pomodoro_sessions',
          missingTables,
          unreadableTables,
        );
      } else {
        final localSessions = await DatabaseService.instance
            .getAllPomodoroSessionsForSync();
        final pulledSessions = planPomodoroPull(
          remoteRows: remotePomodoroRows,
          localSessions: localSessions,
          settings: settings,
        );
        if (pulledSessions.needsPassphrase) needsPassphrase = true;
        await applyPomodoroPull(
          DatabaseService.instance,
          pulledSessions.toWrite,
        );
        pomodoroChanges += pulledSessions.toWrite.length;

        final remotePomodoroById = <String, Map<String, dynamic>>{
          for (final row in remotePomodoroRows) row['id'] as String: row,
        };
        final sessionsToPush = <Map<String, dynamic>>[];
        if (!needsPassphrase) {
          for (final local in localSessions) {
            final remoteUpdatedAt =
                (remotePomodoroById[local.id]?['updated_at'] as num?)?.toInt();
            if (localIsNewer(local.updatedAt, remoteUpdatedAt)) {
              try {
                sessionsToPush.add(pomodoroToRemote(local, settings));
              } on E2eeEncryptionException catch (e, st) {
                logError('cloudSyncEncryptSession', e, st);
                encryptionFailures++;
              }
            }
          }
        }
        if (sessionsToPush.isNotEmpty) {
          final res = await http.post(
            Uri.parse('$baseUrl/rest/v1/saaty_pomodoro_sessions'),
            headers: headers,
            body: jsonEncode(sessionsToPush),
          ).timeout(const Duration(seconds: 15));
          if (res.statusCode >= 300) {
            logError('cloudSyncPomodoroPush', '${res.statusCode}', null);
            pushErrors.add('جلسات التركيز (${res.statusCode})');
          } else {
            pomodoroChanges += sessionsToPush.length;
          }
        }
      }

      // ---------- 6. Countdowns ----------
      // A countdown is a plain row with the same tombstone and stamp as a goal,
      // so it merges the same way and needs no encryption of its own.
      var countdownChanges = 0;
      final remoteCountdownFetch = await fetchAllRows(
        baseUrl,
        'saaty_countdowns?user_id=eq.$userId&select=*',
        headers,
      );
      final remoteCountdownRows = remoteCountdownFetch.rows;
      if (remoteCountdownRows == null) {
        _notePullGap(
          remoteCountdownFetch,
          'saaty_countdowns',
          missingTables,
          unreadableTables,
        );
      } else {
        final localCountdowns =
            await DatabaseService.instance.getAllCountdownsForSync();
        final pulledCountdowns = planCountdownPull(
          remoteRows: remoteCountdownRows,
          localCountdowns: localCountdowns,
        );
        for (final countdown in pulledCountdowns) {
          await DatabaseService.instance.upsertCountdown(countdown);
        }
        countdownChanges += pulledCountdowns.length;

        final remoteCountdownById = <String, Map<String, dynamic>>{
          for (final row in remoteCountdownRows) row['id'] as String: row,
        };
        final countdownsToPush = <Map<String, dynamic>>[];
        for (final local in localCountdowns) {
          final remoteUpdatedAt =
              (remoteCountdownById[local.id]?['updated_at'] as num?)?.toInt();
          if (localIsNewer(local.updatedAt, remoteUpdatedAt)) {
            countdownsToPush.add(countdownToRemote(local, settings));
          }
        }
        if (countdownsToPush.isNotEmpty) {
          final res = await http.post(
            Uri.parse('$baseUrl/rest/v1/saaty_countdowns'),
            headers: headers,
            body: jsonEncode(countdownsToPush),
          ).timeout(const Duration(seconds: 15));
          if (res.statusCode >= 300) {
            logError('cloudSyncCountdownPush', '${res.statusCode}', null);
            pushErrors.add('العدادات التنازلية (${res.statusCode})');
          } else {
            countdownChanges += countdownsToPush.length;
          }
        }
      }

      // ---------- 7. Habits ----------
      // Same shape as a countdown: a plain row with a stamp and a tombstone.
      var habitChanges = 0;
      final remoteHabitFetch = await fetchAllRows(
        baseUrl,
        'saaty_habits?user_id=eq.$userId&select=*',
        headers,
      );
      final remoteHabitRows = remoteHabitFetch.rows;
      if (remoteHabitRows == null) {
        _notePullGap(
          remoteHabitFetch,
          'saaty_habits',
          missingTables,
          unreadableTables,
        );
      } else {
        final localHabits =
            await DatabaseService.instance.getAllHabitsForSync();
        final pulledHabits = planHabitPull(
          remoteRows: remoteHabitRows,
          localHabits: localHabits,
        );
        for (final habit in pulledHabits) {
          await DatabaseService.instance.upsertHabit(habit);
        }
        habitChanges += pulledHabits.length;

        final remoteHabitById = <String, Map<String, dynamic>>{
          for (final row in remoteHabitRows) row['id'] as String: row,
        };
        final habitsToPush = <Map<String, dynamic>>[];
        for (final local in localHabits) {
          final remoteUpdatedAt =
              (remoteHabitById[local.id]?['updated_at'] as num?)?.toInt();
          if (localIsNewer(local.updatedAt, remoteUpdatedAt)) {
            habitsToPush.add(habitToRemote(local, settings));
          }
        }
        if (habitsToPush.isNotEmpty) {
          final res = await http.post(
            Uri.parse('$baseUrl/rest/v1/saaty_habits'),
            headers: headers,
            body: jsonEncode(habitsToPush),
          ).timeout(const Duration(seconds: 15));
          if (res.statusCode >= 300) {
            logError('cloudSyncHabitPush', '${res.statusCode}', null);
            pushErrors.add('العادات (${res.statusCode})');
          } else {
            habitChanges += habitsToPush.length;
          }
        }
      }

      // ---------- 8. Habit check-ins ----------
      // The tick itself, so a day ticked on the phone shows on the desktop.
      var habitCheckinChanges = 0;
      final remoteCheckinFetch = await fetchAllRows(
        baseUrl,
        'saaty_habit_checkins?user_id=eq.$userId&select=*',
        headers,
      );
      final remoteCheckinRows = remoteCheckinFetch.rows;
      if (remoteCheckinRows == null) {
        _notePullGap(
          remoteCheckinFetch,
          'saaty_habit_checkins',
          missingTables,
          unreadableTables,
        );
      } else {
        final localCheckins = await DatabaseService.instance
            .getAllHabitCheckins(includeDeleted: true);
        final pulledCheckins = planHabitCheckinPull(
          remoteRows: remoteCheckinRows,
          localCheckins: localCheckins,
        );
        for (final checkin in pulledCheckins) {
          await DatabaseService.instance.upsertHabitCheckin(checkin);
        }
        habitCheckinChanges += pulledCheckins.length;

        final remoteCheckinById = <String, Map<String, dynamic>>{
          for (final row in remoteCheckinRows) row['id'] as String: row,
        };
        final checkinsToPush = <Map<String, dynamic>>[];
        for (final local in localCheckins) {
          final remoteUpdatedAt =
              (remoteCheckinById[local.id]?['updated_at'] as num?)?.toInt();
          if (localIsNewer(local.updatedAt, remoteUpdatedAt)) {
            checkinsToPush.add(habitCheckinToRemote(local, settings));
          }
        }
        if (checkinsToPush.isNotEmpty) {
          final res = await http.post(
            Uri.parse('$baseUrl/rest/v1/saaty_habit_checkins'),
            headers: headers,
            body: jsonEncode(checkinsToPush),
          ).timeout(const Duration(seconds: 15));
          if (res.statusCode >= 300) {
            logError('cloudSyncHabitCheckinPush', '${res.statusCode}', null);
            pushErrors.add('تسجيلات العادات (${res.statusCode})');
          } else {
            habitCheckinChanges += checkinsToPush.length;
          }
        }
      }

      if (pushErrors.isNotEmpty) {
        return CloudSyncResult(
          false,
          'فشل رفع ${pushErrors.join(' و')} — تأكد من تنفيذ سطور SQL الجديدة في Supabase.',
          settings: mergedSettings,
          needsPassphrase: needsPassphrase,
          encryptionFailures: encryptionFailures,
        );
      }

      // A table that is not on the project, or one the pull could not read, is
      // not a healthy sync (#130). Everything else did sync, and the message
      // says so: a red state that reads as "nothing was backed up" would be a
      // worse lie than the green one this replaces.
      if (missingTables.isNotEmpty || unreadableTables.isNotEmpty) {
        return CloudSyncResult(
          false,
          syncGapMessage(
            missingTables: missingTables,
            unreadableTables: unreadableTables,
          ),
          settings: mergedSettings,
          needsPassphrase: needsPassphrase,
          encryptionFailures: encryptionFailures,
        );
      }

      // A row that could not be encrypted was not uploaded. That is a failure
      // to report, not a quiet partial sync.
      final encryptionNote = encryptionFailures == 0
          ? ''
          : ' • تعذّر تشفير $encryptionFailures عنصر فما اترفعوش — مش هنرفعهم من غير تشفير.';
      if (encryptionFailures > 0) {
        return CloudSyncResult(
          false,
          'المزامنة تمت جزئياً$encryptionNote',
          settings: mergedSettings,
          needsPassphrase: needsPassphrase,
          encryptionFailures: encryptionFailures,
        );
      }

      final changes = pulled +
          toPush.length +
          goalChanges +
          healthChanges +
          prefsChanges +
          pomodoroChanges +
          countdownChanges +
          habitChanges +
          habitCheckinChanges;
      final pauseNote = needsPassphrase
          ? ' • رُفع الإيقاف عن السجلات وجلسات التركيز: أدخل كلمة مرور التشفير لقراءة ما في السحابة.'
          : '';
      if (changes == 0) {
        return CloudSyncResult(
          true,
          'كل شيء متزامن بالفعل ✓$pauseNote',
          settings: mergedSettings,
          needsPassphrase: needsPassphrase,
        );
      }
      return CloudSyncResult(
        true,
        'تمت المزامنة السحابية بنجاح (رفع ${toPush.length}، تنزيل $pulled سجل)$pauseNote',
        settings: mergedSettings,
        needsPassphrase: needsPassphrase,
      );
    } catch (e, st) {
      // The exception stays in the log; the user gets the cause.
      logError('cloudSync', e, st);
      return CloudSyncResult(false, connectionFailureMessage(e));
    }
  }

  /// Deletes all cloud rows of the signed-in user (journal entries, goals,
  /// health logs, leaderboard row). RLS allows a user to delete only their
  /// own rows.
  static Future<CloudSyncResult> deleteAllForUser(AppSettings settings) async {
    final baseUrl = settings.supabaseUrl.trim().replaceAll(RegExp(r'/$'), '');
    final anonKey = settings.supabaseAnonKey.trim();
    if (baseUrl.isEmpty || anonKey.isEmpty) {
      return CloudSyncResult(false, 'تعذر الاتصال بالسحابة حالياً.');
    }
    final accessToken = await ClerkAuthService.instance.sessionToken();
    if (ClerkAuthService.isConfigured && accessToken == null) {
      return CloudSyncResult(false, 'سجّل الدخول أولاً لإعادة ضبط الحساب.');
    }
    try {
      final headers = Map<String, String>.from(
        settings.supabaseHeaders(accessToken: accessToken),
      )..remove('Prefer');
      final userId = Uri.encodeComponent(settings.syncUserId);
      final entriesRes = await http.delete(
        Uri.parse('$baseUrl/rest/v1/saaty_entries?user_id=eq.$userId'),
        headers: headers,
      ).timeout(const Duration(seconds: 15));
      if (entriesRes.statusCode >= 300) {
        return CloudSyncResult(
          false,
          'فشل حذف سجلات السحابة (${entriesRes.statusCode}).',
        );
      }
      // Goals, health, pomodoro and prefs tables may not exist on older
      // projects yet, so a missing one must not stop the reset.
      for (final table in const [
        'saaty_goals',
        'saaty_health_logs',
        'saaty_pomodoro_sessions',
        'saaty_active_pomodoro',
        'saaty_countdowns',
        'saaty_habits',
        'saaty_habit_checkins',
        'saaty_user_prefs',
      ]) {
        await http.delete(
          Uri.parse('$baseUrl/rest/v1/$table?user_id=eq.$userId'),
          headers: headers,
        ).timeout(const Duration(seconds: 15));
      }
      final leagueRes = await http.delete(
        Uri.parse('$baseUrl/rest/v1/saaty_leaderboard?user_id=eq.$userId'),
        headers: headers,
      ).timeout(const Duration(seconds: 15));
      if (leagueRes.statusCode >= 300) {
        return CloudSyncResult(
          false,
          'فشل حذف بيانات الدوري (${leagueRes.statusCode}).',
        );
      }
      // The cloud rows are gone, so the fingerprints that describe them are
      // stale: a later sync must not believe it is already in step.
      await const SharedPreferencesSyncStampStore().clear();
      return CloudSyncResult(true, 'تم حذف بيانات السحابة بنجاح.');
    } catch (e, st) {
      logError('cloudDeleteAccount', e, st);
      return CloudSyncResult(false, connectionFailureMessage(e));
    }
  }
}

/// What a paged table read came back with (#130).
///
/// A missing table is not an empty table: one means the project never ran the
/// migration that creates it, the other means there is nothing to pull. The
/// pull path used to answer `null` to both, which is how a table could be
/// absent for months while the app reported a healthy sync.
class RemoteFetch {
  const RemoteFetch.rows(List<Map<String, dynamic>> this.rows)
      : missingTable = false,
        statusCode = null;

  const RemoteFetch.missingTable()
      : rows = null,
        missingTable = true,
        statusCode = null;

  const RemoteFetch.failed(int this.statusCode)
      : rows = null,
        missingTable = false;

  /// Every row of the table, or null when the read did not succeed.
  final List<Map<String, dynamic>>? rows;

  /// The table is not on the project at all.
  final bool missingTable;

  /// The status a failed read came back with.
  final int? statusCode;
}
