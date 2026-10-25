import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../config/app_config.dart';
import '../../models/love_story.dart';
import '../../repositories/love_stories_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/remote_image.dart';

/// The love story reader (v3.3 mobile API guide §4, "Story reader
/// design"): a full-bleed 16:9 photo with 24px rounded bottom corners and
/// the couple's names over a dark gradient; the title in the display
/// serif; the pull-quote in gold italic with a left gold rule; the body
/// at 17px / 1.6 line height on cream; and a footer row with the heart
/// count and a Share button.
class LoveStoryDetailScreen extends StatefulWidget {
  const LoveStoryDetailScreen({super.key, required this.storyId, this.initial});

  final String storyId;

  /// Optional already-loaded copy (from the list) so the page can render
  /// instantly while the full story loads.
  final LoveStory? initial;

  @override
  State<LoveStoryDetailScreen> createState() => _LoveStoryDetailScreenState();
}

class _LoveStoryDetailScreenState extends State<LoveStoryDetailScreen> {
  static const _gold = Color(0xFFC9A24A);
  static const _creamPage = Color(0xFFF7F3E8);
  static const _bodyInk = Color(0xFF2A2A1E);

  final _repository = LoveStoriesRepository();
  LoveStory? _story;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _story = widget.initial;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _story == null;
      _failed = false;
    });
    try {
      final story = await _repository.fetchOne(widget.storyId).timeout(const Duration(seconds: 20));
      if (mounted) setState(() => _story = story);
    } catch (error) {
      if (mounted) {
        if (_story == null) setState(() => _failed = true);
        if (_story == null) BackendError.showSnackBar(context, error);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _share() async {
    final story = _story;
    if (story == null) return;
    try {
      final url = await _repository.shareUrl(story.id);
      // Copies the link. Add the `share_plus` package and call
      // `Share.share('${story.couple}\n$url')` for the native share sheet.
      await Clipboard.setData(ClipboardData(text: url));
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Story link copied.')));
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final story = _story;
    if (story == null) {
      return Scaffold(
        backgroundColor: AppColors.inkDeep,
        body: SafeArea(
          child: Stack(
            children: [
              Positioned(
                left: AppDimens.space2,
                top: AppDimens.space2,
                child: IconButton(onPressed: () => context.pop(), icon: const Icon(Icons.chevron_left, color: AppColors.cream)),
              ),
              Center(
                child: _loading
                    ? const CircularProgressIndicator(color: AppColors.lime)
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_failed ? "Couldn't load this story." : 'Story not found.', style: AppTextStyles.body()),
                          const SizedBox(height: AppDimens.space3),
                          TextButton(onPressed: _load, child: Text('Try again', style: AppTextStyles.bodyBold(color: AppColors.lime))),
                        ],
                      ),
              ),
            ],
          ),
        ),
      );
    }

    final topInset = MediaQuery.of(context).padding.top;
    final width = MediaQuery.of(context).size.width;
    final heroHeight = width * 9 / 16 + topInset;
    final hasMedia = (story.mediaUrl ?? '').isNotEmpty || (story.mediaPath ?? '').isNotEmpty;
    final title = (story.title ?? '').trim();
    final showTitle = title.isNotEmpty && title != story.couple;
    final body = (story.body ?? '').trim();

    return Scaffold(
      backgroundColor: _creamPage,
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Hero
            ClipRRect(
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
              child: SizedBox(
                height: heroHeight,
                width: double.infinity,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: hasMedia
                          ? RemoteImage(storagePath: story.mediaPath, url: story.mediaUrl, bucket: AppConfig.bucketEventMedia)
                          : Container(color: const Color(0xFF262D0F)),
                    ),
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.black.withOpacity(0.35), Colors.transparent, Colors.black.withOpacity(0.78)],
                            stops: const [0, 0.45, 1],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: topInset + AppDimens.space1,
                      left: AppDimens.space2,
                      child: IconButton(onPressed: () => context.pop(), icon: const Icon(Icons.chevron_left, color: Colors.white, size: 28)),
                    ),
                    Positioned(
                      left: AppDimens.pageMargin,
                      right: AppDimens.pageMargin,
                      bottom: AppDimens.space4,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(story.couple, style: AppTextStyles.displaySmall(color: Colors.white).copyWith(fontSize: 24)),
                          if ((story.detail ?? '').isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(story.detail!, style: AppTextStyles.secondary(color: Colors.white.withOpacity(0.85))),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if ((story.mediaCaption ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space2, AppDimens.pageMargin, 0),
                child: Text(story.mediaCaption!, style: AppTextStyles.secondary(color: const Color(0xFF6B6B58)).copyWith(fontSize: 12)),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space5, AppDimens.pageMargin, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showTitle) ...[
                    Text(title, style: AppTextStyles.displaySmall(color: AppColors.lightForeground).copyWith(fontSize: 26, height: 1.2)),
                    const SizedBox(height: AppDimens.space4),
                  ],
                  if ((story.quote ?? '').trim().isNotEmpty) ...[
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(width: 3, color: _gold),
                          const SizedBox(width: AppDimens.space3),
                          Expanded(
                            child: Text(
                              story.quote!.trim(),
                              style: AppTextStyles.displaySmall(color: _gold).copyWith(fontSize: 19, fontStyle: FontStyle.italic, height: 1.4),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppDimens.space5),
                  ],
                  if (body.isNotEmpty)
                    for (final paragraph in body.split(RegExp(r'\n\s*\n')))
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppDimens.space3),
                        child: Text(paragraph.trim(), style: AppTextStyles.body(color: _bodyInk).copyWith(fontSize: 17, height: 1.6)),
                      ),
                  const SizedBox(height: AppDimens.space3),
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: AppDimens.space3),
                    decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0x22000000)))),
                    child: Row(
                      children: [
                        const Icon(Icons.favorite, color: Color(0xFFD9534F), size: 20),
                        const SizedBox(width: AppDimens.space2),
                        Text('${story.likes}', style: AppTextStyles.bodyBold(color: _bodyInk)),
                        const Spacer(),
                        OutlinedButton.icon(
                          onPressed: _share,
                          icon: const Icon(Icons.ios_share, size: 18, color: _bodyInk),
                          label: Text('Share', style: AppTextStyles.bodyBold(color: _bodyInk)),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0x55000000)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppDimens.radiusCard)),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppDimens.space6),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}