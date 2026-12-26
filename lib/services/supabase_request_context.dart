import '../models/app_models.dart';
import 'clerk_auth_service.dart';

/// Resolved Supabase endpoint + auth headers for a cloud request.
///
/// Centralises URL trimming, empty-config checks, and Clerk JWT retrieval so
/// every cloud service applies the exact same rules.
class SupabaseRequestContext {
  const SupabaseRequestContext({
    required this.baseUrl,
    required this.anonKey,
    required this.accessToken,
    required this.headers,
  });

  final String baseUrl;
  final String anonKey;
  final String? accessToken;
  final Map<String, String> headers;

  /// Resolves credentials for [settings]. Returns `null` when Supabase is not
  /// configured or when Clerk is configured but no session token is available.
  static Future<SupabaseRequestContext?> resolve(
    AppSettings settings, {
    String? prefer,
  }) async {
    final baseUrl = settings.supabaseBaseUrl;
    final anonKey = settings.supabaseAnonKey.trim();
    if (baseUrl.isEmpty || anonKey.isEmpty) return null;
    final token = await ClerkAuthService.instance.sessionToken();
    if (ClerkAuthService.isConfigured && token == null) return null;
    return SupabaseRequestContext(
      baseUrl: baseUrl,
      anonKey: anonKey,
      accessToken: token,
      headers: settings.supabaseHeaders(accessToken: token, prefer: prefer),
    );
  }
}
