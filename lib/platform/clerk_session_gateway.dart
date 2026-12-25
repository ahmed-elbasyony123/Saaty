import '../services/clerk_auth_service.dart';

/// Seam: the Clerk session state that gates cloud sync.
///
/// `ClerkAuthService` is a singleton driven by the Clerk widget tree; this
/// gateway keeps that static out of [SyncCoordinator] so its gate can be
/// tested.
abstract class ClerkSessionGateway {
  bool get isConfigured;
  bool get isSignedIn;
  String? get userId;
}

/// Production gateway backed by [ClerkAuthService].
class SystemClerkSessionGateway implements ClerkSessionGateway {
  const SystemClerkSessionGateway();

  @override
  bool get isConfigured => ClerkAuthService.isConfigured;

  @override
  bool get isSignedIn => ClerkAuthService.instance.isSignedIn;

  @override
  String? get userId => ClerkAuthService.instance.userId;
}

/// Pure-Dart fake for tests.
class FakeClerkSessionGateway implements ClerkSessionGateway {
  const FakeClerkSessionGateway({
    this.isConfigured = false,
    this.isSignedIn = false,
    this.userId,
  });

  @override
  final bool isConfigured;

  @override
  final bool isSignedIn;

  @override
  final String? userId;
}
