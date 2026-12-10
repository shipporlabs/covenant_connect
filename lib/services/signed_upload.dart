import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'public_api_client.dart';

/// PUTs [bytes] to a signed storage upload link in 64 KB chunks so the
/// UI can show progress. Always sends the real content type.
Future<void> putToSignedUrl(
  String url,
  Uint8List bytes,
  String contentType, {
  void Function(double progress)? onProgress,
}) async {
  final request = http.StreamedRequest('PUT', Uri.parse(url))
    ..headers['Content-Type'] = contentType
    ..contentLength = bytes.length;
  final responseFuture = request.send();
  const chunk = 64 * 1024;
  for (var offset = 0; offset < bytes.length; offset += chunk) {
    final end = (offset + chunk < bytes.length) ? offset + chunk : bytes.length;
    request.sink.add(bytes.sublist(offset, end));
    onProgress?.call(end / bytes.length * 0.95);
    await Future<void>.delayed(Duration.zero);
  }
  await request.sink.close();
  final response = await responseFuture;
  final body = await response.stream.bytesToString();
  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw PublicApiException(response.statusCode, body,
        message: "That file couldn't be uploaded (${response.statusCode}). Please try again.");
  }
  onProgress?.call(1);
}

String contentTypeForExt(String ext) => switch (ext.toLowerCase()) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      'mp4' || 'm4v' => 'video/mp4',
      'mov' => 'video/quicktime',
      'webm' => 'video/webm',
      '3gp' => 'video/3gpp',
      _ => 'image/jpeg',
    };
