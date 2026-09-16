import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/app_config.dart';

/// The web server functions in `src/lib/*.functions.ts` (checkout,
/// billing, invoices, public content) are **not** directly reachable from
/// the mobile app per §4b — each one has to be exposed under
/// `/api/public/...` by the Covenant Connect team first. This client
/// exists so every one of those calls goes through one place, and fails
/// the same recognizable way until that endpoint actually exists.
///
/// Before payment work starts, confirm [AppConfig.publicApiBaseUrl] and
/// the exact route names with the team — the paths below
/// (`/api/public/start-checkout` etc.) are this app's guess at the
/// naming, not a contract.
class PublicApiClient {
  Future<Map<String, dynamic>> post(String path, Map<String, dynamic> body) async {
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) throw StateError('No signed-in user.');

    final uri = Uri.parse('${AppConfig.publicApiBaseUrl}$path');
    final response = await http.post(
      uri,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${session.accessToken}',
      },
      body: jsonEncode(body),
    );

    if (response.statusCode == 404) {
      throw PublicEndpointNotExposedException(path);
    }
    if (response.statusCode >= 400) {
      throw PublicApiException(response.statusCode, response.body);
    }
    if (response.body.isEmpty) return {};
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> get(String path) async {
    final session = Supabase.instance.client.auth.currentSession;
    final uri = Uri.parse('${AppConfig.publicApiBaseUrl}$path');
    final response = await http.get(
      uri,
      headers: {
        if (session != null) 'Authorization': 'Bearer ${session.accessToken}',
      },
    );
    if (response.statusCode == 404) {
      throw PublicEndpointNotExposedException(path);
    }
    if (response.statusCode >= 400) {
      throw PublicApiException(response.statusCode, response.body);
    }
    if (response.body.isEmpty) return {};
    return jsonDecode(response.body) as Map<String, dynamic>;
  }
}

/// Thrown when a `/api/public/...` route hasn't been built yet. Catch
/// this specifically in the UI to show "ask the backend team to expose
/// this" rather than a generic network-error message.
class PublicEndpointNotExposedException implements Exception {
  PublicEndpointNotExposedException(this.path);
  final String path;

  @override
  String toString() =>
      "The backend team hasn't exposed $path yet — raise it as a ticket per the integration guide (§4b) before shipping this flow.";
}

class PublicApiException implements Exception {
  PublicApiException(this.statusCode, this.body);
  final int statusCode;
  final String body;

  @override
  String toString() => 'Request failed ($statusCode): $body';
}
