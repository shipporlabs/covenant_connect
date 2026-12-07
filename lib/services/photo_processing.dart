import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// The crop chosen on the Adjust photo screen, as fractions (0–1) of the
/// oriented image's width and height.
class NormalizedCrop {
  const NormalizedCrop({required this.left, required this.top, required this.width, required this.height});
  final double left;
  final double top;
  final double width;
  final double height;

  static const full = NormalizedCrop(left: 0, top: 0, width: 1, height: 1);
}

class ProcessedPhoto {
  const ProcessedPhoto(this.bytes);
  final Uint8List bytes;
  double get megabytes => bytes.length / (1024 * 1024);
}

class PhotoFormatException implements Exception {
  @override
  String toString() => "This photo couldn't be read. Try a JPG or PNG.";
}

/// Crops, downsizes and re-encodes a photo as JPEG off the UI thread
/// ("Compressed to 1.8 MB before upload", screen 74). Quality steps down
/// until the result fits [maxBytes] (5 MB per the screen-72 limit).
Future<ProcessedPhoto> cropAndCompress(
  Uint8List source,
  NormalizedCrop crop, {
  int maxSide = 2048,
  int maxBytes = 5 * 1024 * 1024,
}) async {
  final out = await compute(_process, _Job(source, crop, maxSide, maxBytes));
  if (out == null) throw PhotoFormatException();
  return ProcessedPhoto(out);
}

class _Job {
  const _Job(this.bytes, this.crop, this.maxSide, this.maxBytes);
  final Uint8List bytes;
  final NormalizedCrop crop;
  final int maxSide;
  final int maxBytes;
}

Uint8List? _process(_Job job) {
  final decoded = img.decodeImage(job.bytes);
  if (decoded == null) return null;
  var image = img.bakeOrientation(decoded);

  final x = (job.crop.left * image.width).round().clamp(0, image.width - 1).toInt();
  final y = (job.crop.top * image.height).round().clamp(0, image.height - 1).toInt();
  final w = (job.crop.width * image.width).round().clamp(1, image.width - x).toInt();
  final h = (job.crop.height * image.height).round().clamp(1, image.height - y).toInt();
  image = img.copyCrop(image, x: x, y: y, width: w, height: h);

  final longest = image.width > image.height ? image.width : image.height;
  if (longest > job.maxSide) {
    image = image.width >= image.height
        ? img.copyResize(image, width: job.maxSide, interpolation: img.Interpolation.average)
        : img.copyResize(image, height: job.maxSide, interpolation: img.Interpolation.average);
  }

  Uint8List encoded = img.encodeJpg(image, quality: 85);
  for (final q in [75, 65, 55]) {
    if (encoded.length <= job.maxBytes) break;
    encoded = img.encodeJpg(image, quality: q);
  }
  return encoded;
}
