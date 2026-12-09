import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../config/app_config.dart';
import '../../repositories/my_media_repository.dart';
import '../../repositories/profile_repository.dart';
import '../../services/public_api_client.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/dashed_border.dart';
import '../../widgets/member_avatar.dart';
import 'adjust_photo_screen.dart';

/// Screen 72 "Your photos" — up to six photos in the design's grid (one
/// tall main slot, two beside it, three below), tips, and "Add photos".
/// Screen 73 is the "Add a photo" source sheet opened from any empty
/// slot or the button: take a photo, choose up to 4 from the library, or
/// record an intro video (up to 60 s, 50 MB).
///
/// Photos go through Adjust photo (74) and land on Photo uploaded (75).
/// Backed by `/settings/media` via [MyMediaRepository].
class PhotosScreen extends StatefulWidget {
  const PhotosScreen({super.key});

  @override
  State<PhotosScreen> createState() => _PhotosScreenState();
}

class _PhotosScreenState extends State<PhotosScreen> {
  final _repository = MyMediaRepository();
  final _picker = ImagePicker();

  MyMedia? _media;
  bool _loading = true;
  bool _failed = false;

  /// The signed-in account has no profile row on the server yet.
  bool _noProfile = false;
  double? _videoProgress;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _media == null;
      _failed = false;
    });
    try {
      final media = await _repository.fetch().timeout(const Duration(seconds: 20));
      if (mounted) setState(() => _media = media);
    } catch (error) {
      if (!mounted) return;
      final noProfile = error is NoProfileRowException ||
          (error is PublicEndpointNotExposedException && error.isNoProfile);
      if (noProfile) {
        setState(() => _noProfile = true);
      } else {
        if (_media == null) setState(() => _failed = true);
        BackendError.showSnackBar(context, error);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// The photo shown in slot [i] (0 = main), or null for an empty slot.
  _Slot? _slot(int i) {
    final media = _media;
    if (media == null) return null;
    final photos = media.photos;
    final hasMainItem = photos.isNotEmpty && photos.first.isMain;
    // Older accounts keep the main photo only on `profiles.photo_url`.
    if (!hasMainItem && (media.mainPhotoUrl ?? '').isNotEmpty) {
      if (i == 0) return _Slot(source: media.mainPhotoUrl!, bucket: AppConfig.bucketProfilePhotos, isMain: true);
      final j = i - 1;
      return j < photos.length ? _Slot(item: photos[j], source: photos[j].source) : null;
    }
    return i < photos.length ? _Slot(item: photos[i], source: photos[i].source, isMain: i == 0) : null;
  }

  int get _filledCount {
    var n = 0;
    for (var i = 0; i < 6; i++) {
      if (_slot(i) != null) n++;
    }
    return n;
  }

  int get _remaining => ((_media?.maxPhotos ?? 6) - _filledCount).clamp(0, 6).toInt();

  Future<void> _openSourceSheet({bool forMain = false}) async {
    final choice = await showModalBottomSheet<_Source>(
      context: context,
      backgroundColor: const Color(0xFF0E1106),
      barrierColor: Colors.black.withOpacity(0.7),
      shape: const RoundedRectangleBorder(),
      builder: (_) => _SourceSheet(libraryLimit: _remaining.clamp(1, 4).toInt()),
    );
    switch (choice) {
      case _Source.camera:
        await _pickFromCamera(forMain: forMain);
      case _Source.library:
        await _pickFromLibrary(forMain: forMain);
      case _Source.video:
        await _recordVideo();
      case null:
        break;
    }
  }

  bool _checkRoom() {
    if (_remaining > 0) return true;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('You already have 6 photos. Remove one to add another.')),
    );
    return false;
  }

  Future<void> _pickFromCamera({required bool forMain}) async {
    if (!forMain && !_checkRoom()) return;
    try {
      final file = await _picker.pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.front,
        maxWidth: 2400,
        maxHeight: 2400,
        imageQuality: 92,
      );
      if (file == null) return;
      await _adjustAll([file], forMain: forMain);
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    }
  }

  Future<void> _pickFromLibrary({required bool forMain}) async {
    if (!forMain && !_checkRoom()) return;
    try {
      final limit = forMain ? 1 : _remaining.clamp(1, 4).toInt();
      final List<XFile> files;
      if (limit == 1) {
        final one = await _picker.pickImage(source: ImageSource.gallery, maxWidth: 2400, maxHeight: 2400, imageQuality: 92);
        files = one == null ? const [] : [one];
      } else {
        files = await _picker.pickMultiImage(limit: limit, maxWidth: 2400, maxHeight: 2400, imageQuality: 92);
      }
      if (files.isEmpty) return;
      await _adjustAll(files.take(limit).toList(), forMain: forMain);
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    }
  }

  /// Runs each picked photo through Adjust photo in turn. Only the last
  /// one shows the "Photo uploaded" screen.
  Future<void> _adjustAll(List<XFile> files, {required bool forMain}) async {
    var uploadedAny = false;
    for (var i = 0; i < files.length; i++) {
      final file = files[i];
      final Uint8List bytes = await file.readAsBytes();
      if (!mounted) return;
      final uploaded = await Navigator.of(context, rootNavigator: true).push<bool>(
        MaterialPageRoute(
          builder: (_) => AdjustPhotoScreen(
            bytes: bytes,
            fileName: file.name,
            defaultToMain: forMain || _filledCount == 0,
            showSuccess: i == files.length - 1,
            repository: _repository,
          ),
        ),
      );
      if (uploaded == true) uploadedAny = true;
    }
    if (uploadedAny && mounted) _load();
  }

  Future<void> _recordVideo() async {
    try {
      final file = await _picker.pickVideo(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.front,
        maxDuration: MyMediaRepository.maxVideoLength,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.length > MyMediaRepository.maxVideoBytes) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Intro videos can be up to 50 MB.')));
        }
        return;
      }
      setState(() => _videoProgress = 0);
      final name = file.name.toLowerCase();
      await _repository.upload(
        bytes: bytes,
        fileName: file.name,
        contentType: name.endsWith('.mov') ? 'video/quicktime' : 'video/mp4',
        kind: 'video',
        onProgress: (p) {
          if (mounted) setState(() => _videoProgress = p);
        },
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Intro video uploaded. Members will see it once it is approved.')),
        );
        _load();
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _videoProgress = null);
    }
  }

  Future<void> _onFilledTap(_Slot slot) async {
    final item = slot.item;
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.ink,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!slot.isMain && item != null)
              ListTile(
                leading: const Icon(Icons.star_outline, color: AppColors.lime),
                title: Text('Set as main photo', style: AppTextStyles.body()),
                subtitle: Text('Reviewed before other members see it', style: AppTextStyles.secondary()),
                onTap: () => Navigator.pop(ctx, 'main'),
              ),
            if (slot.isMain)
              ListTile(
                leading: const Icon(Icons.swap_horiz, color: AppColors.lime),
                title: Text('Replace main photo', style: AppTextStyles.body()),
                onTap: () => Navigator.pop(ctx, 'replace'),
              ),
            if (item != null)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: AppColors.alert),
                title: Text('Remove photo', style: AppTextStyles.body(color: AppColors.alert)),
                onTap: () => Navigator.pop(ctx, 'delete'),
              ),
            ListTile(
              title: Text('Cancel', textAlign: TextAlign.center, style: AppTextStyles.body(color: AppColors.muted)),
              onTap: () => Navigator.pop(ctx),
            ),
          ],
        ),
      ),
    );
    try {
      switch (action) {
        case 'main':
          await _repository.setMainPhoto(item!.id);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Main photo updated. It will show once it is approved.')),
            );
          }
          _load();
        case 'replace':
          await _openSourceSheet(forMain: true);
        case 'delete':
          final ok = await _confirm('Remove this photo?', 'It will be removed from your profile.');
          if (ok) {
            await _repository.delete(item!.id);
            _load();
          }
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    }
  }

  Future<void> _deleteVideo(MyMediaItem video) async {
    final ok = await _confirm('Remove your intro video?', 'You can record a new one any time.');
    if (!ok) return;
    try {
      await _repository.delete(video.id);
      _load();
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    }
  }

  Future<bool> _confirm(String title, String body) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.ink,
        title: Text(title, style: AppTextStyles.bodyBold()),
        content: Text(body, style: AppTextStyles.secondary()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Remove', style: AppTextStyles.bodyBold(color: AppColors.alert)),
          ),
        ],
      ),
    );
    return ok == true;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Column(
          children: [
            // Opened with `go` from the Spotlight welcome there's nothing
            // underneath, so back goes Home.
            _TitleBar(title: 'PHOTOS', onBack: () => context.canPop() ? context.pop() : context.go('/home')),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
                  : _noProfile
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(AppDimens.pageMargin),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text("Your profile isn't ready yet", style: AppTextStyles.displaySmall(), textAlign: TextAlign.center),
                                const SizedBox(height: AppDimens.space2),
                                Text(
                                  "We couldn't find a profile for this account, so photos can't be added yet. "
                                  'Try again in a minute, or contact support if it keeps happening.',
                                  style: AppTextStyles.secondary(),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: AppDimens.space3),
                                TextButton(
                                  onPressed: () {
                                    setState(() => _noProfile = false);
                                    _load();
                                  },
                                  child: Text('Try again', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                                ),
                              ],
                            ),
                          ),
                        )
                      : _failed
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text("Couldn't load your photos.", style: AppTextStyles.body()),
                              const SizedBox(height: AppDimens.space3),
                              TextButton(
                                onPressed: _load,
                                child: Text('Try again', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                              ),
                            ],
                          ),
                        )
                      : RefreshIndicator(
                          color: AppColors.lime,
                          onRefresh: _load,
                          child: ListView(
                            padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space4, AppDimens.pageMargin, AppDimens.space6),
                            children: [
                              Text('Your photos', style: AppTextStyles.displayLarge()),
                              const SizedBox(height: AppDimens.space2),
                              Text('Up to 6 photos. Clear, recent and just you.', style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 12.5)),
                              const SizedBox(height: AppDimens.space5),
                              _PhotoGrid(
                                slot: _slot,
                                onEmptyTap: (i) => _openSourceSheet(forMain: i == 0),
                                onFilledTap: _onFilledTap,
                              ),
                              if (_media?.video != null || _videoProgress != null) ...[
                                const SizedBox(height: AppDimens.space5),
                                _VideoRow(
                                  video: _media?.video,
                                  progress: _videoProgress,
                                  onDelete: _media?.video == null ? null : () => _deleteVideo(_media!.video!),
                                ),
                              ],
                              const SizedBox(height: AppDimens.space8),
                              Text('TIPS', style: AppTextStyles.label(color: AppColors.muted)),
                              const SizedBox(height: AppDimens.space2),
                              Divider(color: AppColors.cardBorderDark, height: 1),
                              const SizedBox(height: AppDimens.space2),
                              for (final tip in const [
                                'Face the camera with good light',
                                'No group photos or sunglasses',
                                'New main photos are reviewed first',
                              ])
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: AppDimens.space2),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.check, color: AppColors.lime, size: 22),
                                      const SizedBox(width: AppDimens.space3),
                                      Expanded(child: Text(tip, style: AppTextStyles.body().copyWith(fontSize: 13.5))),
                                    ],
                                  ),
                                ),
                              const SizedBox(height: AppDimens.space8),
                              PrimaryButton(label: 'Add photos', onPressed: () => _openSourceSheet(forMain: _filledCount == 0)),
                              const SizedBox(height: AppDimens.space3),
                              Center(
                                child: Text('JPG, PNG or HEIC · up to 5 MB each', style: AppTextStyles.secondary()),
                              ),
                            ],
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Slot {
  const _Slot({this.item, required this.source, this.bucket = AppConfig.bucketProfileMedia, this.isMain = false});
  final MyMediaItem? item;
  final String source;
  final String bucket;
  final bool isMain;
}

