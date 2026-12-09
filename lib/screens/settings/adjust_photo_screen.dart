import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../repositories/my_media_repository.dart';
import '../../services/backend_error.dart';
import '../../services/photo_processing.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';

/// Screen 74 — "Adjust photo": drag to position and pinch to zoom inside
/// a 4:5 frame with a rule-of-thirds grid, then "Set as main photo" or
/// "Add to gallery" ("Use" in the top bar does whichever fits the slot
/// the member tapped). The crop is applied, the photo re-encoded as JPEG
/// ("Compressed to 1.8 MB before upload"), and uploaded with a live
/// percentage. On success it shows Photo uploaded (75), or just pops
/// with `true` when [showSuccess] is false (earlier photos in a
/// multi-select batch).
class AdjustPhotoScreen extends StatefulWidget {
  const AdjustPhotoScreen({
    super.key,
    required this.bytes,
    required this.fileName,
    required this.repository,
    this.defaultToMain = false,
    this.showSuccess = true,
  });

  final Uint8List bytes;
  final String fileName;
  final MyMediaRepository repository;
  final bool defaultToMain;
  final bool showSuccess;

  @override
  State<AdjustPhotoScreen> createState() => _AdjustPhotoScreenState();
}

class _AdjustPhotoScreenState extends State<AdjustPhotoScreen> {
  static const _aspect = 4 / 5;

  final _transform = TransformationController();
  Size? _imageSize;
  Size? _frameSize;
  Size? _childSize;
  bool _decodeFailed = false;

  bool _busy = false;
  double? _progress;
  double? _compressedMb;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  Future<void> _decode() async {
    try {
      final image = await decodeImageFromList(widget.bytes);
      if (mounted) setState(() => _imageSize = Size(image.width.toDouble(), image.height.toDouble()));
      image.dispose();
    } catch (_) {
      if (mounted) setState(() => _decodeFailed = true);
    }
  }

