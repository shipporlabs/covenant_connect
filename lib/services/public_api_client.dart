import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/app_config.dart';

/// The web server functions in `src/lib/*.functions.ts` (matches, the
/// member list, checkout, billing, invoices) aren't directly reachable
/// through the Supabase client — they run with extra server-side rules
/// (tier limits, blocks, hidden/staff profiles, Paystack) and have to be
/// called over HTTP instead. **Base URL, auth header shape, and the
/// error/401 handling below are all confirmed** by the v3 mobile API
/// guide ("Mobile API v3 (Matches, Members, Checkout)") — this client
/// used to carry a much more hedged doc comment before that guide
/// existed; the only genuinely unconfirmed endpoints left are ones the
/// guide doesn't cover (e.g. `cancel-auto-renew`), and those still throw
/// [PublicEndpointNotExposedException] on a 404 so the UI can tell "not
/// built yet" apart from a real error.
///
/// Every request needs `Authorization: Bearer <session.access_token>`. A
/// missing/expired token comes back as `401 {"error":"Unauthorized"}` —
/// confirmed troubleshooting advice is "refresh the session and retry",
/// which this client now does automatically, once, before giving up.
class PublicApiClient {
  Future<Map<String, dynamic>> post(String path, Map<String, dynamic> body) async {
    return _sendWithRefresh((session) => http.post(
          Uri.parse('${AppConfig.publicApiBaseUrl}$path'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ${session?.accessToken}',
          },
          body: jsonEncode(body),
        ));
  }

  /// [query] is URL-encoded and appended to [path] — used for the
  /// member-list endpoint's many filter params (`page`, `search`,
  /// `gender`, `age_min`, ...).
  Future<Map<String, dynamic>> get(String path, {Map<String, String>? query}) async {
    var uri = Uri.parse('${AppConfig.publicApiBaseUrl}$path');
    if (query != null && query.isNotEmpty) {
      uri = uri.replace(queryParameters: {...uri.queryParameters, ...query});
    }
    return _sendWithRefresh((session) => http.get(
          uri,
          headers: {
            if (session != null) 'Authorization': 'Bearer ${session.accessToken}',
          },
        ));
  }

  /// Sends [request] with the current session, and — only on a `401`,
  /// only once — refreshes the session and retries with the new token,
  /// per the guide's own troubleshooting note. A signed-out caller (no
  /// session at all) still goes through for the rare public GET; most
  /// calls require a session and will 401 immediately if there isn't one.
  Future<Map<String, dynamic>> _sendWithRefresh(Future<http.Response> Function(Session? session) request) async {
    final auth = Supabase.instance.client.auth;
    var session = auth.currentSession;
    var response = await request(session);

    if (response.statusCode == 401 && session != null) {
      try {
        final refreshed = await auth.refreshSession();
        session = refreshed.session;
      } catch (_) {
        // Refresh itself failed (e.g. refresh token also expired) — fall
        // through and surface the original 401 rather than a confusing
        // second error.
      }
      if (session != null) {
        response = await request(session);
      }
    }

    return _parse(response);
  }

  Map<String, dynamic> _parse(http.Response response) {
    if (response.statusCode == 404) {
      // Some routes answer 404 on purpose (e.g. `{"error":"no_profile"}`
      // when the member has no profile row yet), so keep the server's
      // error code instead of always assuming the route is missing.
      String? serverError;
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map && decoded['error'] is String) serverError = decoded['error'] as String;
      } catch (_) {}
      throw PublicEndpointNotExposedException(response.request?.url.path ?? '', serverError: serverError);
    }
    if (response.statusCode == 401) {
      throw PublicApiException(401, 'Unauthorized', message: 'Your session has expired — please sign in again.');
    }
    if (response.statusCode >= 400) {
      // Confirmed shape: `{"error":"message to show the member"}`.
      String? message;
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map && decoded['error'] is String) message = decoded['error'] as String;
      } catch (_) {
        // Body wasn't JSON (or wasn't the expected shape) — fall back to
        // the raw body in PublicApiException.toString().
      }
      throw PublicApiException(response.statusCode, response.body, message: message);
    }
    if (response.body.isEmpty) return {};
    final decoded = jsonDecode(response.body);
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    if (decoded is List) {
      final first = decoded.isNotEmpty ? decoded.first : null;
      return first is Map ? Map<String, dynamic>.from(first) : <String, dynamic>{};
    }
    return <String, dynamic>{};
  }
}

/// Thrown when a `/api/public/...` route hasn't been built yet. Catch
/// this specifically in the UI to show "ask the backend team to expose
/// this" rather than a generic network-error message.
class PublicEndpointNotExposedException implements Exception {
  PublicEndpointNotExposedException(this.path, {this.serverError});
  final String path;

  /// The `error` string from a JSON 404 body, when there was one.
  final String? serverError;

  /// The signed-in account has no profile row yet (404 `no_profile`).
  bool get isNoProfile {
    final e = (serverError ?? '').toLowerCase();
    return e.contains('no_profile') || e.contains('no profile') || e.contains('profile not found');
  }

  @override
  String toString() {
    if (isNoProfile) return "Your profile isn't set up yet. Finish the Spotlight questions to get started.";
    if ((serverError ?? '').isNotEmpty) return serverError!;
    return "The backend team hasn't exposed $path yet — raise it as a ticket before shipping this flow.";
  }
}

/// [message] is the server's own `error` string when the response body
/// matched the confirmed `{"error":"..."}` shape (e.g. "You have already
/// used your 7-day Gold pass.") — show that to the member directly
/// rather than [toString], which is the fallback for anything else.
class PublicApiException implements Exception {
  PublicApiException(this.statusCode, this.body, {this.message});
  final int statusCode;
  final String body;
  final String? message;

  @override
  String toString() => message ?? 'Request failed ($statusCode): $body';
}