import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../config/app_config.dart';
import '../../models/love_story.dart';
import '../../repositories/love_stories_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/remote_image.dart';

/// Matches "22-love-stories": a featured hero couple, a pull-quote, then
/// a list of shorter testimonials, each with a "Read" link, plus a
/// "Share your story" action.
class LoveStoriesScreen extends StatefulWidget {
  const LoveStoriesScreen({super.key});

  @override
  State<LoveStoriesScreen> createState() => _LoveStoriesScreenState();
}

class _LoveStoriesScreenState extends State<LoveStoriesScreen> {
  final _repository = LoveStoriesRepository();
  List<LoveStory> _stories = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final stories = await _repository.fetchAll();
      if (mounted) setState(() => _stories = stories);
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _shareStory() async {
    final coupleController = TextEditingController();
    final storyController = TextEditingController();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.ink,
        title: Text('Share your story', style: AppTextStyles.bodyBold()),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: coupleController,
              style: AppTextStyles.body(),
              decoration: InputDecoration(hintText: 'Your names', hintStyle: AppTextStyles.secondary()),
            ),
            const SizedBox(height: AppDimens.space3),
            TextField(
              controller: storyController,
              style: AppTextStyles.body(),
              maxLines: 4,
              decoration: InputDecoration(hintText: 'Tell us how it started...', hintStyle: AppTextStyles.secondary()),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => context.pop(false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => context.pop(true),
            child: Text('Submit', style: AppTextStyles.bodyBold(color: AppColors.lime)),
          ),
        ],
      ),
    );
    final coupleNames = coupleController.text.trim();
    final story = storyController.text.trim();
    // The dialog's own "Submit" button didn't validate before popping —
    // an empty name or story would otherwise go straight into the insert.
    if (submitted != true || coupleNames.isEmpty || story.isEmpty) return;
    try {
      await _repository.submitStory(coupleNames: coupleNames, story: story);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Thank you — our team will review it.')));
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    // No `featured` column exists on `love_stories` — pick the
    // most-liked published story as the hero instead.
    final sortedByLikes = [..._stories]..sort((a, b) => b.likes.compareTo(a.likes));
    final featured = sortedByLikes.isNotEmpty ? sortedByLikes.first : null;
    final rest = _stories.where((s) => s.id != featured?.id).toList();

    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
            : SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: AppDimens.space3),
                    Row(
                      children: [
                        IconButton(
                          onPressed: () => context.pop(),
                          icon: const Icon(Icons.chevron_left, color: AppColors.cream),
                        ),
                        Expanded(
                          child: Column(
                            children: [
                              Text('LOVE STORIES', style: AppTextStyles.heading()),
                              Text('Real couples, real covenant', style: AppTextStyles.secondary()),
                            ],
                          ),
                        ),
                        const SizedBox(width: 44),
                      ],
                    ),
                    const SizedBox(height: AppDimens.space4),
                    if (_stories.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: AppDimens.space8),
                        child: Center(child: Text('No stories published yet.', style: AppTextStyles.secondary())),
                      ),
                    if (featured != null) ...[
                      GestureDetector(
                        onTap: () => context.push('/community/love-stories/${featured.id}', extra: featured),
                        child: ClipRRect(
                        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                        child: SizedBox(
                          height: 180,
                          width: double.infinity,
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: RemoteImage(storagePath: featured.mediaPath, url: featured.mediaUrl, bucket: AppConfig.bucketEventMedia),
                              ),
                              Positioned(
                                left: AppDimens.space3,
                                bottom: AppDimens.space3,
                                child: Text(
                                  [featured.couple, featured.detail].whereType<String>().where((s) => s.isNotEmpty).join(' — '),
                                  style: AppTextStyles.bodyBold(),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      ),
                      const SizedBox(height: AppDimens.space4),
                      if (featured.quote != null) Text('"${featured.quote}"', style: AppTextStyles.displaySmall()),
                      if (featured.body != null) ...[
                        const SizedBox(height: AppDimens.space2),
                        Text(featured.body!, style: AppTextStyles.secondary()),
                      ],
                      const SizedBox(height: AppDimens.space6),
                    ],
                    for (final story in rest) ...[
                      _StoryRow(story: story),
                      const SizedBox(height: AppDimens.space3),
                    ],
                    const SizedBox(height: AppDimens.space3),
                    SecondaryButton(label: 'Share your story', onPressed: _shareStory),
                    const SizedBox(height: AppDimens.space6),
                  ],
                ),
              ),
      ),
    );
  }
}

class _StoryRow extends StatelessWidget {
  const _StoryRow({required this.story});
  final LoveStory story;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => context.push('/community/love-stories/${story.id}', extra: story),
      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
      child: Container(
      padding: const EdgeInsets.all(AppDimens.space3),
      decoration: BoxDecoration(
        color: AppColors.cardFillDark,
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 52,
            height: 52,
            child: RemoteImage(storagePath: story.mediaPath, url: story.mediaUrl, bucket: AppConfig.bucketEventMedia, borderRadius: AppDimens.radiusCard),
          ),
          const SizedBox(width: AppDimens.space3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(story.couple, style: AppTextStyles.bodyBold()),
                const SizedBox(height: 2),
                Text(
                  [story.title, story.detail].whereType<String>().where((s) => s.isNotEmpty).join(' · '),
                  style: AppTextStyles.secondary(),
                ),
              ],
            ),
          ),
          Text('READ', style: AppTextStyles.label(color: AppColors.lime)),
        ],
      ),
    ),
    );
  }
}