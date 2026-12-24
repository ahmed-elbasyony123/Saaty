import '../models/app_models.dart';
import '../services/cloud_sync_service.dart';

/// Outcome of one cloud round-trip, decoupled from the transport type.
class CloudSyncOutcome {
  const CloudSyncOutcome({
    required this.ok,
    required this.message,
    this.settings,
    this.needsPassphrase = false,
  });

  final bool ok;
  final String message;

  /// Settings merged from the server, when the pull changed anything. The
  /// coordinator owns `AppSettings`, so the merge travels back through here.
  final AppSettings? settings;

  /// The server holds rows this device cannot open, so the encrypted tables
  /// were not uploaded (#35). The coordinator turns this into
  /// `SyncStatus.needsPassphrase` and the banner that asks for the passphrase.
  final bool needsPassphrase;
}

/// Network seam for cloud sync.
///
/// `CloudSyncService` talks to Supabase and Clerk; the gateway keeps that out
/// of the coordinators so they can be driven by a fake graph in tests.
abstract class CloudSyncGateway {
  Future<CloudSyncOutcome> sync(AppSettings settings);
  Future<CloudSyncOutcome> deleteAllForUser(AppSettings settings);
}

/// Production gateway backed by [CloudSyncService].
class SupabaseCloudSyncGateway implements CloudSyncGateway {
  const SupabaseCloudSyncGateway();

  @override
  Future<CloudSyncOutcome> sync(AppSettings settings) async {
    final res = await CloudSyncService.syncWithSupabase(settings);
    return CloudSyncOutcome(
      ok: res.ok,
      message: res.message,
      settings: res.settings,
      needsPassphrase: res.needsPassphrase,
    );
  }

  @override
  Future<CloudSyncOutcome> deleteAllForUser(AppSettings settings) async {
    final res = await CloudSyncService.deleteAllForUser(settings);
    return CloudSyncOutcome(ok: res.ok, message: res.message);
  }
}

/// Gateway for tests and platforms without cloud sync configured.
class NoopCloudSyncGateway implements CloudSyncGateway {
  const NoopCloudSyncGateway({this.ok = true, this.message = 'sync_ok'});

  final bool ok;
  final String message;

  @override
  Future<CloudSyncOutcome> sync(AppSettings settings) async =>
      CloudSyncOutcome(ok: ok, message: message);

  @override
  Future<CloudSyncOutcome> deleteAllForUser(AppSettings settings) async =>
      CloudSyncOutcome(ok: ok, message: message);
}
