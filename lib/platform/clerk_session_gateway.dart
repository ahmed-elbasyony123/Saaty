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
  Future<String?> sessionToken();
  Stream<String> get sessionTokenStream;
  Future<void> signOutAndClearSession();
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

  @override
  Future<String?> sessionToken() => ClerkAuthService.instance.sessionToken();

  @override
  Stream<String> get sessionTokenStream =>
      ClerkAuthService.instance.sessionTokenStream;

  @override
  Future<void> signOutAndClearSession() =>
      ClerkAuthService.instance.signOutAndClearSession();
}

/// Pure-Dart fake for tests.
class FakeClerkSessionGateway implements ClerkSessionGateway {
  const FakeClerkSessionGateway({
    this.isConfigured = false,
    this.isSignedIn = false,
    this.userId,
    this.token,
    Stream<String>? tokenStream,
    this.onClearSession,
  }) : _tokenStream = tokenStream;

  @override
  final bool isConfigured;

  @override
  final bool isSignedIn;

  @override
  final String? userId;

  final String? token;
  final Stream<String>? _tokenStream;
  final Future<void> Function()? onClearSession;

  @override
  Future<String?> sessionToken() async => token;

  @override
  Stream<String> get sessionTokenStream => _tokenStream ?? const Stream.empty();

  @override
  Future<void> signOutAndClearSession() async => onClearSession?.call();
}
