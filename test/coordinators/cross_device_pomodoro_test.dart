import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/services/active_session_service.dart';
import 'package:saaty_journal/state/app_session_state.dart';
import 'package:saaty_journal/state/coordinators/timer_session_controller.dart';
import 'package:saaty_journal/state/session_hooks.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Shared server-side fake for two-device Realtime + CAS tests.
class _FakeServerHub {
  ActivePomodoroRecord? wireRow;
  final List<_FakeRealtimeEndpoint> endpoints = [];

  void broadcast() {
    final snapshot = wireRow;
    if (snapshot == null) return;
    for (final ep in List<_FakeRealtimeEndpoint>.from(endpoints)) {
      if (!ep.offline && ep.connected && ep.settings != null) {
        final decoded =
            ActivePomodoroRecord.fromRemote(snapshot.toJson(), ep.settings!);
        ep.emit(decoded);
      }
    }
  }
}

class _FakeRealtimeEndpoint implements ActiveSessionRealtimeClient {
  _FakeRealtimeEndpoint(this._hub);

  final _FakeServerHub _hub;
  final _updates = StreamController<ActivePomodoroRecord>.broadcast();
  final _states = StreamController<ActiveSessionConnectionState>.broadcast();
  final _reconnected = StreamController<void>.broadcast();

  AppSettings? settings;
  bool connected = false;
  bool offline = false;
  ActiveSessionConnectionState _state =
      ActiveSessionConnectionState.disconnected;

  void emit(ActivePomodoroRecord record) {
    if (!_updates.isClosed) _updates.add(record);
  }

  void reconnect() {
    offline = false;
    _state = ActiveSessionConnectionState.live;
    if (!_states.isClosed) _states.add(_state);
    if (!_reconnected.isClosed) _reconnected.add(null);
  }

  @override
  Stream<ActivePomodoroRecord> get updates => _updates.stream;

  @override
  Stream<ActiveSessionConnectionState> get connectionStates => _states.stream;

  @override
  Stream<void> get reconnected => _reconnected.stream;

  @override
  ActiveSessionConnectionState get connectionState => _state;

  @override
  Future<void> connect(AppSettings settings) async {
    this.settings = settings;
    connected = true;
    _hub.endpoints.add(this);
    _state = ActiveSessionConnectionState.live;
    if (!_states.isClosed) _states.add(_state);
  }

  @override
  Future<void> disconnect() async {
    connected = false;
    _hub.endpoints.remove(this);
    _state = ActiveSessionConnectionState.disconnected;
    if (!_states.isClosed) _states.add(_state);
  }

  @override
  Future<void> dispose() async {
    await disconnect();
    await _updates.close();
    await _states.close();
    await _reconnected.close();
  }
}

class _HubBackedStore implements ActiveSessionStore {
  _HubBackedStore(this._hub, this._endpoint);

  final _FakeServerHub _hub;
  final _FakeRealtimeEndpoint _endpoint;

  void _checkOnline() {
    if (_endpoint.offline) {
      throw const SocketException('Simulated offline network partition');
    }
  }

  ActivePomodoroRecord _commit(ActivePomodoroRecord wire, AppSettings s) {
    _hub.wireRow = wire;
    _hub.broadcast();
    return ActivePomodoroRecord.fromRemote(wire.toJson(), s);
  }

  @override
  Future<ActivePomodoroRecord?> fetchActive({
    required AppSettings settings,
  }) async {
    _checkOnline();
    final cur = _hub.wireRow;
    if (cur == null) return null;
    return ActivePomodoroRecord.fromRemote(cur.toJson(), settings);
  }

  @override
  Future<ActivePomodoroRecord?> startOrReplaceActive({
    required AppSettings settings,
    required String sessionId,
    required String ownerDevice,
    required String ownerPlatform,
    required Map<String, dynamic> state,
    required int nowMs,
  }) async {
    _checkOnline();
    final cur = _hub.wireRow;
    if (cur != null && !cur.isDeleted) return null;
    final encoded = ActiveSessionCodec.encodeStateForWire(state, settings);
    final wire = ActivePomodoroRecord(
      userId: settings.syncUserId,
      sessionId: sessionId,
      ownerDevice: ownerDevice,
      ownerPlatform: ownerPlatform,
      state: encoded,
      rev: cur == null ? 0 : cur.rev + 1,
      ownerHeartbeatAt: nowMs,
      handoffState: 'none',
      updatedAt: nowMs,
    );
    return _commit(wire, settings);
  }

