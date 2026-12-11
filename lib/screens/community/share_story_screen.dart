import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../repositories/love_stories_repository.dart';
import '../../services/backend_error.dart';
import '../../services/photo_processing.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/screen_kit.dart';

/// Screen 41 — Share your story. Title, couple names, the story (20+
/// characters), an optional photo or video with a caption. Submits via
/// `POST /stories` (v3.3 §4) and opens screen 42.
class ShareStoryScreen extends StatefulWidget {
  const ShareStoryScreen({super.key});

  @override
  State<ShareStoryScreen> createState() => _ShareStoryScreenState();
}

class _PickedMedia {
  const _PickedMedia(this.bytes, this.ext, this.kind, this.name);
  final Uint8List bytes;
  final String ext;
  final String kind;
  final String name;
}

class _ShareStoryScreenState extends State<ShareStoryScreen> {
  static const _maxPhoto = 8 * 1024 * 1024;
  static const _maxVideo = 60 * 1024 * 1024;

  final _repository = LoveStoriesRepository();
  final _title = TextEditingController();
  final _couple = TextEditingController();
  final _story = TextEditingController();
  final _caption = TextEditingController();

  _PickedMedia? _media;
  bool _submitting = false;
  double? _progress;
  bool _tried = false;

  String? get _titleError => _tried && _title.text.trim().isEmpty ? 'Give your story a title.' : null;
  String? get _coupleError => _tried && _couple.text.trim().isEmpty ? 'Add both of your names.' : null;
  String? get _storyError =>
      _tried && _story.text.trim().length < 20 ? 'Tell us a little more — at least 20 characters.' : null;

  void _revalidate(String _) {
    if (_tried) setState(() {});
  }

  @override
  void dispose() {
    _title.dispose();
    _couple.dispose();
    _story.dispose();
    _caption.dispose();
    super.dispose();
  }

