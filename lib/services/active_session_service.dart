import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:realtime_client/realtime_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_models.dart';
import '../platform/clerk_session_gateway.dart';
import 'app_log.dart';
import 'cloud_sync_service.dart';
import 'security_service.dart';

/// Connection status of the live active-Pomodoro Realtime channel.
enum ActiveSessionConnectionState {
  disconnected,
  connecting,
  live,
  reconnecting,
}

/// Snapshot of the single `saaty_active_pomodoro` row for the signed-in user.
class ActivePomodoroRecord {
  const ActivePomodoroRecord({
    required this.userId,
    required this.sessionId,
    required this.ownerDevice,
    required this.ownerPlatform,
    required this.state,
    required this.rev,
    required this.ownerHeartbeatAt,
    required this.handoffState,
    required this.updatedAt,
    this.handoffByDevice,
    this.handoffAt,
    this.deletedAt,
    this.needsPassphrase = false,
  });

  static const Duration heartbeatInterval = Duration(seconds: 15);
  static const int staleLeaseMs = 90 * 1000;
  static const Duration handoffTimeout = Duration(seconds: 60);

  final String userId;
  final String sessionId;
  final String ownerDevice;
  final String? ownerPlatform;

  /// Decoded in-flight session map (matches `TimerSessionController._persist`
  /// plus `telemetry` and `handoffCount`). `taskText` is decrypted when the
  /// matching E2EE passphrase is available, or `''` when locked behind a
  /// missing passphrase.
  final Map<String, dynamic> state;
  final int rev;
  final int ownerHeartbeatAt;
  final String handoffState;
  final String? handoffByDevice;
  final int? handoffAt;
  final int updatedAt;
  final int? deletedAt;

  /// True when the wire payload contained an encrypted `taskText` that could
  /// not be opened on this device (no matching passphrase).
  final bool needsPassphrase;

  bool get isDeleted => deletedAt != null;

  bool get isHandoffRequested => handoffState == 'requested' && !isDeleted;

  bool isLeaseStale(int nowMs, {int staleMs = staleLeaseMs}) =>
      !isDeleted && ownerHeartbeatAt > 0 && (nowMs - ownerHeartbeatAt) >= staleMs;

  ActivePomodoroRecord copyWith({
    String? userId,
    String? sessionId,
    String? ownerDevice,
    String? ownerPlatform,
    Map<String, dynamic>? state,
    int? rev,
    int? ownerHeartbeatAt,
    String? handoffState,
    String? handoffByDevice,
    int? handoffAt,
    int? updatedAt,
    int? deletedAt,
    bool? needsPassphrase,
    bool clearHandoff = false,
    bool clearDeletedAt = false,
  }) {
    return ActivePomodoroRecord(
      userId: userId ?? this.userId,
      sessionId: sessionId ?? this.sessionId,
      ownerDevice: ownerDevice ?? this.ownerDevice,
      ownerPlatform: ownerPlatform ?? this.ownerPlatform,
      state: state ?? this.state,
      rev: rev ?? this.rev,
      ownerHeartbeatAt: ownerHeartbeatAt ?? this.ownerHeartbeatAt,
      handoffState: clearHandoff ? 'none' : (handoffState ?? this.handoffState),
      handoffByDevice:
          clearHandoff ? null : (handoffByDevice ?? this.handoffByDevice),
      handoffAt: clearHandoff ? null : (handoffAt ?? this.handoffAt),
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      needsPassphrase: needsPassphrase ?? this.needsPassphrase,
    );
  }