  @override
  Future<ActivePomodoroRecord?> patchAsOwner({
    required AppSettings settings,
    required int expectedRev,
    required String ownerDevice,
    required Map<String, dynamic> state,
    required int nowMs,
    String? handoffState,
    String? handoffByDevice,
    int? handoffAt,
    bool clearHandoff = false,
  }) async {
    _checkOnline();
    final cur = _hub.wireRow;
    if (cur == null ||
        cur.isDeleted ||
        cur.rev != expectedRev ||
        cur.ownerDevice != ownerDevice) {
      return null;
    }
    final encoded = ActiveSessionCodec.encodeStateForWire(state, settings);
    final wire = cur.copyWith(
      state: encoded,
      rev: expectedRev + 1,
      ownerHeartbeatAt: nowMs,
      updatedAt: nowMs,
      handoffState: clearHandoff ? null : handoffState,
      handoffByDevice: clearHandoff ? null : handoffByDevice,
      handoffAt: clearHandoff ? null : handoffAt,
      clearHandoff: clearHandoff,
    );
    return _commit(wire, settings);
  }

  @override
  Future<ActivePomodoroRecord?> claimHandoff({
    required AppSettings settings,
    required int expectedRev,
    required String newOwnerDevice,
    required String newOwnerPlatform,
    required Map<String, dynamic> state,
    required int nowMs,
  }) async {
    _checkOnline();
    final cur = _hub.wireRow;
    if (cur == null ||
        cur.isDeleted ||
        cur.rev != expectedRev ||
        cur.handoffState != 'requested') {
      return null;
    }
    final encoded = ActiveSessionCodec.encodeStateForWire(state, settings);
    final wire = cur.copyWith(
      ownerDevice: newOwnerDevice,
      ownerPlatform: newOwnerPlatform,
      state: encoded,
      rev: expectedRev + 1,
      ownerHeartbeatAt: nowMs,
      updatedAt: nowMs,
      clearHandoff: true,
    );
    return _commit(wire, settings);
  }

  @override
  Future<ActivePomodoroRecord?> claimStaleLease({
    required AppSettings settings,
    required int expectedRev,
    required int staleCutoffMs,
    required String newOwnerDevice,
    required String newOwnerPlatform,
    required Map<String, dynamic> state,
    required int nowMs,
  }) async {
    _checkOnline();
    final cur = _hub.wireRow;
    if (cur == null ||
        cur.isDeleted ||
        cur.rev != expectedRev ||
        cur.ownerHeartbeatAt > staleCutoffMs) {
      return null;
    }
    final encoded = ActiveSessionCodec.encodeStateForWire(state, settings);
    final wire = cur.copyWith(
      ownerDevice: newOwnerDevice,
      ownerPlatform: newOwnerPlatform,
      state: encoded,
      rev: expectedRev + 1,
      ownerHeartbeatAt: nowMs,
      updatedAt: nowMs,
      clearHandoff: true,
    );
    return _commit(wire, settings);
  }

  @override
  Future<ActivePomodoroRecord?> forceTakeover({
    required AppSettings settings,
    required int expectedRev,
    required String newOwnerDevice,
    required String newOwnerPlatform,
    required Map<String, dynamic> state,
    required int nowMs,
  }) async {
    _checkOnline();
    final cur = _hub.wireRow;
    if (cur == null || cur.isDeleted || cur.rev != expectedRev) return null;
    final encoded = ActiveSessionCodec.encodeStateForWire(state, settings);
    final wire = cur.copyWith(
      ownerDevice: newOwnerDevice,
      ownerPlatform: newOwnerPlatform,
      state: encoded,
      rev: expectedRev + 1,
      ownerHeartbeatAt: nowMs,
      updatedAt: nowMs,
      clearHandoff: true,
    );
    return _commit(wire, settings);
  }

