import 'dart:typed_data';
import '../models/verification.dart';
import '../services/public_api_client.dart';
import '../services/signed_upload.dart';

/// ID verification — mobile API v4.4 (`/verification`).
class VerificationRepository {
  VerificationRepository({PublicApiClient? apiClient}) : _api = apiClient ?? PublicApiClient();

  final PublicApiClient _api;
  static const _path = '/api/public/mobile/verification';

  /// §2 — on open, pull-to-refresh and return from a notice.
  Future<VerificationScreenData> load() async {
    try {
      return VerificationScreenData.fromMap(await _api.get(_path));
    } catch (e) {
      throw VerificationException.from(e);
    }
  }

  /// §5 — only the fields that changed (`null` or "" clears one). Returns
  /// the whole screen again.
  Future<Map<String, dynamic>> save(Map<String, dynamic> fields) => _post({'action': 'save', ...fields});

  /// §6 — needs `consent: true`; unsaved fields may ride along.
  Future<Map<String, dynamic>> submit({Map<String, dynamic> fields = const {}}) =>
      _post({'action': 'submit', ...fields, 'consent': true});

  /// §4 — the three calls: link, PUT, save under `save_as`.
  Future<Map<String, dynamic>> uploadAndAttach({
    required String kind,
    required String ext,
    required String contentType,
    required Uint8List bytes,
    void Function(double progress)? onProgress,
  }) async {
    final ticket = await _post({'action': 'upload', 'kind': kind, 'ext': ext});
    final url = (ticket['upload_url'] ?? '').toString();
    final path = (ticket['path'] ?? '').toString();
    final saveAs = (ticket['save_as'] ?? (kind == 'selfie' ? 'selfie_path' : 'document_path')).toString();
    if (url.isEmpty || path.isEmpty) {
      throw VerificationException('failed', "Couldn't get an upload link. Please try again.");
    }
    try {
      await putToSignedUrl(url, bytes, contentType, onProgress: onProgress);
    } catch (_) {
      throw VerificationException('failed', "That file couldn't be uploaded. Please try again.");
    }
    return save({saveAs: path});
  }

  Future<Map<String, dynamic>> _post(Map<String, dynamic> body) async {
    try {
      return await _api.post(_path, body);
    } catch (e) {
      throw VerificationException.from(e);
    }
  }
}

/// §7 refusals. [field] names the field for `invalid`; [missing] lists
/// what's still needed for `incomplete`.
class VerificationException implements Exception {
  VerificationException(this.code, this.message, {this.field, this.missing = const []});

  final String code;
  final String message;
  final String? field;
  final List<MissingField> missing;

  factory VerificationException.from(Object e) {
    if (e is VerificationException) return e;
    if (e is PublicEndpointNotExposedException) {
      // A JSON 404 is profile_missing; a bare 404 means the website hasn't
      // been published with v4.4 yet.
      return e.serverError != null
          ? VerificationException('profile_missing', 'Finish setting up your profile first.')
          : VerificationException('not_available', 'ID verification is not available yet. Please try again later.');
    }
    if (e is PublicApiException) {
      final code = e.code ?? (e.statusCode == 401 ? 'unauthorized' : (e.errorCode ?? 'failed'));
      final field = e.data?['field']?.toString();
      return VerificationException(
        code,
        switch (code) {
          'unauthorized' => 'Please sign in again.',
          'file_missing' => "We couldn't find that upload. Please upload the file again.",
          'consent_required' => 'Please tick the box to confirm your details.',
          _ => e.message ?? 'Something went wrong. Please try again.',
        },
        field: field,
        missing: MissingField.listFrom(e.data?['missing']),
      );
    }
    return VerificationException('failed', e.toString());
  }

  @override
  String toString() => message;
}