  /// Decodes a remote PostgREST / Realtime row and decrypts `state.taskText`
  /// when E2EE ciphertext is present.
  factory ActivePomodoroRecord.fromRemote(
    Map<String, dynamic> row,
    AppSettings settings,
  ) {
    final rawState = row['state'];
    final wireState = rawState is Map
        ? Map<String, dynamic>.from(rawState)
        : <String, dynamic>{};
    final decoded = ActiveSessionCodec.decodeStateFromWire(wireState, settings);
    return ActivePomodoroRecord(
      userId: row['user_id']?.toString() ?? '',
      sessionId: row['session_id']?.toString() ?? '',
      ownerDevice: row['owner_device']?.toString() ?? '',
      ownerPlatform: row['owner_platform'] as String?,
      state: decoded.state,
      rev: (row['rev'] as num?)?.toInt() ?? 0,
      ownerHeartbeatAt: (row['owner_heartbeat_at'] as num?)?.toInt() ?? 0,
      handoffState: row['handoff_state']?.toString() ?? 'none',
      handoffByDevice: row['handoff_by_device'] as String?,
      handoffAt: (row['handoff_at'] as num?)?.toInt(),
      updatedAt: (row['updated_at'] as num?)?.toInt() ?? 0,
      deletedAt: (row['deleted_at'] as num?)?.toInt(),
      needsPassphrase: decoded.needsPassphrase,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'user_id': userId,
        'session_id': sessionId,
        'owner_device': ownerDevice,
        'owner_platform': ownerPlatform,
        'state': state,
        'rev': rev,
        'owner_heartbeat_at': ownerHeartbeatAt,
        'handoff_state': handoffState,
        'handoff_by_device': handoffByDevice,
        'handoff_at': handoffAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };
}

/// Pure E2EE codec for `saaty_active_pomodoro.state`.
class ActiveSessionCodec {
  const ActiveSessionCodec._();

  /// Returns a copy of [state] ready for network storage.
  ///
  /// When E2EE is enabled with a non-empty passphrase, `taskText` is encrypted
  /// with [SecurityService.encryptText] so plaintext task names never leave
  /// the device.
  static Map<String, dynamic> encodeStateForWire(
    Map<String, dynamic> state,
    AppSettings settings,
  ) {
    final copy = Map<String, dynamic>.from(state);
    if (settings.e2eeEnabled && settings.e2eePassphrase.trim().isNotEmpty) {
      final rawTask = (copy['taskText'] as String?) ?? '';
      copy['taskText'] = SecurityService.encryptText(
        rawTask,
        settings.e2eePassphrase,
      );
    }
    return copy;
  }

  /// Returns a copy of [wireState] safe for UI/controller consumption.
  ///
  /// Uses [CloudSyncService.guardPulledText] so encrypted `taskText` is either
  /// decrypted or replaced with `''` (`needsPassphrase = true`) rather than
  /// exposing raw `ENC2::` ciphertext.
  static ({Map<String, dynamic> state, bool needsPassphrase})
      decodeStateFromWire(
    Map<String, dynamic> wireState,
    AppSettings settings,
  ) {
    final copy = Map<String, dynamic>.from(wireState);
    final rawTask = (copy['taskText'] as String?) ?? '';
    final guarded = CloudSyncService.guardPulledText(rawTask, settings);
    if (guarded.text == null) {
      copy['taskText'] = '';
      return (state: copy, needsPassphrase: true);
    }
    copy['taskText'] = guarded.text!;
    return (state: copy, needsPassphrase: false);
  }
}

/// Stable per-install device identifier (`d_<epochMs>_<5hex>`).
abstract class DeviceIdentityStore {
  Future<String> getOrCreateDeviceId();
}

class SharedPreferencesDeviceIdentityStore implements DeviceIdentityStore {
  const SharedPreferencesDeviceIdentityStore();

  static const String prefsKey = 'saaty_device_id_v1';
  static final Random _rng = Random.secure();

  static String mintDeviceId({int? nowMs}) {
    final ms = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final suffix = List.generate(
      5,
      (_) => _rng.nextInt(16).toRadixString(16),
    ).join();
    return 'd_${ms}_$suffix';
  }

  @override
  Future<String> getOrCreateDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(prefsKey);
    if (existing != null && existing.trim().isNotEmpty) return existing;
    final created = mintDeviceId();
    await prefs.setString(prefsKey, created);
    return created;
  }
}

class InMemoryDeviceIdentityStore implements DeviceIdentityStore {
  InMemoryDeviceIdentityStore([this._deviceId]);

  String? _deviceId;

  @override
  Future<String> getOrCreateDeviceId() async =>
      _deviceId ??= SharedPreferencesDeviceIdentityStore.mintDeviceId();
}

/// Storage & CAS seam for `public.saaty_active_pomodoro`.
abstract class ActiveSessionStore {
  Future<ActivePomodoroRecord?> fetchActive({required AppSettings settings});

  /// Inserts a new active row or atomically replaces a tombstoned row.
  /// Returns `null` if another non-deleted session already exists or CAS loses.
  Future<ActivePomodoroRecord?> startOrReplaceActive({
    required AppSettings settings,
    required String sessionId,
    required String ownerDevice,
    required String ownerPlatform,
    required Map<String, dynamic> state,
    required int nowMs,
  });