  @override
  Future<ActivePomodoroRecord?> tombstoneActive({
    required AppSettings settings,
    required int expectedRev,
    required String ownerDevice,
    required int nowMs,
  }) async {
    _checkOnline();
    final cur = _hub.wireRow;
    if (cur == null ||
        cur.isDeleted ||
        cur.rev != expectedRev ||
        cur.ownerDevice != ownerDevice) {
      return null;
    }
    final wire = cur.copyWith(
      rev: expectedRev + 1,
      deletedAt: nowMs,
      updatedAt: nowMs,
      clearHandoff: true,
    );
    return _commit(wire, settings);
  }
}

class _TestDevice {
  _TestDevice({
    required _FakeServerHub hub,
    required String deviceId,
    required PlatformCapabilities capabilities,
    required DateTime Function() clock,
    required AppSettings settings,
    Duration handoffTimeout = const Duration(milliseconds: 80),
  })  : realtime = _FakeRealtimeEndpoint(hub),
        data = InMemoryAppDataStore(),
        settingsStore = InMemorySettingsStore(initial: settings),
        state = AppSessionState()..settings = settings,
        alarm = NoopPomodoroAlarm(),
        snacks = [] {
    final store = _HubBackedStore(hub, realtime);
    controller = TimerSessionController(
      clock: clock,
      tickInterval: const Duration(hours: 1),
      heartbeatInterval: const Duration(hours: 1),
      handoffTimeout: handoffTimeout,
      dependencies: AppDependencies.fake(
        capabilities: capabilities,
        data: data,
        settings: settingsStore,
        clerk: const FakeClerkSessionGateway(
          isConfigured: true,
          isSignedIn: true,
          userId: 'user_live_1',
        ),
        activeSession: ActiveSessionService(
          store: store,
          realtime: realtime,
          identity: InMemoryDeviceIdentityStore(deviceId),
        ),
      ),
      state: state,
      feedback: NoopTimerFeedback(),
      alarm: alarm,
      hooks: SessionHooks(
        onChanged: () {},
        refreshWidgets: () async {},
        showSnack: snacks.add,
        showSnackBar: (_) {},
        scheduleCloudSync: () {},
        syncStreakRiskReminder: () async {},
        navigatorContext: () => null,
        updateSettings: (u) async {
          state.settings = u;
          await settingsStore.saveSettings(u);
        },
        rescheduleReminders: () async {},
      ),
    );
  }

  final _FakeRealtimeEndpoint realtime;
  final InMemoryAppDataStore data;
  final InMemorySettingsStore settingsStore;
  final AppSessionState state;
  final NoopPomodoroAlarm alarm;
  final List<String> snacks;
  late final TimerSessionController controller;

  Future<void> dispose() async {
    controller.dispose();
    await Future<void>.delayed(Duration.zero);
  }
}