/// Centered caps title with a back chevron — shared by screens 72–75.
class _TitleBar extends StatelessWidget {
  const _TitleBar({required this.title, required this.onBack});
  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: AppDimens.space1,
            child: IconButton(onPressed: onBack, icon: const Icon(Icons.chevron_left, color: AppColors.cream, size: 28)),
          ),
          Text(title, style: AppTextStyles.heading().copyWith(letterSpacing: 0.4)),
        ],
      ),
    );
  }
}

/// The six-slot layout from screen 72.
class _PhotoGrid extends StatelessWidget {
  const _PhotoGrid({required this.slot, required this.onEmptyTap, required this.onFilledTap});

  final _Slot? Function(int index) slot;
  final ValueChanged<int> onEmptyTap;
  final ValueChanged<_Slot> onFilledTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      const gap = AppDimens.space2;
      final w = constraints.maxWidth;
      final half = (w - gap) / 2;
      final sideH = half * 0.63;
      final mainH = sideH * 2 + gap;
      final small = (w - gap * 2) / 3;

      Widget tile(int i, double width, double height, {String addLabel = 'Add'}) {
        final s = slot(i);
        return SizedBox(
          width: width,
          height: height,
          child: s == null
              ? _EmptyTile(label: addLabel, onTap: () => onEmptyTap(i))
              : _FilledTile(slot: s, onTap: () => onFilledTap(s)),
        );
      }