  /// Owner CAS write requiring `(user_id, rev, owner_device, deleted_at IS NULL)`.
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
  });

  /// Follower hand-off claim requiring `(rev, handoff_state='requested', deleted_at IS NULL)`.
  Future<ActivePomodoroRecord?> claimHandoff({
    required AppSettings settings,
    required int expectedRev,
    required String newOwnerDevice,
    required String newOwnerPlatform,
    required Map<String, dynamic> state,
    required int nowMs,
  });

  /// Stale-lease claim requiring `(rev, owner_heartbeat_at <= staleCutoffMs, deleted_at IS NULL)`.
  Future<ActivePomodoroRecord?> claimStaleLease({
    required AppSettings settings,
    required int expectedRev,
    required int staleCutoffMs,
    required String newOwnerDevice,
    required String newOwnerPlatform,
    required Map<String, dynamic> state,
    required int nowMs,
  });

  /// Confirmed takeover requiring `(rev, deleted_at IS NULL)`.
  Future<ActivePomodoroRecord?> forceTakeover({
    required AppSettings settings,
    required int expectedRev,
    required String newOwnerDevice,
    required String newOwnerPlatform,
    required Map<String, dynamic> state,
    required int nowMs,
  });

  /// Marks the active row tombstoned (`deleted_at = nowMs`) so Realtime streams
  /// the end-of-session event reliably under RLS.
  Future<ActivePomodoroRecord?> tombstoneActive({
    required AppSettings settings,
    required int expectedRev,
    required String ownerDevice,
    required int nowMs,
  });
}

/// Production PostgREST implementation of [ActiveSessionStore].
class SupabaseActiveSessionStore implements ActiveSessionStore {
  SupabaseActiveSessionStore({
    ClerkSessionGateway? clerk,
    http.Client? httpClient,
  })  : _clerk = clerk ?? const SystemClerkSessionGateway(),
        _http = httpClient;

  final ClerkSessionGateway _clerk;
  final http.Client? _http;
  http.Client? _ownedClient;

  http.Client get _client => _http ?? (_ownedClient ??= http.Client());

  /// Closes the internally allocated HTTP client, if any.
  void close() {
    _ownedClient?.close();
    _ownedClient = null;
  }

  String _baseUrl(AppSettings settings) =>
      settings.supabaseUrl.trim().replaceAll(RegExp(r'/$'), '');

  Future<Map<String, String>?> _headers(
    AppSettings settings, {
    String? prefer,
  }) async {
    final baseUrl = _baseUrl(settings);
    final anonKey = settings.supabaseAnonKey.trim();
    if (baseUrl.isEmpty || anonKey.isEmpty) return null;
    final token = await _clerk.sessionToken();
    if (_clerk.isConfigured && (token == null || token.trim().isEmpty)) {
      return null;
    }
    final headers = Map<String, String>.from(
      settings.supabaseHeaders(accessToken: token),
    );
    if (prefer != null) {
      headers['Prefer'] = prefer;
    } else {
      headers.remove('Prefer');
    }
    return headers;
  }

