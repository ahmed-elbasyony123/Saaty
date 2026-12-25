import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:realtime_client/realtime_client.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/clerk_session_gateway.dart';
import 'package:saaty_journal/services/active_session_service.dart';

/// In-memory CAS store enforcing the exact PostgREST predicates used by
/// [SupabaseActiveSessionStore].
class InMemoryActiveSessionStore implements ActiveSessionStore {
  ActivePomodoroRecord? row;

  ActivePomodoroRecord _store(ActivePomodoroRecord wireRecord, AppSettings s) {
    // Store wire-encoded state so E2EE tests can inspect ciphertext directly.
    row = wireRecord;
    return ActivePomodoroRecord.fromRemote(wireRecord.toJson(), s);
  }

  @override
  Future<ActivePomodoroRecord?> fetchActive({
    required AppSettings settings,
  }) async {
    final current = row;
    if (current == null) return null;
    return ActivePomodoroRecord.fromRemote(current.toJson(), settings);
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
    final encoded = ActiveSessionCodec.encodeStateForWire(state, settings);
    final current = row;
    if (current != null && !current.isDeleted) return null;
    final nextRev = current == null ? 0 : current.rev + 1;
    final wire = ActivePomodoroRecord(
      userId: settings.syncUserId,
      sessionId: sessionId,
      ownerDevice: ownerDevice,
      ownerPlatform: ownerPlatform,
      state: encoded,
      rev: nextRev,
      ownerHeartbeatAt: nowMs,
      handoffState: 'none',
      updatedAt: nowMs,
    );
    return _store(wire, settings);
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
    final current = row;
    if (current == null ||
        current.isDeleted ||
        current.rev != expectedRev ||
        current.ownerDevice != ownerDevice) {
      return null;
    }
    final encoded = ActiveSessionCodec.encodeStateForWire(state, settings);
    final wire = current.copyWith(
      state: encoded,
      rev: expectedRev + 1,
      ownerHeartbeatAt: nowMs,
      updatedAt: nowMs,
      handoffState: clearHandoff ? null : handoffState,
      handoffByDevice: clearHandoff ? null : handoffByDevice,
      handoffAt: clearHandoff ? null : handoffAt,
      clearHandoff: clearHandoff,
    );
    return _store(wire, settings);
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
    final current = row;
    if (current == null ||
        current.isDeleted ||
        current.rev != expectedRev ||
        current.handoffState != 'requested') {
      return null;
    }
    final encoded = ActiveSessionCodec.encodeStateForWire(state, settings);
    final wire = current.copyWith(
      ownerDevice: newOwnerDevice,
      ownerPlatform: newOwnerPlatform,
      state: encoded,
      rev: expectedRev + 1,
      ownerHeartbeatAt: nowMs,
      updatedAt: nowMs,
      clearHandoff: true,
    );
    return _store(wire, settings);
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
    final current = row;
    if (current == null ||
        current.isDeleted ||
        current.rev != expectedRev ||
        current.ownerHeartbeatAt > staleCutoffMs) {
      return null;
    }
    final encoded = ActiveSessionCodec.encodeStateForWire(state, settings);
    final wire = current.copyWith(
      ownerDevice: newOwnerDevice,
      ownerPlatform: newOwnerPlatform,
      state: encoded,
      rev: expectedRev + 1,
      ownerHeartbeatAt: nowMs,
      updatedAt: nowMs,
      clearHandoff: true,
    );
    return _store(wire, settings);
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
    final current = row;
    if (current == null || current.isDeleted || current.rev != expectedRev) {
      return null;
    }
    final encoded = ActiveSessionCodec.encodeStateForWire(state, settings);
    final wire = current.copyWith(
      ownerDevice: newOwnerDevice,
      ownerPlatform: newOwnerPlatform,
      state: encoded,
      rev: expectedRev + 1,
      ownerHeartbeatAt: nowMs,
      updatedAt: nowMs,
      clearHandoff: true,
    );
    return _store(wire, settings);
  }

  @override
  Future<ActivePomodoroRecord?> tombstoneActive({
    required AppSettings settings,
    required int expectedRev,
    required String ownerDevice,
    required int nowMs,
  }) async {
    final current = row;
    if (current == null ||
        current.isDeleted ||
        current.rev != expectedRev ||
        current.ownerDevice != ownerDevice) {
      return null;
    }
    final wire = current.copyWith(
      rev: expectedRev + 1,
      deletedAt: nowMs,
      updatedAt: nowMs,
      clearHandoff: true,
    );
    return _store(wire, settings);
  }
}