  /// Lays the image out at "cover" size for the frame and centres it.
  void _layout(Size frame) {
    final img = _imageSize;
    if (img == null || frame == _frameSize) return;
    final scale = (frame.width / img.width) > (frame.height / img.height) ? frame.width / img.width : frame.height / img.height;
    final child = Size(img.width * scale, img.height * scale);
    final first = _frameSize == null;
    _frameSize = frame;
    _childSize = child;
    final centred = Matrix4.identity()..translate((frame.width - child.width) / 2, (frame.height - child.height) / 2);
    if (first) {
      // The InteractiveViewer isn't built yet, so nothing listens to the
      // controller and it's safe to set during build.
      _transform.value = centred;
    } else {
      // A later size change (rotation) — the viewer is listening now, so
      // defer to avoid a setState during build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _transform.value = centred;
      });
    }
  }

  /// The visible part of the image as fractions of its width/height.
  NormalizedCrop _crop() {
    final frame = _frameSize;
    final child = _childSize;
    if (frame == null || child == null) return NormalizedCrop.full;
    final m = _transform.value;
    final s = m.getMaxScaleOnAxis();
    final tx = m.getTranslation().x;
    final ty = m.getTranslation().y;
    double clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);
    final left = clamp01((-tx / s) / child.width);
    final top = clamp01((-ty / s) / child.height);
    final width = clamp01((frame.width / s) / child.width);
    final height = clamp01((frame.height / s) / child.height);
    return NormalizedCrop(
      left: left,
      top: top,
      width: left + width > 1 ? 1 - left : width,
      height: top + height > 1 ? 1 - top : height,
    );
  }

  Future<void> _submit({required bool asMain}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _progress = 0;
    });
    try {
      final processed = await cropAndCompress(widget.bytes, _crop(), maxBytes: MyMediaRepository.maxPhotoBytes);
      if (!mounted) return;
      setState(() => _compressedMb = processed.megabytes);
      final base = widget.fileName.contains('.') ? widget.fileName.substring(0, widget.fileName.lastIndexOf('.')) : widget.fileName;
      await widget.repository.upload(
        bytes: processed.bytes,
        fileName: '$base.jpg',
        contentType: 'image/jpeg',
        setMain: asMain,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
      if (!mounted) return;
      if (widget.showSuccess) {
        Navigator.of(context).pushReplacement<bool, bool>(
          MaterialPageRoute(builder: (_) => PhotoUploadedScreen(bytes: processed.bytes, isMain: asMain)),
          result: true,
        );
      } else {
        Navigator.of(context).pop(true);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = null;
        });
        BackendError.showSnackBar(context, error);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              width: double.infinity,
              height: 52,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(
                    left: AppDimens.space1,
                    child: IconButton(
                      onPressed: _busy ? null : () => Navigator.of(context).pop(false),
                      icon: const Icon(Icons.chevron_left, color: AppColors.cream, size: 28),
                    ),
                  ),
                  Text('ADJUST PHOTO', style: AppTextStyles.heading().copyWith(letterSpacing: 0.4)),
                  Positioned(
                    right: AppDimens.space2,
                    child: TextButton(
                      onPressed: _busy || _imageSize == null ? null : () => _submit(asMain: widget.defaultToMain),
                      child: Text('Use', style: AppTextStyles.heading(color: AppColors.lime)),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space4, AppDimens.pageMargin, AppDimens.space4),
                children: [
                  _buildCropArea(),
                  const SizedBox(height: AppDimens.space4),
                  Center(child: Text('Drag to position · pinch to zoom', style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 12.5))),
                  if (_progress != null) ...[
                    const SizedBox(height: AppDimens.space6),
                    Text('UPLOADING', style: AppTextStyles.label(color: AppColors.muted)),
                    const SizedBox(height: AppDimens.space2),
                    Divider(color: AppColors.cardBorderDark, height: 1),
                    const SizedBox(height: AppDimens.space4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(widget.fileName, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTextStyles.body().copyWith(fontSize: 13.5)),
                        ),
                        Text('${(_progress! * 100).round()}%', style: AppTextStyles.bodyBold(color: AppColors.lime).copyWith(fontSize: 13.5)),
                      ],
                    ),
                    const SizedBox(height: AppDimens.space2),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: _compressedMb == null ? null : _progress,
                        minHeight: 5,
                        backgroundColor: AppColors.cardBorderDark,
                        valueColor: const AlwaysStoppedAnimation(AppColors.lime),
                      ),
                    ),
                    const SizedBox(height: AppDimens.space2),
                    Text(
                      _compressedMb == null
                          ? 'Compressing…'
                          : 'Compressed to ${_compressedMb!.toStringAsFixed(1)} MB before upload',
                      style: AppTextStyles.secondary(),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, 0, AppDimens.pageMargin, AppDimens.space4),
              child: Column(
                children: [
                  PrimaryButton(
                    label: 'Set as main photo',
                    onPressed: _busy || _imageSize == null ? null : () => _submit(asMain: true),
                  ),
                  const SizedBox(height: AppDimens.space3),
                  SecondaryButton(
                    label: 'Add to gallery',
                    onPressed: _busy || _imageSize == null ? null : () => _submit(asMain: false),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCropArea() {
    if (_decodeFailed) {
      return AspectRatio(
        aspectRatio: 0.75,
        child: Container(
          color: const Color(0xFF2E3318),
          alignment: Alignment.center,
          padding: const EdgeInsets.all(AppDimens.space4),
          child: Text("This photo couldn't be read. Try a JPG or PNG.", textAlign: TextAlign.center, style: AppTextStyles.body()),
        ),
      );
    }
    return AspectRatio(
      aspectRatio: 0.75,
      child: Container(
        color: const Color(0xFF2E3318),
        alignment: Alignment.center,
        child: LayoutBuilder(builder: (context, constraints) {
          // The 4:5 frame takes ~81% of the area's width, as in the design.
          var fw = constraints.maxWidth * 0.81;
          var fh = fw / _aspect;
          if (fh > constraints.maxHeight * 0.9) {
            fh = constraints.maxHeight * 0.9;
            fw = fh * _aspect;
          }
          final frame = Size(fw, fh);
          if (_imageSize == null) {
            return SizedBox(width: fw, height: fh, child: const Center(child: CircularProgressIndicator(color: AppColors.lime)));
          }
          _layout(frame);
          final child = _childSize!;
          return SizedBox(
            width: fw,
            height: fh,
            child: Stack(
              children: [
                Positioned.fill(
                  child: ClipRect(
                    child: InteractiveViewer(
                      transformationController: _transform,
                      constrained: false,
                      minScale: 1,
                      maxScale: 5,
                      boundaryMargin: EdgeInsets.zero,
                      panEnabled: !_busy,
                      scaleEnabled: !_busy,
                      child: SizedBox(
                        width: child.width,
                        height: child.height,
                        child: Image.memory(widget.bytes, fit: BoxFit.cover, gaplessPlayback: true),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      foregroundPainter: _GridPainter(),
                      child: DecoratedBox(
                        decoration: BoxDecoration(border: Border.all(color: Colors.white, width: 2)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}

/// Rule-of-thirds lines inside the crop frame.
class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withOpacity(0.45)
      ..strokeWidth = 1;
    for (var i = 1; i < 3; i++) {
      final x = size.width * i / 3;
      final y = size.height * i / 3;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_GridPainter oldDelegate) => false;
}

/// Screen 75 — "Photo uploaded". Main photos are reviewed (usually
/// within 24 hours) before other members see them.
class PhotoUploadedScreen extends StatelessWidget {
  const PhotoUploadedScreen({super.key, required this.bytes, required this.isMain});

  final Uint8List bytes;
  final bool isMain;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              width: double.infinity,
              height: 52,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(
                    left: AppDimens.space1,
                    child: IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.chevron_left, color: AppColors.cream, size: 28),
                    ),
                  ),
                  Text('PHOTOS', style: AppTextStyles.heading().copyWith(letterSpacing: 0.4)),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
                child: Column(
                  children: [
                    const SizedBox(height: AppDimens.space10),
                    Container(
                      width: 150,
                      height: 150,
                      decoration: const BoxDecoration(color: Color(0xFF262A12), shape: BoxShape.circle),
                      child: const Icon(Icons.check, color: AppColors.lime, size: 80),
                    ),
                    const SizedBox(height: AppDimens.space8),
                    Text(isMain ? 'Photo uploaded' : 'Added to gallery', style: AppTextStyles.displayLarge()),
                    const SizedBox(height: AppDimens.space4),
                    Text(
                      isMain
                          ? "Your new main photo is being reviewed. Members will see it once it's approved, usually within 24 hours."
                          : "Your photo was added. Members will see it once it's approved.",
                      textAlign: TextAlign.center,
                      style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 13, height: 1.7),
                    ),
                    const SizedBox(height: AppDimens.space8),
                    Container(
                      padding: const EdgeInsets.all(AppDimens.space3),
                      decoration: BoxDecoration(
                        color: AppColors.cardFillDark,
                        border: Border.all(color: AppColors.cardBorderDark),
                      ),
                      child: Row(
                        children: [
                          SizedBox(width: 48, height: 48, child: Image.memory(bytes, fit: BoxFit.cover)),
                          const SizedBox(width: AppDimens.space4),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(isMain ? 'Main photo' : 'Gallery photo', style: AppTextStyles.body().copyWith(fontSize: 14)),
                              const SizedBox(height: 2),
                              Text('Pending review', style: AppTextStyles.body(color: AppColors.lime).copyWith(fontSize: 12)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, 0, AppDimens.pageMargin, AppDimens.space4),
              child: Column(
                children: [
                  PrimaryButton(label: 'Back to photos', onPressed: () => Navigator.of(context).pop()),
                  const SizedBox(height: AppDimens.space3),
                  SecondaryButton(
                    label: 'Edit my profile',
                    onPressed: () {
                      final router = GoRouter.of(context);
                      Navigator.of(context).pop();
                      router.push('/profile/settings/edit');
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