  Future<ActivePomodoroRecord?> _patchSingle({
    required AppSettings settings,
    required String query,
    required Map<String, dynamic> body,
  }) async {
    final headers = await _headers(settings, prefer: 'return=representation');
    if (headers == null) return null;
    final uid = Uri.encodeComponent(settings.syncUserId);
    final uri = Uri.parse(
      '${_baseUrl(settings)}/rest/v1/saaty_active_pomodoro?user_id=eq.$uid&$query',
    );
    final res = await _client
        .patch(uri, headers: headers, body: jsonEncode(body))
        .timeout(const Duration(seconds: 12));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      logError(
        'activeSessionPatch',
        'HTTP ${res.statusCode}: ${res.body}',
        StackTrace.current,
      );
      return null;
    }
    final decoded = jsonDecode(res.body);
    if (decoded is List && decoded.length == 1 && decoded.first is Map) {
      return ActivePomodoroRecord.fromRemote(
        Map<String, dynamic>.from(decoded.first as Map),
        settings,
      );
    }
    return null;
  }

  @override
  Future<ActivePomodoroRecord?> fetchActive({
    required AppSettings settings,
  }) async {
    final headers = await _headers(settings);
    if (headers == null) return null;
    final uid = Uri.encodeComponent(settings.syncUserId);
    final uri = Uri.parse(
      '${_baseUrl(settings)}/rest/v1/saaty_active_pomodoro'
      '?user_id=eq.$uid&select=*',
    );
    final res = await _client
        .get(uri, headers: headers)
        .timeout(const Duration(seconds: 12));
    if (res.statusCode != 200) {
      logError(
        'activeSessionFetch',
        'HTTP ${res.statusCode}: ${res.body}',
        StackTrace.current,
      );
      return null;
    }
    final decoded = jsonDecode(res.body);
    if (decoded is List && decoded.isNotEmpty && decoded.first is Map) {
      return ActivePomodoroRecord.fromRemote(
        Map<String, dynamic>.from(decoded.first as Map),
        settings,
      );
    }
    return null;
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
    final headers = await _headers(settings, prefer: 'return=representation');
    if (headers == null) return null;
    final encodedState = ActiveSessionCodec.encodeStateForWire(state, settings);
    final uri = Uri.parse('${_baseUrl(settings)}/rest/v1/saaty_active_pomodoro');
    final insertBody = <String, dynamic>{
      'user_id': settings.syncUserId,
      'session_id': sessionId,
      'owner_device': ownerDevice,
      'owner_platform': ownerPlatform,
      'state': encodedState,
      'rev': 0,
      'owner_heartbeat_at': nowMs,
      'handoff_state': 'none',
      'handoff_by_device': null,
      'handoff_at': null,
      'updated_at': nowMs,
      'deleted_at': null,
    };
    final res = await _client
        .post(uri, headers: headers, body: jsonEncode(insertBody))
        .timeout(const Duration(seconds: 12));
    if (res.statusCode >= 200 && res.statusCode < 300) {
      final decoded = jsonDecode(res.body);
      if (decoded is List && decoded.length == 1 && decoded.first is Map) {
        return ActivePomodoroRecord.fromRemote(
          Map<String, dynamic>.from(decoded.first as Map),
          settings,
        );
      }
      return null;
    }
    if (res.statusCode != 409) {
      logError(
        'activeSessionStart',
        'HTTP ${res.statusCode}: ${res.body}',
        StackTrace.current,
      );
      return null;
    }
    final existing = await fetchActive(settings: settings);
    if (existing == null || !existing.isDeleted) {
      return null;
    }
    return _patchSingle(
      settings: settings,
      query: 'rev=eq.${existing.rev}&deleted_at=not.is.null',
      body: <String, dynamic>{
        'session_id': sessionId,
        'owner_device': ownerDevice,
        'owner_platform': ownerPlatform,
        'state': encodedState,
        'rev': existing.rev + 1,
        'owner_heartbeat_at': nowMs,
        'handoff_state': 'none',
        'handoff_by_device': null,
        'handoff_at': null,
        'updated_at': nowMs,
        'deleted_at': null,
      },
    );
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
    final encodedState = ActiveSessionCodec.encodeStateForWire(state, settings);
    final body = <String, dynamic>{
      'state': encodedState,
      'rev': expectedRev + 1,
      'owner_heartbeat_at': nowMs,
      'updated_at': nowMs,
    };
    if (clearHandoff) {
      body['handoff_state'] = 'none';
      body['handoff_by_device'] = null;
      body['handoff_at'] = null;
    } else if (handoffState != null) {
      body['handoff_state'] = handoffState;
      body['handoff_by_device'] = handoffByDevice;
      body['handoff_at'] = handoffAt;
    }
    final device = Uri.encodeComponent(ownerDevice);
    return _patchSingle(
      settings: settings,
      query: 'rev=eq.$expectedRev&owner_device=eq.$device&deleted_at=is.null',
      body: body,
    );
  }

  @override
  Future<ActivePomodoroRecord?> claimHandoff({
    required AppSettings settings,
    required int expectedRev,
    required String newOwnerDevice,
    required String newOwnerPlatform,
    required Map<String, dynamic> state,
    required int nowMs,
  }) {
    final encodedState = ActiveSessionCodec.encodeStateForWire(state, settings);
    return _patchSingle(
      settings: settings,
      query:
          'rev=eq.$expectedRev&handoff_state=eq.requested&deleted_at=is.null',
      body: <String, dynamic>{
        'owner_device': newOwnerDevice,
        'owner_platform': newOwnerPlatform,
        'state': encodedState,
        'rev': expectedRev + 1,
        'owner_heartbeat_at': nowMs,
        'handoff_state': 'none',
        'handoff_by_device': null,
        'handoff_at': null,
        'updated_at': nowMs,
      },
    );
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
  }) {
    final encodedState = ActiveSessionCodec.encodeStateForWire(state, settings);
    return _patchSingle(
      settings: settings,
      query:
          'rev=eq.$expectedRev&owner_heartbeat_at=lte.$staleCutoffMs&deleted_at=is.null',
      body: <String, dynamic>{
        'owner_device': newOwnerDevice,
        'owner_platform': newOwnerPlatform,
        'state': encodedState,
        'rev': expectedRev + 1,
        'owner_heartbeat_at': nowMs,
        'handoff_state': 'none',
        'handoff_by_device': null,
        'handoff_at': null,
        'updated_at': nowMs,
      },
    );
  }

  @override
  Future<ActivePomodoroRecord?> forceTakeover({
    required AppSettings settings,
    required int expectedRev,
    required String newOwnerDevice,
    required String newOwnerPlatform,
    required Map<String, dynamic> state,
    required int nowMs,
  }) {
    final encodedState = ActiveSessionCodec.encodeStateForWire(state, settings);
    return _patchSingle(
      settings: settings,
      query: 'rev=eq.$expectedRev&deleted_at=is.null',
      body: <String, dynamic>{
        'owner_device': newOwnerDevice,
        'owner_platform': newOwnerPlatform,
        'state': encodedState,
        'rev': expectedRev + 1,
        'owner_heartbeat_at': nowMs,
        'handoff_state': 'none',
        'handoff_by_device': null,
        'handoff_at': null,
        'updated_at': nowMs,
      },
    );
  }

  @override
  Future<ActivePomodoroRecord?> tombstoneActive({
    required AppSettings settings,
    required int expectedRev,
    required String ownerDevice,
    required int nowMs,
  }) {
    final device = Uri.encodeComponent(ownerDevice);
    return _patchSingle(
      settings: settings,
      query: 'rev=eq.$expectedRev&owner_device=eq.$device&deleted_at=is.null',
      body: <String, dynamic>{
        'rev': expectedRev + 1,
        'handoff_state': 'none',
        'handoff_by_device': null,
        'handoff_at': null,
        'deleted_at': nowMs,
        'updated_at': nowMs,
      },
    );
  }
}