  Future<void> _pickMedia() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.ink,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_outlined, color: AppColors.lime),
              title: Text('Photo', style: AppTextStyles.body()),
              subtitle: Text('Up to 8 MB', style: AppTextStyles.secondary()),
              onTap: () => Navigator.of(sheet).pop('photo'),
            ),
            ListTile(
              leading: const Icon(Icons.videocam_outlined, color: AppColors.lime),
              title: Text('Video', style: AppTextStyles.body()),
              subtitle: Text('Up to 60 MB', style: AppTextStyles.secondary()),
              onTap: () => Navigator.of(sheet).pop('video'),
            ),
            if (_media != null)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: AppColors.cream),
                title: Text('Remove', style: AppTextStyles.body()),
                onTap: () => Navigator.of(sheet).pop('remove'),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'remove') {
      setState(() => _media = null);
      return;
    }

    final picker = ImagePicker();
    try {
      if (choice == 'photo') {
        final file = await picker.pickImage(source: ImageSource.gallery, maxWidth: 2048, maxHeight: 2048, imageQuality: 85);
        if (file == null) return;
        var bytes = await file.readAsBytes();
        var ext = _ext(file.name, 'jpg');
        if (!{'jpg', 'jpeg', 'png', 'webp'}.contains(ext) || bytes.length > _maxPhoto) {
          bytes = (await cropAndCompress(bytes, NormalizedCrop.full, maxBytes: 4 * 1024 * 1024)).bytes;
          ext = 'jpg';
        }
        if (bytes.length > _maxPhoto) {
          _say('That photo is over 8 MB. Try a smaller one.');
          return;
        }
        if (mounted) setState(() => _media = _PickedMedia(bytes, ext == 'jpeg' ? 'jpg' : ext, 'photo', file.name));
      } else {
        final file = await picker.pickVideo(source: ImageSource.gallery);
        if (file == null) return;
        final size = await file.length();
        if (size > _maxVideo) {
          _say('That video is over 60 MB. Trim it or pick a shorter one.');
          return;
        }
        final bytes = await file.readAsBytes();
        if (mounted) setState(() => _media = _PickedMedia(bytes, _ext(file.name, 'mp4'), 'video', file.name));
      }
    } on PhotoFormatException {
      _say('Use a JPG, PNG or WebP photo.');
    } catch (_) {
      _say("Couldn't open your gallery. Allow photo access in Settings and try again.");
    }
  }

  static String _ext(String name, String fallback) {
    final dot = name.lastIndexOf('.');
    return dot >= 0 && dot < name.length - 1 ? name.substring(dot + 1).toLowerCase() : fallback;
  }

  void _say(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() => _tried = true);
    if (_titleError != null || _coupleError != null || _storyError != null) return;
    setState(() {
      _submitting = true;
      _progress = _media == null ? null : 0;
    });
    try {
      final media = _media;
      await _repository.submitStoryV3(
        title: _title.text.trim(),
        couple: _couple.text.trim(),
        body: _story.text.trim(),
        mediaBytes: media?.bytes,
        mediaExt: media?.ext,
        mediaKind: media?.kind,
        mediaCaption: _caption.text.trim(),
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
      if (mounted) context.pushReplacement('/community/love-stories/share/received');
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
          _progress = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = _media;
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Column(
          children: [
            TitleBar(title: 'Share your story', onBack: () => context.pop()),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space3, AppDimens.pageMargin, AppDimens.space6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Tell us how God wrote your love story.', style: AppTextStyles.body()),
                    const SizedBox(height: AppDimens.space4),
                    BoxedField(
                      label: 'Story title',
                      controller: _title,
                      hint: 'The prayer that started it all',
                      maxLength: 120,
                      errorText: _titleError,
                      onChanged: _revalidate,
                    ),
                    const SizedBox(height: AppDimens.space4),
                    BoxedField(
                      label: 'Couple names',
                      controller: _couple,
                      hint: 'Grace & Daniel',
                      maxLength: 80,
                      errorText: _coupleError,
                      onChanged: _revalidate,
                    ),
                    const SizedBox(height: AppDimens.space4),
                    BoxedField(
                      label: 'Your story',
                      controller: _story,
                      hint: 'How did you meet? What did God do?',
                      minLines: 7,
                      maxLines: 14,
                      errorText: _storyError,
                      onChanged: _revalidate,
                    ),
                    const SizedBox(height: AppDimens.space5),
                    const SectionLabel('Photo or video'),
                    const SizedBox(height: AppDimens.space3),
                    SizedBox(
                      height: 112,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          GestureDetector(
                            onTap: _submitting ? null : _pickMedia,
                            child: Container(
                              width: 112,
                              decoration: BoxDecoration(
                                color: kFieldFill,
                                border: Border.all(color: AppColors.cream.withOpacity(0.15)),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: media == null
                                  ? Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        const Icon(Icons.add, color: AppColors.lime, size: 36),
                                        const SizedBox(height: 6),
                                        Text('Add media', style: AppTextStyles.secondary(color: AppColors.cream)),
                                      ],
                                    )
                                  : media.kind == 'photo'
                                      ? Image.memory(media.bytes, fit: BoxFit.cover)
                                      : Column(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            const Icon(Icons.play_circle_outline, color: AppColors.lime, size: 34),
                                            const SizedBox(height: 6),
                                            Text('Video added', style: AppTextStyles.secondary(color: AppColors.cream)),
                                          ],
                                        ),
                            ),
                          ),
                          const SizedBox(width: AppDimens.space3),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                              decoration: BoxDecoration(
                                color: kFieldFill,
                                border: Border.all(color: AppColors.cream.withOpacity(0.15)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Caption', style: AppTextStyles.bodyBold(color: AppColors.muted)),
                                  const SizedBox(height: 4),
                                  Expanded(
                                    child: TextField(
                                      controller: _caption,
                                      enabled: media != null,
                                      maxLines: 2,
                                      style: AppTextStyles.body(),
                                      decoration: InputDecoration(
                                        hintText: media == null ? 'Add a photo or video first' : 'Our engagement day',
                                        hintStyle: AppTextStyles.body(color: AppColors.muted),
                                        border: InputBorder.none,
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppDimens.space3),
                    Text('Photos up to 8MB · video up to 60MB', style: AppTextStyles.secondary()),
                    if (_progress != null) ...[
                      const SizedBox(height: AppDimens.space3),
                      LinearProgressIndicator(
                        value: _progress,
                        minHeight: 4,
                        color: AppColors.lime,
                        backgroundColor: AppColors.cream.withOpacity(0.1),
                      ),
                      const SizedBox(height: 4),
                      Text('Uploading… ${((_progress ?? 0) * 100).round()}%', style: AppTextStyles.secondary()),
                    ],
                    const SizedBox(height: AppDimens.space5),
                    BigPrimaryButton(label: 'Submit story', onPressed: _submit, busy: _submitting),
                    const SizedBox(height: AppDimens.space4),
                    Center(child: Text('Stories are reviewed before they appear.', style: AppTextStyles.secondary())),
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

/// Screen 42 — Story received.
class StoryReceivedScreen extends StatelessWidget {
  const StoryReceivedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: ResultScreenBody(
          icon: const Icon(Icons.check, color: AppColors.lime, size: 64),
          title: 'Story received',
          body: 'Thank you for sharing what God has done.\nOur team reviews every story before it appears in Love Stories.',
          note: 'You will get a notification once it is published.\nMost stories are reviewed within 48 hours.',
          primaryLabel: 'Back to Love Stories',
          onPrimary: () => context.go('/community/love-stories'),
          secondaryLabel: 'Share another story',
          onSecondary: () => context.pushReplacement('/community/love-stories/share'),
        ),
      ),
    );
  }
}