class _FakeRealtimeChannel extends RealtimeChannel {
  _FakeRealtimeChannel(_FakeRealtimeClient client, String topic)
      : super(topic, client);

  void Function(dynamic payload)? systemCb;
  void Function(RealtimeSubscribeStatus status, Object? error)? subscribeCb;

  @override
  RealtimeChannel onPostgresChanges({
    required PostgresChangeEvent event,
    String? schema,
    String? table,
    PostgresChangeFilter? filter,
    List<PostgresChangeFilter>? filters,
    List<String>? select,
    required void Function(PostgresChangePayload payload) callback,
  }) =>
      this;

  @override
  RealtimeChannel onSystemEvents(void Function(dynamic payload) callback) {
    systemCb = callback;
    return this;
  }

  @override
  RealtimeChannel subscribe([
    void Function(RealtimeSubscribeStatus status, Object? error)? callback,
    Duration? timeout,
  ]) {
    subscribeCb = callback;
    return this;
  }

  @override
  Future<String> unsubscribe([Duration? timeout]) async => 'ok';
}

class _FakeRealtimeClient extends RealtimeClient {
  _FakeRealtimeClient() : super('wss://example.supabase.co/realtime/v1');

  final List<String?> setAuthCalls = [];
  _FakeRealtimeChannel? lastChannel;
  bool disconnected = false;

  @override
  RealtimeChannel channel(
    String topic, [
    RealtimeChannelConfig config = const RealtimeChannelConfig(),
  ]) {
    final ch = _FakeRealtimeChannel(this, topic);
    lastChannel = ch;
    return ch;
  }

  @override
  Future<void> setAuth(String? token) async {
    setAuthCalls.add(token);
  }

  @override
  Future<String> removeChannel(RealtimeChannel channel) async => 'ok';

  @override
  Future<void> disconnect({int? code, String? reason}) async {
    disconnected = true;
  }
}