/// Realtime subscription seam for `saaty_active_pomodoro`.
abstract class ActiveSessionRealtimeClient {
  Stream<ActivePomodoroRecord> get updates;
  Stream<ActiveSessionConnectionState> get connectionStates;
  Stream<void> get reconnected;

  ActiveSessionConnectionState get connectionState;

  Future<void> connect(AppSettings settings);
  Future<void> disconnect();

  /// Tears down the socket and closes all broadcast streams.
  Future<void> dispose() => disconnect();
}

/// Production adapter around `realtime_client` (no `supabase_flutter`).
///
/// Key invariants verified against the live Supabase + Clerk project:
/// 1. `realtime_client` `sendHeartbeat()` passes the cached `accessToken`, NOT
///    `null`, so `customAccessToken` is not invoked on heartbeat. We listen to
///    [ClerkSessionGateway.sessionTokenStream] (which emits ~10s before Clerk's
///    60s expiry) AND keep a 20s backup check calling `setAuth(jwt)` when the
///    JWT rotates.
/// 2. We mark the channel [ActiveSessionConnectionState.live] only after the
///    server emits `{extension: 'postgres_changes', status: 'ok'}`.
/// 3. On `channelError`, `timedOut`, or unexpected `closed`, we tear down and
///    reconnect with exponential backoff, emitting on [reconnected] so callers
///    run a single catch-up `fetchActive()` read.
class SupabaseActiveSessionRealtime implements ActiveSessionRealtimeClient {
  SupabaseActiveSessionRealtime({
    ClerkSessionGateway? clerk,
    List<Duration> backoffDelays = defaultBackoffDelays,
    Duration backupTokenPollInterval = const Duration(seconds: 20),
    RealtimeClient Function(
      String wsUrl,
      Map<String, dynamic> params,
      Future<String?> Function() customAccessToken,
    )? clientFactory,
  })  : _clerk = clerk ?? const SystemClerkSessionGateway(),
        _backoffDelays = backoffDelays.isEmpty
            ? defaultBackoffDelays
            : List<Duration>.unmodifiable(backoffDelays),
        _backupTokenPollInterval = backupTokenPollInterval,
        _clientFactory = clientFactory;