Future<void> _pump() => Future<void>.delayed(const Duration(milliseconds: 10));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late int nowMs;
  late _FakeServerHub hub;
  late _TestDevice phone;
  late _TestDevice laptop;

  AppSettings baseSettings({bool e2ee = false}) => AppSettings(
        syncUserId: 'user_live_1',
        supabaseUrl: 'https://example.supabase.co',
        supabaseAnonKey: 'sb_publishable_test',
        focusMinutes: 25,
        e2eeEnabled: e2ee,
        e2eePassphrase: e2ee ? 'secret-passphrase' : '',
      );

  DateTime clock() => DateTime.fromMillisecondsSinceEpoch(nowMs);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    nowMs = DateTime(2026, 12, 25, 10, 0).millisecondsSinceEpoch;
    hub = _FakeServerHub();
    phone = _TestDevice(
      hub: hub,
      deviceId: 'd_phone',
      capabilities: const PlatformCapabilities.android(),
      clock: clock,
      settings: baseSettings(),
    );
    laptop = _TestDevice(
      hub: hub,
      deviceId: 'd_laptop',
      capabilities: const PlatformCapabilities.windows(),
      clock: clock,
      settings: baseSettings(),
    );
    await phone.controller.syncCrossDeviceConnection();
    await laptop.controller.syncCrossDeviceConnection();
  });

  tearDown(() async {
    await phone.dispose();
    await laptop.dispose();
  });

  test('live mirror shows same session and blocks follower mutations', () async {
    phone.state.currentTask = 'مذاكرة رياضيات';
    phone.controller.start();
    await _pump();

    expect(phone.controller.crossDeviceRole, CrossDeviceSessionRole.owner);
    expect(laptop.controller.crossDeviceRole, CrossDeviceSessionRole.follower);
    expect(laptop.controller.activeSessionId, phone.controller.activeSessionId);
    expect(laptop.controller.endTimeEpochMs, phone.controller.endTimeEpochMs);
    expect(laptop.controller.remainingSec, phone.controller.remainingSec);
    expect(laptop.controller.running, isTrue);
    expect(laptop.state.currentTask, 'مذاكرة رياضيات');

    // Follower cannot pause, reset, or end the owner's session.
    laptop.controller.pause();
    laptop.controller.resetCurrentPhase();
    await laptop.controller.endSession();
    await _pump();

    expect(phone.controller.running, isTrue);
    expect(hub.wireRow!.isDeleted, isFalse);
    expect(await laptop.data.getAllPomodoroSessions(), isEmpty);
  });

  test(
      'hand-off phone->laptop keeps one id, one XP, honest telemetry, and blocks accidental phone resume',
      () async {
    phone.state.currentTask = 'كتابة المواصفة';
    phone.controller.start();
    await _pump();
    final originalId = phone.controller.activeSessionId!;
    final originalStartMs = phone.controller.sessionStartedAt!.millisecondsSinceEpoch;

    // Phone goes to background with screen on -> Android away telemetry.
    nowMs += 60 * 1000;
    await phone.controller.handleAppPaused();
    nowMs += 30 * 1000;
    await phone.controller.handleAppResumed();
    nowMs += 60 * 1000;

    // Hand off from phone -> laptop.
    final requested = await phone.controller.requestHandoff();
    await _pump();
    expect(requested, isTrue);
    expect(phone.controller.isHandoffRequestedByMe, isTrue);
    expect(laptop.controller.canAcceptRemoteHandoff, isTrue);
    // Phone keeps running while waiting for acceptance.
    expect(phone.controller.isTicking, isTrue);

    final accepted = await laptop.controller.acceptHandoff();
    await _pump();
    expect(accepted, isTrue);

    // Phone immediately yields, cancels alarm, stops ticking, refuses resume.
    expect(phone.controller.crossDeviceRole, CrossDeviceSessionRole.yielded);
    expect(phone.controller.isTicking, isFalse);
    expect(phone.alarm.cancelled, greaterThan(0));

    final cancelsBefore = phone.alarm.cancelled;
    phone.controller.start();
    phone.controller.toggleStartPause();
    await _pump();
    expect(phone.controller.isTicking, isFalse);
    expect(phone.alarm.cancelled, cancelsBefore);

    // Laptop collects Windows unfocused telemetry without touching Android away.
    nowMs += 120 * 1000;
    laptop.controller.noteWindowUnfocused(atMs: nowMs);
    nowMs += 45 * 1000;
    laptop.controller.noteWindowFocused(atMs: nowMs);

    // Advance to completion (25 minutes total).
    nowMs = laptop.controller.endTimeEpochMs!;
    await laptop.controller.completeCurrentPhase();
    await _pump();

    // Exactly ONE row written on laptop, ZERO rows on phone.
    final laptopRows = await laptop.data.getAllPomodoroSessions();
    final phoneRows = await phone.data.getAllPomodoroSessions();
    expect(phoneRows, isEmpty);
    expect(laptopRows, hasLength(1));

    final row = laptopRows.single;
    expect(row.id, originalId);
    expect(row.startedAt, originalStartMs);
    expect(row.xpEarned, greaterThan(0));
    expect(row.handoffCount, 1);
    expect(row.pauseCount, 0);
    expect(row.totalPauseSec, 0);
    expect(row.awayCount, 1);
    expect(row.awaySec, 30);
    expect(row.unfocusedSec, 45);
    expect(row.longestFocusSec, 25 * 60);
    expect(row.endedReason, PomodoroSession.reasonCompleted);

    // Tombstone cleared yielded phone back to idle local state.
    expect(phone.controller.crossDeviceRole, CrossDeviceSessionRole.local);
    expect(phone.controller.activeSessionId, isNull);
  });

  test('hand-off timeout keeps owner running and clears request flag',
      () async {
    phone.controller.start();
    await _pump();

    final ok = await phone.controller.requestHandoff();
    expect(ok, isTrue);
    expect(phone.controller.isHandoffRequestedByMe, isTrue);

    await Future<void>.delayed(const Duration(milliseconds: 120));
    await _pump();

    expect(phone.controller.crossDeviceRole, CrossDeviceSessionRole.owner);
    expect(phone.controller.isHandoffRequestedByMe, isFalse);
    expect(phone.controller.isTicking, isTrue);
    expect(phone.snacks, isNotEmpty);
  });

  test(
      'offline partition: stale lease takeover prevents split brain and loser writes no abandoned row',
      () async {
    phone.controller.start();
    await _pump();
    final sessionId = phone.controller.activeSessionId!;

    // Phone loses network mid-session; timer keeps running locally.
    phone.realtime.offline = true;
    nowMs += ActivePomodoroRecord.staleLeaseMs + 5000;
    expect(phone.controller.running, isTrue);
    expect(phone.controller.isTicking, isTrue);

    // Laptop sees stale lease and claims ownership.
    expect(laptop.controller.isRemoteLeaseStale, isTrue);
    final claimed = await laptop.controller.takeOverStaleLease();
    await _pump();
    expect(claimed, isTrue);
    expect(laptop.controller.crossDeviceRole, CrossDeviceSessionRole.owner);

    // Phone comes back online and reconciles -> yields, writes ZERO rows!
    phone.realtime.reconnect();
    await _pump();
    expect(phone.controller.crossDeviceRole, CrossDeviceSessionRole.yielded);
    expect(phone.controller.isTicking, isFalse);
    expect(await phone.data.getAllPomodoroSessions(), isEmpty);

    // Laptop completes -> single completed row, never overwritten.
    nowMs = laptop.controller.endTimeEpochMs!;
    await laptop.controller.completeCurrentPhase();
    await _pump();

    final laptopRows = await laptop.data.getAllPomodoroSessions();
    expect(laptopRows, hasLength(1));
    expect(laptopRows.single.id, sessionId);
    expect(laptopRows.single.endedReason, PomodoroSession.reasonCompleted);
    expect(await phone.data.getAllPomodoroSessions(), isEmpty);
  });

  test('confirmed takeBackYieldedSession moves ownership back cleanly',
      () async {
    phone.controller.start();
    await _pump();
    await phone.controller.requestHandoff();
    await laptop.controller.acceptHandoff();
    await _pump();

    expect(phone.controller.crossDeviceRole, CrossDeviceSessionRole.yielded);
    expect(laptop.controller.crossDeviceRole, CrossDeviceSessionRole.owner);

    final tookBack = await phone.controller.takeBackYieldedSession();
    await _pump();

    expect(tookBack, isTrue);
    expect(phone.controller.crossDeviceRole, CrossDeviceSessionRole.owner);
    expect(phone.controller.handoffCount, 2);
    expect(laptop.controller.crossDeviceRole, CrossDeviceSessionRole.yielded);
    expect(laptop.controller.isTicking, isFalse);
  });

  test('Android hardMode hand-off to Windows clears effectiveHardMode cleanly',
      () async {
    phone.controller.setHardMode(true);
    phone.controller.start();
    await _pump();
    await phone.controller.requestHandoff();
    await laptop.controller.acceptHandoff();
    await _pump();

    expect(laptop.controller.effectiveHardMode, isFalse);
    expect(laptop.controller.hardModeBroken, isFalse);
  });

  test('E2EE encrypts taskText on wire and decrypts across devices', () async {
    await phone.dispose();
    await laptop.dispose();
    hub = _FakeServerHub();
    phone = _TestDevice(
      hub: hub,
      deviceId: 'd_phone_e2ee',
      capabilities: const PlatformCapabilities.android(),
      clock: clock,
      settings: baseSettings(e2ee: true),
    );
    laptop = _TestDevice(
      hub: hub,
      deviceId: 'd_laptop_e2ee',
      capabilities: const PlatformCapabilities.windows(),
      clock: clock,
      settings: baseSettings(e2ee: true),
    );
    await phone.controller.syncCrossDeviceConnection();
    await laptop.controller.syncCrossDeviceConnection();

    const secretTask = 'مهمة سرية خاصة';
    phone.state.currentTask = secretTask;
    phone.controller.start();
    await _pump();

    // Wire JSON never leaks plaintext.
    expect(jsonEncode(hub.wireRow!.toJson()), isNot(contains(secretTask)));
    // Laptop decrypts it cleanly for display and completion.
    expect(laptop.state.currentTask, secretTask);

    await phone.controller.requestHandoff();
    await laptop.controller.acceptHandoff();
    await _pump();
    nowMs = laptop.controller.endTimeEpochMs!;
    await laptop.controller.completeCurrentPhase();
    await _pump();

    final rows = await laptop.data.getAllPomodoroSessions();
    expect(rows.single.taskText, secretTask);
  });

  test('remote finish during offline partition stops owner without colliding row',
      () async {
    phone.controller.start();
    await _pump();
    phone.realtime.offline = true;

    nowMs += ActivePomodoroRecord.staleLeaseMs + 5000;
    expect(await laptop.controller.takeOverStaleLease(), isTrue);
    nowMs = laptop.controller.endTimeEpochMs!;
    await laptop.controller.completeCurrentPhase();
    await _pump();

    // Phone reconnects only AFTER laptop already completed & tombstoned.
    phone.realtime.reconnect();
    await _pump();

    expect(phone.controller.crossDeviceRole, CrossDeviceSessionRole.local);
    expect(phone.controller.isTicking, isFalse);
    expect(phone.controller.activeSessionId, isNull);
    expect(await phone.data.getAllPomodoroSessions(), isEmpty);
  });

  test('yielding awaits clearing saaty_active_pomo_v1 before returning',
      () async {
    phone.controller.start();
    await _pump();
    final prefs = await SharedPreferences.getInstance();
    final phoneSnapshot = prefs.getString('saaty_active_pomo_v1')!;

    // Take phone offline so laptop's takeover doesn't collide with phone's
    // shared in-memory SharedPreferences until phone reconciles directly.
    phone.realtime.offline = true;
    nowMs += ActivePomodoroRecord.staleLeaseMs + 5000;
    expect(await laptop.controller.takeOverStaleLease(), isTrue);
    await _pump();

    // Restore phone's pre-yield snapshot, then bring phone back online so
    // phone's _yieldToRemote() runs and awaits clearing saaty_active_pomo_v1.
    await prefs.setString('saaty_active_pomo_v1', phoneSnapshot);
    expect(phone.controller.crossDeviceRole, CrossDeviceSessionRole.owner);
    phone.realtime.reconnect();
    await _pump();

    expect(phone.controller.crossDeviceRole, CrossDeviceSessionRole.yielded);
    expect(prefs.getString('saaty_active_pomo_v1'), isNull);
  });

  test(
      'restorePersistedSession checks server first when cross-device is live',
      () async {
    // 1. Live session handed off to laptop, but phone still has stale snapshot.
    phone.controller.start();
    await _pump();
    final sessionId = phone.controller.activeSessionId!;
    final staleSnapshot = (await SharedPreferences.getInstance())
        .getString('saaty_active_pomo_v1')!;

    await phone.controller.requestHandoff();
    await laptop.controller.acceptHandoff();
    await _pump();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('saaty_active_pomo_v1', staleSnapshot);

    final restartedPhone = _TestDevice(
      hub: hub,
      deviceId: 'd_phone',
      capabilities: const PlatformCapabilities.android(),
      clock: () => DateTime.fromMillisecondsSinceEpoch(nowMs),
      settings: baseSettings(),
    );
    await restartedPhone.controller.restorePersistedSession();

    expect(
      restartedPhone.controller.crossDeviceRole,
      CrossDeviceSessionRole.yielded,
    );
    expect(restartedPhone.controller.isTicking, isFalse);
    expect(restartedPhone.controller.activeSessionId, sessionId);
    expect(prefs.getString('saaty_active_pomo_v1'), isNull);
    restartedPhone.controller.dispose();

    // 2. Same session already finished & tombstoned on server, and local
    // snapshot is past endTimeEpochMs: must NOT close/write a colliding row.
    final expiredMap = Map<String, dynamic>.from(
      jsonDecode(staleSnapshot) as Map,
    );
    expiredMap['endTimeEpochMs'] = nowMs - 60 * 1000;
    await prefs.setString('saaty_active_pomo_v1', jsonEncode(expiredMap));

    nowMs = laptop.controller.endTimeEpochMs!;
    await laptop.controller.completeCurrentPhase();
    await _pump();

    final secondRestart = _TestDevice(
      hub: hub,
      deviceId: 'd_phone',
      capabilities: const PlatformCapabilities.android(),
      clock: () => DateTime.fromMillisecondsSinceEpoch(nowMs),
      settings: baseSettings(),
    );
    await secondRestart.controller.restorePersistedSession();

    expect(
      secondRestart.controller.crossDeviceRole,
      CrossDeviceSessionRole.local,
    );
    expect(secondRestart.controller.isTicking, isFalse);
    expect(prefs.getString('saaty_active_pomo_v1'), isNull);
    expect(await secondRestart.data.getAllPomodoroSessions(), isEmpty);
    secondRestart.controller.dispose();
  });

  test('a remote row left running past its end is dropped, not mirrored',
      () async {
    phone.controller.start();
    await _pump();
    expect(laptop.controller.crossDeviceRole, CrossDeviceSessionRole.follower);

    // The owner went away mid-session: its last heartbeat and the session's
    // planned end are both hours behind the clock now, while the row still
    // says running.
    final endMs = laptop.controller.endTimeEpochMs!;
    nowMs = endMs + 41 * 3600 * 1000;
    hub.wireRow = hub.wireRow!.copyWith(
      ownerHeartbeatAt: endMs - 60000,
      rev: hub.wireRow!.rev + 1,
    );
    hub.broadcast();
    await _pump();

    expect(laptop.controller.crossDeviceRole, CrossDeviceSessionRole.local);
    expect(laptop.controller.isRemoteControlled, isFalse);
    expect(laptop.controller.remoteEndedPlatform, 'android');
    expect(laptop.controller.remainingSec, greaterThanOrEqualTo(0));

    laptop.controller.dismissRemoteEndedNote();
    expect(laptop.controller.remoteEndedPlatform, isNull);
  });

  test('a follower floors a stale row at zero instead of counting overtime',
      () async {
    phone.controller.start();
    await _pump();
    final endMs = laptop.controller.endTimeEpochMs!;

    // Two seconds past the end with no heartbeat: the gap is the row's age,
    // not time the owner spent focusing, so it must not draw as overtime.
    nowMs = endMs + 2000;
    hub.wireRow = hub.wireRow!.copyWith(
      ownerHeartbeatAt: nowMs - 10 * 60 * 1000,
      rev: hub.wireRow!.rev + 1,
    );
    hub.broadcast();
    await _pump();

    expect(laptop.controller.crossDeviceRole, CrossDeviceSessionRole.follower);
    expect(laptop.controller.isRemoteLeaseStale, isTrue);
    expect(laptop.controller.remainingSec, 0);
  });

  test('a dead remote row cannot be taken over', () async {
    phone.controller.start();
    await _pump();
    final endMs = laptop.controller.endTimeEpochMs!;

    nowMs = endMs + 41 * 3600 * 1000;
    expect(laptop.controller.isRemoteLeaseStale, isTrue);
    expect(await laptop.controller.takeOverStaleLease(), isFalse);
    expect(hub.wireRow!.ownerDevice, 'd_phone');
    expect(hub.wireRow!.isDeleted, isFalse);
  });

  test('a briefly silent owner can still be taken over inside the grace window',
      () async {
    phone.controller.start();
    await _pump();
    final endMs = laptop.controller.endTimeEpochMs!;

    nowMs = endMs + 60 * 1000;
    expect(laptop.controller.isRemoteLeaseStale, isTrue);
    expect(await laptop.controller.takeOverStaleLease(), isTrue);
    expect(hub.wireRow!.ownerDevice, 'd_laptop');
  });

  test('quitting after the session end tombstones the owned row', () async {
    phone.controller.start();
    await _pump();
    final endMs = phone.controller.endTimeEpochMs!;

    nowMs = endMs + 60 * 1000;
    await phone.controller.tombstoneOwnedIfOver();

    expect(hub.wireRow!.isDeleted, isTrue);
    expect(phone.controller.crossDeviceRole, CrossDeviceSessionRole.local);
  });

  test('quitting mid-session keeps the row for the other device', () async {
    phone.controller.start();
    await _pump();

    nowMs = phone.controller.endTimeEpochMs! - 60 * 1000;
    await phone.controller.tombstoneOwnedIfOver();

    expect(hub.wireRow!.isDeleted, isFalse);
    expect(phone.controller.crossDeviceRole, CrossDeviceSessionRole.owner);
  });
}
