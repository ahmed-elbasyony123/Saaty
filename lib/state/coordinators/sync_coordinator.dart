import 'dart:async';

import '../../platform/platform.dart';
import '../../services/app_log.dart';
import '../../services/clerk_auth_service.dart';
import '../../services/settings_service.dart';
import '../app_session_state.dart';
import '../session_hooks.dart';

/// Owns cloud sync: the debounced background sync, the manual sync button,
/// account deletion and the Clerk sign-in/out bridge.
///
/// Everything it touches arrives through [AppDependencies] or the shared
/// [AppSessionState]; it holds no global singletons of its own.
class SyncCoordinator {
  SyncCoordinator({
    required this.dependencies,
    required this.state,
    required this.hooks,
  });

  final AppDependencies dependencies;
  final AppSessionState state;
  final SessionHooks hooks;

  Timer? _debounce;
  bool _syncing = false;
  bool _syncAgain = false;
  bool _clerkWasSignedIn = false;
  bool _disposed = false;

  void dispose() {
    _disposed = true;
    _debounce?.cancel();
  }

  bool get canAutoSync {
    if (ClerkAuthService.isConfigured) {
      return ClerkAuthService.instance.isSignedIn;
    }
    return true;
  }

  /// Schedules a silent cloud sync after 2 seconds.
  void scheduleAutoCloudSync() {
    if (_disposed || !canAutoSync) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), () {
      runAutoCloudSync();
    });
  }

  /// Runs one silent sync, coalescing overlapping requests into a re-run.
  Future<void> runAutoCloudSync() async {
    if (_disposed || !canAutoSync) return;
    if (_syncing) {
      _syncAgain = true;
      return;
    }
    _syncing = true;
    try {
      final res = await dependencies.cloudSync.sync(state.settings);
      if (res.ok && !_disposed) {
        state.entries = await dependencies.data.getAllEntries();
        state.goals = await dependencies.data.getAllGoals();
        state.healthLogs = await dependencies.data.getAllHealthLogs();
        state.settings = state.settings.copyWith(
          lastCloudSyncAt: DateTime.now().millisecondsSinceEpoch,
        );
        await dependencies.settings.saveSettings(state.settings);
        hooks.onChanged();
      }
    } catch (e, st) {
      logError('autoCloudSync', e, st);
    } finally {
      _syncing = false;
      if (_syncAgain && !_disposed) {
        _syncAgain = false;
        unawaited(runAutoCloudSync());
      }
    }
  }

  Future<void> handleCloudSyncNow() async {
    final res = await dependencies.cloudSync.sync(state.settings);
    if (res.ok) {
      state.entries = await dependencies.data.getAllEntries();
      state.goals = await dependencies.data.getAllGoals();
      state.healthLogs = await dependencies.data.getAllHealthLogs();
      state.settings = state.settings.copyWith(
        lastCloudSyncAt: DateTime.now().millisecondsSinceEpoch,
      );
      await dependencies.settings.saveSettings(state.settings);
      hooks.onChanged();
    }
    hooks.showSnack(res.message);
  }

  /// Called when the Clerk signed-in user changes.
  /// Signed in: the Clerk user id becomes the cloud sync id, so RLS can match
  /// it to the token "sub" claim. Signed out: go back to a private local id.
  Future<void> handleClerkUserChanged(String? clerkUserId) async {
    final uid = clerkUserId?.trim() ?? '';
    if (uid.isNotEmpty) {
      _clerkWasSignedIn = true;
      if (state.settings.syncUserId != uid) {
        await hooks.updateSettings(state.settings.copyWith(syncUserId: uid));
      }
      // Signed in: pull the latest cloud data right away.
      await runAutoCloudSync();
      return;
    }
    _debounce?.cancel();
    // Only replace the id when a Clerk user was signed in before.
    if (_clerkWasSignedIn) {
      _clerkWasSignedIn = false;
      await hooks.updateSettings(
        state.settings.copyWith(syncUserId: SettingsService.newSyncId()),
      );
    }
  }
}