      return Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              tile(0, half, mainH, addLabel: 'Add main photo'),
              const SizedBox(width: gap),
              Column(
                children: [
                  tile(1, half, sideH, addLabel: 'Add photo'),
                  const SizedBox(height: gap),
                  tile(2, half, sideH, addLabel: 'Add photo'),
                ],
              ),
            ],
          ),
          const SizedBox(height: gap),
          Row(
            children: [
              tile(3, small, small),
              const SizedBox(width: gap),
              tile(4, small, small),
              const SizedBox(width: gap),
              tile(5, small, small),
            ],
          ),
        ],
      );
    });
  }
}

class _EmptyTile extends StatelessWidget {
  const _EmptyTile({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: DashedBorder(
        color: AppColors.lime.withOpacity(0.6),
        child: Container(
          color: Colors.transparent,
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.add, color: AppColors.lime, size: 30),
              const SizedBox(height: AppDimens.space1),
              Text(label, textAlign: TextAlign.center, style: AppTextStyles.body(color: AppColors.lime).copyWith(fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilledTile extends StatelessWidget {
  const _FilledTile({required this.slot, required this.onTap});
  final _Slot slot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pending = slot.item?.pendingReview ?? false;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(border: Border.all(color: AppColors.cardBorderDark)),
        child: Stack(
          fit: StackFit.expand,
          children: [
            MemberAvatar(storagePath: slot.source, bucket: slot.bucket),
            if (slot.isMain)
              Positioned(
                top: AppDimens.space2,
                left: AppDimens.space2,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3, vertical: AppDimens.space1),
                  color: AppColors.lime,
                  child: Text('MAIN', style: AppTextStyles.label(color: AppColors.ink)),
                ),
              ),
            if (pending)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: AppDimens.space1),
                  color: Colors.black.withOpacity(0.6),
                  alignment: Alignment.center,
                  child: Text('Pending review', style: AppTextStyles.secondary(color: AppColors.lime)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _VideoRow extends StatelessWidget {
  const _VideoRow({required this.video, required this.progress, required this.onDelete});
  final MyMediaItem? video;
  final double? progress;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final uploading = progress != null;
    return Container(
      padding: const EdgeInsets.all(AppDimens.space3),
      decoration: BoxDecoration(
        color: AppColors.cardFillDark,
        border: Border.all(color: AppColors.cardBorderDark),
      ),
      child: Row(
        children: [
          const Icon(Icons.videocam_outlined, color: AppColors.lime),
          const SizedBox(width: AppDimens.space3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Intro video', style: AppTextStyles.bodyBold()),
                const SizedBox(height: 2),
                if (uploading) ...[
                  Text('Uploading ${(progress! * 100).round()}%', style: AppTextStyles.secondary(color: AppColors.lime)),
                  const SizedBox(height: AppDimens.space1),
                  LinearProgressIndicator(
                    value: progress,
                    minHeight: 3,
                    backgroundColor: AppColors.cardBorderDark,
                    valueColor: const AlwaysStoppedAnimation(AppColors.lime),
                  ),
                ] else
                  Text(
                    video?.pendingReview == true ? 'Pending review' : 'On your profile',
                    style: AppTextStyles.secondary(color: video?.pendingReview == true ? AppColors.lime : AppColors.muted),
                  ),
              ],
            ),
          ),
          if (!uploading && onDelete != null)
            IconButton(onPressed: onDelete, icon: const Icon(Icons.delete_outline, color: AppColors.muted)),
        ],
      ),
    );
  }
}

enum _Source { camera, library, video }

/// Screen 73 — "Add a photo".
class _SourceSheet extends StatelessWidget {
  const _SourceSheet({required this.libraryLimit});
  final int libraryLimit;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space3, AppDimens.pageMargin, AppDimens.space3),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: AppColors.muted.withOpacity(0.5), borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: AppDimens.space5),
            Text('Add a photo', style: AppTextStyles.displayLarge()),
            const SizedBox(height: AppDimens.space2),
            Text('Choose where your photo comes from.', style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 12.5)),
            const SizedBox(height: AppDimens.space5),
            _SourceOption(
              title: 'Take a photo',
              subtitle: 'Use your camera now',
              onTap: () => Navigator.pop(context, _Source.camera),
            ),
            const SizedBox(height: AppDimens.space2),
            _SourceOption(
              title: 'Choose from library',
              subtitle: 'Pick up to $libraryLimit photo${libraryLimit == 1 ? '' : 's'}',
              onTap: () => Navigator.pop(context, _Source.library),
            ),
            const SizedBox(height: AppDimens.space2),
            _SourceOption(
              title: 'Record intro video',
              subtitle: 'Up to 60 seconds · 50 MB',
              onTap: () => Navigator.pop(context, _Source.video),
            ),
            const SizedBox(height: AppDimens.space3),
            Center(
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text('Cancel', style: AppTextStyles.body(color: AppColors.cream).copyWith(fontSize: 14)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SourceOption extends StatelessWidget {
  const _SourceOption({required this.title, required this.subtitle, required this.onTap});
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppDimens.space4, vertical: AppDimens.space4),
        decoration: BoxDecoration(
          color: AppColors.cardFillDark,
          border: Border.all(color: AppColors.cardBorderDark),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: AppColors.lime.withOpacity(0.18), shape: BoxShape.circle),
              alignment: Alignment.center,
              child: Container(
                width: 12,
                height: 12,
                decoration: const BoxDecoration(color: AppColors.lime, shape: BoxShape.circle),
              ),
            ),
            const SizedBox(width: AppDimens.space4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTextStyles.body().copyWith(fontSize: 14.5)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: AppTextStyles.secondary().copyWith(fontSize: 11.5)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}