void main() {
  final plainSettings = AppSettings(
    syncUserId: 'user_abc',
    supabaseUrl: 'https://example.supabase.co',
    supabaseAnonKey: 'sb_publishable_test',
  );

  group('ActiveSessionStore CAS invariants', () {
    test('concurrent start allows only one active session', () async {
      final store = InMemoryActiveSessionStore();
      final r1 = await store.startOrReplaceActive(
        settings: plainSettings,
        sessionId: 'p_1',
        ownerDevice: 'd_phone',
        ownerPlatform: 'android',
        state: {'running': true, 'taskText': 'تقرير'},
        nowMs: 1000,
      );
      final r2 = await store.startOrReplaceActive(
        settings: plainSettings,
        sessionId: 'p_2',
        ownerDevice: 'd_laptop',
        ownerPlatform: 'windows',
        state: {'running': true, 'taskText': 'أخرى'},
        nowMs: 1010,
      );
      expect(r1, isNotNull);
      expect(r1!.rev, 0);
      expect(r1.ownerDevice, 'd_phone');
      expect(r2, isNull);
    });

    test('two racing owner writes on same rev allow exactly one winner',
        () async {
      final store = InMemoryActiveSessionStore();
      await store.startOrReplaceActive(
        settings: plainSettings,
        sessionId: 'p_1',
        ownerDevice: 'd_phone',
        ownerPlatform: 'android',
        state: {'running': true, 'taskText': 'A'},
        nowMs: 1000,
      );
      final results = await Future.wait([
        store.patchAsOwner(
          settings: plainSettings,
          expectedRev: 0,
          ownerDevice: 'd_phone',
          state: {'running': true, 'taskText': 'B1'},
          nowMs: 2000,
        ),
        store.patchAsOwner(
          settings: plainSettings,
          expectedRev: 0,
          ownerDevice: 'd_phone',
          state: {'running': true, 'taskText': 'B2'},
          nowMs: 2001,
        ),
      ]);
      expect(results.whereType<ActivePomodoroRecord>().length, 1);
      expect(store.row!.rev, 1);
    });

    test('hand-off race: only one follower claims ownership', () async {
      final store = InMemoryActiveSessionStore();
      await store.startOrReplaceActive(
        settings: plainSettings,
        sessionId: 'p_1',
        ownerDevice: 'd_phone',
        ownerPlatform: 'android',
        state: {'running': true, 'taskText': 'مذاكرة'},
        nowMs: 1000,
      );
      final req = await store.patchAsOwner(
        settings: plainSettings,
        expectedRev: 0,
        ownerDevice: 'd_phone',
        state: {'running': true, 'taskText': 'مذاكرة'},
        nowMs: 2000,
        handoffState: 'requested',
        handoffByDevice: 'd_phone',
        handoffAt: 2000,
      );
      expect(req!.isHandoffRequested, isTrue);

      final claims = await Future.wait([
        store.claimHandoff(
          settings: plainSettings,
          expectedRev: 1,
          newOwnerDevice: 'd_laptop_1',
          newOwnerPlatform: 'windows',
          state: {'running': true, 'taskText': 'مذاكرة', 'handoffCount': 1},
          nowMs: 3000,
        ),
        store.claimHandoff(
          settings: plainSettings,
          expectedRev: 1,
          newOwnerDevice: 'd_laptop_2',
          newOwnerPlatform: 'windows',
          state: {'running': true, 'taskText': 'مذاكرة', 'handoffCount': 1},
          nowMs: 3001,
        ),
      ]);
      final winners = claims.whereType<ActivePomodoroRecord>().toList();
      expect(winners.length, 1);
      expect(winners.single.rev, 2);
      expect(winners.single.handoffState, 'none');
    });

    test('stale lease rejects fresh heartbeat and permits single takeover',
        () async {
      final store = InMemoryActiveSessionStore();
      await store.startOrReplaceActive(
        settings: plainSettings,
        sessionId: 'p_1',
        ownerDevice: 'd_phone',
        ownerPlatform: 'android',
        state: {'running': true, 'taskText': 'مذاكرة'},
        nowMs: 10000,
      );
      // Only 60s elapsed (< 90s stale lease).
      final early = await store.claimStaleLease(
        settings: plainSettings,
        expectedRev: 0,
        staleCutoffMs: 70000 - ActivePomodoroRecord.staleLeaseMs,
        newOwnerDevice: 'd_laptop',
        newOwnerPlatform: 'windows',
        state: {'running': true, 'taskText': 'مذاكرة'},
        nowMs: 70000,
      );
      expect(early, isNull);

      // 95s elapsed (>= 90s stale lease): only one of two racing devices wins.
      final now = 10000 + ActivePomodoroRecord.staleLeaseMs + 5000;
      final cutoff = now - ActivePomodoroRecord.staleLeaseMs;
      final racers = await Future.wait([
        store.claimStaleLease(
          settings: plainSettings,
          expectedRev: 0,
          staleCutoffMs: cutoff,
          newOwnerDevice: 'd_laptop_a',
          newOwnerPlatform: 'windows',
          state: {'running': true, 'taskText': 'مذاكرة'},
          nowMs: now,
        ),
        store.claimStaleLease(
          settings: plainSettings,
          expectedRev: 0,
          staleCutoffMs: cutoff,
          newOwnerDevice: 'd_laptop_b',
          newOwnerPlatform: 'windows',
          state: {'running': true, 'taskText': 'مذاكرة'},
          nowMs: now,
        ),
      ]);
      expect(racers.whereType<ActivePomodoroRecord>().length, 1);
      expect(store.row!.rev, 1);
    });

    test('forceTakeover checks rev and tombstone enables replacement',
        () async {
      final store = InMemoryActiveSessionStore();
      await store.startOrReplaceActive(
        settings: plainSettings,
        sessionId: 'p_1',
        ownerDevice: 'd_laptop',
        ownerPlatform: 'windows',
        state: {'running': true, 'taskText': 'كود'},
        nowMs: 1000,
      );
      expect(
        await store.forceTakeover(
          settings: plainSettings,
          expectedRev: 99,
          newOwnerDevice: 'd_phone',
          newOwnerPlatform: 'android',
          state: {'running': true, 'taskText': 'كود'},
          nowMs: 2000,
        ),
        isNull,
      );
      final taken = await store.forceTakeover(
        settings: plainSettings,
        expectedRev: 0,
        newOwnerDevice: 'd_phone',
        newOwnerPlatform: 'android',
        state: {'running': true, 'taskText': 'كود'},
        nowMs: 2000,
      );
      expect(taken!.ownerDevice, 'd_phone');
      expect(taken.rev, 1);

      final tomb = await store.tombstoneActive(
        settings: plainSettings,
        expectedRev: 1,
        ownerDevice: 'd_phone',
        nowMs: 3000,
      );
      expect(tomb!.isDeleted, isTrue);
      expect(tomb.rev, 2);

      final replaced = await store.startOrReplaceActive(
        settings: plainSettings,
        sessionId: 'p_2',
        ownerDevice: 'd_laptop',
        ownerPlatform: 'windows',
        state: {'running': true, 'taskText': 'جلسة جديدة'},
        nowMs: 4000,
      );
      expect(replaced, isNotNull);
      expect(replaced!.isDeleted, isFalse);
      expect(replaced.sessionId, 'p_2');
      expect(replaced.rev, 3);
    });
  });

  group('ActiveSessionCodec E2EE', () {
    test('encrypts taskText on wire and never leaks plaintext when E2EE enabled',
        () async {
      final secret = 'كلمة سر حساسة جداً';
      final e2eeSettings = AppSettings(
        syncUserId: 'user_abc',
        supabaseUrl: 'https://example.supabase.co',
        supabaseAnonKey: 'sb_publishable_test',
        e2eeEnabled: true,
        e2eePassphrase: 'my-strong-passphrase',
      );
      final wrongOrMissing = AppSettings(
        syncUserId: 'user_abc',
        supabaseUrl: 'https://example.supabase.co',
        supabaseAnonKey: 'sb_publishable_test',
      );

      final store = InMemoryActiveSessionStore();
      await store.startOrReplaceActive(
        settings: e2eeSettings,
        sessionId: 'p_enc',
        ownerDevice: 'd_phone',
        ownerPlatform: 'android',
        state: {'running': true, 'taskText': secret},
        nowMs: 1000,
      );

      final wireJson = jsonEncode(store.row!.toJson());
      expect(wireJson, isNot(contains(secret)));
      expect(
        store.row!.state['taskText'].toString(),
        startsWith('ENC3::'),
      );

      final unlocked = await store.fetchActive(settings: e2eeSettings);
      expect(unlocked!.needsPassphrase, isFalse);
      expect(unlocked.state['taskText'], secret);

      final locked = await store.fetchActive(settings: wrongOrMissing);
      expect(locked!.needsPassphrase, isTrue);
      expect(locked.state['taskText'], '');
    });
  });

  group('SupabaseActiveSessionRealtime lifecycle', () {
    test(
        'forwards rotated tokens via setAuth and reconnects only on real errors',
        () async {
      final tokenController = StreamController<String>.broadcast();
      addTearDown(tokenController.close);
      final clerk = FakeClerkSessionGateway(
        isConfigured: true,
        isSignedIn: true,
        userId: 'user_abc',
        token: 'jwt_1',
        tokenStream: tokenController.stream,
      );
      final createdClients = <_FakeRealtimeClient>[];
      final realtime = SupabaseActiveSessionRealtime(
        clerk: clerk,
        backoffDelays: const [Duration(milliseconds: 20)],
        backupTokenPollInterval: const Duration(hours: 1),
        clientFactory: (_, __, ___) {
          final c = _FakeRealtimeClient();
          createdClients.add(c);
          return c;
        },
      );
      addTearDown(realtime.disconnect);

      var reconnectCount = 0;
      realtime.reconnected.listen((_) => reconnectCount += 1);

      await realtime.connect(plainSettings);
      expect(createdClients.length, 1);
      final first = createdClients.first;

      // Server confirms postgres_changes ready -> live, NOT a reconnect.
      first.lastChannel!.systemCb!({
        'extension': 'postgres_changes',
        'status': 'ok',
      });
      await Future<void>.delayed(Duration.zero);
      expect(realtime.connectionState, ActiveSessionConnectionState.live);
      expect(reconnectCount, 0);

      // Rotated token emitted -> forwarded to setAuth.
      tokenController.add('jwt_2');
      await Future<void>.delayed(Duration.zero);
      expect(first.setAuthCalls, ['jwt_2']);

      // Normal re-ack after setAuth must NOT emit reconnected.
      first.lastChannel!.systemCb!({
        'extension': 'postgres_changes',
        'status': 'ok',
      });
      await Future<void>.delayed(Duration.zero);
      expect(reconnectCount, 0);

      // channelError triggers reconnect with fresh client and emits reconnected.
      first.lastChannel!.subscribeCb!(
        RealtimeSubscribeStatus.channelError,
        'token expired',
      );
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(createdClients.length, 2);
      expect(first.disconnected, isTrue);

      createdClients.last.lastChannel!.systemCb!({
        'extension': 'postgres_changes',
        'status': 'ok',
      });
      await Future<void>.delayed(Duration.zero);
      expect(realtime.connectionState, ActiveSessionConnectionState.live);
      expect(reconnectCount, 1);
    });
  });
}
