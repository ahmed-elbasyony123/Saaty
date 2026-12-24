import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/app_models.dart';
import 'app_log.dart';
import 'clerk_auth_service.dart';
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

  CloudSyncResult(this.ok, this.message, {this.settings});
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
      mood: row['mood'] as String? ?? '😊',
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
    if (!settings.e2eeEnabled || passphrase.isEmpty) {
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

  /// Converts one local entry into a server row (encrypts text when E2EE is on).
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
    final milestoneMinutes =
        milestones.fold<int>(0, (sum, m) => sum + m.spentMinutes);
    final effectiveMinutes =
        loggedHours * 60 > milestoneMinutes ? loggedHours * 60 : milestoneMinutes;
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
        sleepHours: (row['sleep_hours'] as num?)?.toDouble() ?? 7.0,
        steps: (row['steps'] as num?)?.toInt() ?? 0,
        activityMinutes: (row['activity_minutes'] as num?)?.toInt() ?? 0,
        updatedAt: (row['updated_at'] as num?)?.toInt() ?? 0,
      );

  /// Reads every row of [pathAndQuery] in pages of [pageSize] using Range.
  /// Returns null when the table is missing or the request fails.
  static Future<List<Map<String, dynamic>>?> _fetchAllRows(
    String baseUrl,
    String pathAndQuery,
    Map<String, String> headers,
  ) async {
    final rows = <Map<String, dynamic>>[];
    for (var pageIndex = 0; pageIndex < 2000; pageIndex++) {
      final start = pageOffset(pageIndex);
      final end = start + pageSize - 1;
      final res = await http.get(
        Uri.parse('$baseUrl/rest/v1/$pathAndQuery'),
        headers: {
          ...headers,
          'Range-Unit': 'items',
          'Range': '$start-$end',
        },
      ).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200 && res.statusCode != 206) {
        return null;
      }
      final pageRows = (jsonDecode(res.body) as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .toList();
      rows.addAll(pageRows);
      if (!hasMoreRows(pageRows.length)) break;
    }
    return rows;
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
      final skipped = <String>[];
      final pushErrors = <String>[];

      // ---------- 1. Journal entries (paged) ----------
      final remoteRows = await _fetchAllRows(
        baseUrl,
        'saaty_entries?user_id=eq.$userId&select=*',
        headers,
      );
      if (remoteRows == null) {
        return CloudSyncResult(
          false,
          'فشل تنزيل البيانات. تأكد من تنفيذ ملف supabase_schema.sql.',
        );
      }
      final remoteById = <String, Map<String, dynamic>>{
        for (final row in remoteRows) row['id'] as String: row,
      };

      // Merge by updated_at. The newest copy of each entry wins.
      final localAll = await DatabaseService.instance.getAllEntriesForSync();
      final localById = <String, JournalEntry>{
        for (final entry in localAll) entry.id: entry,
      };

      final toPush = <Map<String, dynamic>>[];
      for (final local in localAll) {
        final remoteUpdatedAt =
            (remoteById[local.id]?['updated_at'] as num?)?.toInt();
        if (localIsNewer(local.updatedAt, remoteUpdatedAt)) {
          toPush.add(entryToRemote(local, settings));
        }
      }

      var pulled = 0;
      for (final row in remoteRows) {
        final id = row['id'] as String;
        final local = localById[id];
        final remoteUpdatedAt = (row['updated_at'] as num?)?.toInt() ?? 0;
        if (remoteIsNewer(remoteUpdatedAt, local?.updatedAt)) {
          await DatabaseService.instance.upsertEntry(
            entryFromRemote(row, settings),
          );
          pulled++;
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
            'فشل رفع السجلات (${pushRes.statusCode}). تأكد من تنفيذ ملف supabase_schema.sql.',
          );
        }
      }

      // ---------- 2. Goals ----------
      var goalChanges = 0;
      final remoteGoalRows = await _fetchAllRows(
        baseUrl,
        'saaty_goals?user_id=eq.$userId&select=*',
        headers,
      );
      if (remoteGoalRows == null) {
        skipped.add('الأهداف');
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
          if (remoteIsNewer(remoteUpdatedAt, local?.updatedAt)) {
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
      final remoteHealthRows = await _fetchAllRows(
        baseUrl,
        'saaty_health_logs?user_id=eq.$userId&select=*',
        headers,
      );
      if (remoteHealthRows == null) {
        skipped.add('سجلات الصحة');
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
      final remotePrefsRows = await _fetchAllRows(
        baseUrl,
        'saaty_user_prefs?user_id=eq.$userId&select=*',
        headers,
      );
      if (remotePrefsRows == null) {
        skipped.add('الإعدادات');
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

      if (pushErrors.isNotEmpty) {
        return CloudSyncResult(
          false,
          'فشل رفع ${pushErrors.join(' و')} — تأكد من تنفيذ سطور SQL الجديدة في Supabase.',
          settings: mergedSettings,
        );
      }

      final changes =
          pulled + toPush.length + goalChanges + healthChanges + prefsChanges;
      final skippedNote = skipped.isEmpty
          ? ''
          : ' • لم تتم مزامنة ${skipped.join(' و')} — نفّذ سطور SQL الجديدة في Supabase.';
      if (changes == 0) {
        return CloudSyncResult(
          true,
          'كل شيء متزامن بالفعل ✓$skippedNote',
          settings: mergedSettings,
        );
      }
      return CloudSyncResult(
        true,
        'تمت المزامنة السحابية بنجاح (رفع ${toPush.length}، تنزيل $pulled سجل)$skippedNote',
        settings: mergedSettings,
      );
    } catch (e, st) {
      logError('cloudSync', e, st);
      return CloudSyncResult(false, 'تعذر الاتصال بالسحابة: $e');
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
      return CloudSyncResult(false, 'تعذر الاتصال بالسحابة: $e');
    }
  }
}