  static const List<Duration> defaultBackoffDelays = [
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
    Duration(seconds: 15),
    Duration(seconds: 30),
  ];

  final ClerkSessionGateway _clerk;
  final List<Duration> _backoffDelays;
  final Duration _backupTokenPollInterval;
  final RealtimeClient Function(
    String wsUrl,
    Map<String, dynamic> params,
    Future<String?> Function() customAccessToken,
  )? _clientFactory;

  final _updates = StreamController<ActivePomodoroRecord>.broadcast();
  final _states = StreamController<ActiveSessionConnectionState>.broadcast();
  final _reconnected = StreamController<void>.broadcast();

  ActiveSessionConnectionState _state = ActiveSessionConnectionState.disconnected;
  AppSettings? _settings;
  RealtimeClient? _client;
  RealtimeChannel? _channel;
  StreamSubscription<String>? _tokenSub;
  Timer? _backupTokenTimer;
  Timer? _reconnectTimer;
  String? _lastSentJwt;
  int _backoffIndex = 0;
  bool _wanted = false;
  bool _hasEverBeenLive = false;
  bool _needsReconnectSync = false;
  int _generation = 0;

  @override
  Stream<ActivePomodoroRecord> get updates => _updates.stream;

  @override
  Stream<ActiveSessionConnectionState> get connectionStates => _states.stream;

  @override
  Stream<void> get reconnected => _reconnected.stream;

  @override
  ActiveSessionConnectionState get connectionState => _state;

  void _setState(ActiveSessionConnectionState next) {
    if (_state == next) return;
    _state = next;
    if (!_states.isClosed) _states.add(next);
  }

  static String? toRealtimeWsUrl(String supabaseUrl) {
    final trimmed = supabaseUrl.trim().replaceAll(RegExp(r'/$'), '');
    if (trimmed.isEmpty) return null;
    final parsed = Uri.tryParse(trimmed);
    if (parsed == null || parsed.host.isEmpty) return null;
    final scheme = parsed.scheme == 'http' ? 'ws' : 'wss';
    return parsed
        .replace(scheme: scheme, path: '/realtime/v1')
        .toString();
  }

  @override
  Future<void> connect(AppSettings settings) async {
    _settings = settings;
    _wanted = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    await _teardownSocketOnly();

    final wsUrl = toRealtimeWsUrl(settings.supabaseUrl);
    final anonKey = settings.supabaseAnonKey.trim();
    if (wsUrl == null || anonKey.isEmpty) {
      _setState(ActiveSessionConnectionState.disconnected);
      return;
    }

    final gen = ++_generation;
    _setState(
      _hasEverBeenLive
          ? ActiveSessionConnectionState.reconnecting
          : ActiveSessionConnectionState.connecting,
    );

    final initialJwt = await _clerk.sessionToken();
    if (!_wanted || gen != _generation) return;
    _lastSentJwt = initialJwt?.trim();

    Future<String?> fetchToken() async {
      final token = (await _clerk.sessionToken())?.trim();
      return (token == null || token.isEmpty) ? null : token;
    }

    final params = <String, dynamic>{
      'apikey': anonKey,
      'eventsPerSecond': '10',
    };
    final client = _clientFactory != null
        ? _clientFactory(wsUrl, params, fetchToken)
        : RealtimeClient(
            wsUrl,
            params: params,
            customAccessToken: fetchToken,
          );
    _client = client;

    if (_tokenSub == null) {
      _tokenSub = _clerk.sessionTokenStream.listen(
        (jwt) => unawaited(_pushRotatedJwt(jwt)),
      );
    }
    _backupTokenTimer ??= Timer.periodic(
      _backupTokenPollInterval,
      (_) => unawaited(_checkBackupToken()),
    );

    final channel = client.channel(
      'active_pomodoro_${settings.syncUserId}',
      const RealtimeChannelConfig(replicationReady: true),
    );
    _channel = channel;

    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'saaty_active_pomodoro',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: settings.syncUserId,
          ),
          callback: (payload) {
            if (gen != _generation || !_wanted) return;
            final currentSettings = _settings;
            if (currentSettings == null) return;
            final raw = payload.newRecord;
            if (raw.isEmpty) return;
            final record = ActivePomodoroRecord.fromRemote(raw, currentSettings);
            if (!_updates.isClosed) _updates.add(record);
          },
        )
        .onSystemEvents((payload) {
          if (gen != _generation || !_wanted) return;
          if (payload is Map &&
              payload['extension'] == 'postgres_changes' &&
              payload['status'] == 'ok') {
            final shouldEmitReconnect = _needsReconnectSync;
            _hasEverBeenLive = true;
            _needsReconnectSync = false;
            _backoffIndex = 0;
            _setState(ActiveSessionConnectionState.live);
            if (shouldEmitReconnect && !_reconnected.isClosed) {
              _reconnected.add(null);
            }
          } else if (payload is Map && payload['status'] == 'error') {
            _scheduleReconnect(gen);
          }
        })
        .subscribe((status, error) {
          if (gen != _generation || !_wanted) return;
          if (status == RealtimeSubscribeStatus.channelError ||
              status == RealtimeSubscribeStatus.timedOut ||
              status == RealtimeSubscribeStatus.closed) {
            _scheduleReconnect(gen);
          }
        });
  }

  Future<void> _pushRotatedJwt(String jwt) async {
    final trimmed = jwt.trim();
    if (trimmed.isEmpty || trimmed == _lastSentJwt) return;
    _lastSentJwt = trimmed;
    await _client?.setAuth(trimmed);
  }

  Future<void> _checkBackupToken() async {
    if (!_wanted || _client == null) return;
    try {
      final token = await _clerk.sessionToken();
      if (token != null) await _pushRotatedJwt(token);
    } catch (_) {}
  }

  void _scheduleReconnect(int gen) {
    if (!_wanted || gen != _generation || _reconnectTimer != null) return;
    _needsReconnectSync = true;
    _setState(ActiveSessionConnectionState.reconnecting);
    final delay = _backoffDelays[
        _backoffIndex.clamp(0, _backoffDelays.length - 1)];
    if (_backoffIndex < _backoffDelays.length - 1) _backoffIndex += 1;
    _reconnectTimer = Timer(delay, () {
      _reconnectTimer = null;
      final current = _settings;
      if (!_wanted || current == null) return;
      unawaited(connect(current));
    });
  }

  Future<void> _teardownSocketOnly() async {
    final channel = _channel;
    final client = _client;
    _channel = null;
    _client = null;
    try {
      if (channel != null) {
        await client?.removeChannel(channel);
      }
    } catch (_) {}
    try {
      await client?.disconnect();
    } catch (_) {}
  }

  @override
  Future<void> disconnect() async {
    _wanted = false;
    _generation += 1;
    _hasEverBeenLive = false;
    _needsReconnectSync = false;
    _backoffIndex = 0;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _backupTokenTimer?.cancel();
    _backupTokenTimer = null;
    await _tokenSub?.cancel();
    _tokenSub = null;
    _lastSentJwt = null;
    await _teardownSocketOnly();
    _setState(ActiveSessionConnectionState.disconnected);
  }

  @override
  Future<void> dispose() async {
    await disconnect();
    if (!_updates.isClosed) await _updates.close();
    if (!_states.isClosed) await _states.close();
    if (!_reconnected.isClosed) await _reconnected.close();
  }
}

/// Facade bundling the active-session CAS store, Realtime stream, and device
/// identity so [TimerSessionController] talks to one cohesive service.
class ActiveSessionService {
  ActiveSessionService({
    required this.store,
    required this.realtime,
    required this.identity,
  });

  factory ActiveSessionService.supabase({
    ClerkSessionGateway? clerk,
    DeviceIdentityStore? identity,
  }) {
    final gateway = clerk ?? const SystemClerkSessionGateway();
    return ActiveSessionService(
      store: SupabaseActiveSessionStore(clerk: gateway),
      realtime: SupabaseActiveSessionRealtime(clerk: gateway),
      identity: identity ?? const SharedPreferencesDeviceIdentityStore(),
    );
  }

  final ActiveSessionStore store;
  final ActiveSessionRealtimeClient realtime;
  final DeviceIdentityStore identity;

  /// Disposes the realtime channel and closes any owned HTTP client.
  Future<void> dispose() async {
    await realtime.dispose();
    final s = store;
    if (s is SupabaseActiveSessionStore) {
      s.close();
    }
  }
}
