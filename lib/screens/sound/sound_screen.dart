import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../models/sound_item.dart';
import '../../models/sound_pack.dart';
import '../../repositories/sound_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_card.dart';
import '../../widgets/sound_thumbnail.dart';
import '../../widgets/screen_header.dart';

/// Revamped Covenant Sound hub: a now-playing hero (tapping it opens the
/// full-screen player), category pills, a horizontally-scrolling "Packs"
/// section (really `sound_categories` — see SoundCategory's doc comment),
/// a "Challenges" section with per-day progress, then the teaching list.
/// Thumbnails render via SoundThumbnail since real `sound_content` rows
/// are YouTube-based (`thumbnail_url`, a live URL) rather than a
/// storage-only path (v2 guide §13).
class SoundScreen extends StatefulWidget {
  const SoundScreen({super.key});

  @override
  State<SoundScreen> createState() => _SoundScreenState();
}

class _SoundScreenState extends State<SoundScreen> {
  final _repository = SoundRepository();
  int _category = 0;
  final _categories = const ['All', 'Worship', 'Teaching', 'Testimony', 'Packs'];

  List<SoundItem> _items = [];
  List<SoundCategory> _libraryCategories = [];
  List<SoundChallenge> _challenges = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final items = await _repository.fetchAll();
      final categories = await _repository.fetchCategories();
      final challenges = await _repository.fetchChallenges();
      if (mounted) {
        setState(() {
          _items = items;
          _libraryCategories = categories;
          _challenges = challenges;
        });
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _advanceChallenge(SoundChallenge challenge) async {
    try {
      await _repository.markChallengeDayComplete(challenge.id, challenge.daysCompleted + 1);
      _load();
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    }
  }

  List<SoundItem> get _visible {
    if (_category == 0) return _items;
    final label = _categories[_category].toLowerCase();
    return _items.where((i) => i.category.toLowerCase() == label || (label == 'packs' && i.category.toLowerCase() == 'pack')).toList();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: AppColors.inkDeep,
        body: Center(child: CircularProgressIndicator(color: AppColors.lime)),
      );
    }

    final items = _visible;
    final featured = _items.isNotEmpty ? _items.first : null;

    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          color: AppColors.lime,
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
            children: [
              const SizedBox(height: AppDimens.space3),
              const ScreenHeader(title: 'The Covenant Sound', subtitle: 'Fresh order every day'),
              const SizedBox(height: AppDimens.space4),
              if (featured != null)
                InkWell(
                  onTap: () => context.push('/community/sound/now-playing/${featured.id}'),
                  borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                    child: Container(
                      decoration: BoxDecoration(border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            height: 150,
                            width: double.infinity,
                            child: Stack(
                              children: [
                                Positioned.fill(
                                  child: SoundThumbnail(
                                    storagePath: featured.thumbnailStoragePath,
                                    url: featured.thumbnailUrl,
                                    seed: featured.avatarSeed,
                                  ),
                                ),
                                Center(
                                  child: Container(
                                    width: 48,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(color: AppColors.lime, width: 1.5),
                                    ),
                                    child: const Icon(Icons.play_arrow, color: AppColors.lime, size: 22),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            width: double.infinity,
                            color: AppColors.ink,
                            padding: const EdgeInsets.all(AppDimens.space4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('NOW PLAYING', style: AppTextStyles.label(color: AppColors.lime)),
                                const SizedBox(height: 4),
                                Text(featured.title, style: AppTextStyles.bodyBold()),
                                const SizedBox(height: 2),
                                Text('${featured.category} · ${featured.duration}', style: AppTextStyles.secondary()),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: AppDimens.space4),
              SizedBox(
                height: 34,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _categories.length,
                  separatorBuilder: (_, __) => const SizedBox(width: AppDimens.space2),
                  itemBuilder: (context, i) => GestureDetector(
                    onTap: () => setState(() => _category = i),
                    child: AppPill(label: _categories[i], filled: i == _category),
                  ),
                ),
              ),
              if (_libraryCategories.isNotEmpty) ...[
                const SizedBox(height: AppDimens.space5),
                Text('PACKS', style: AppTextStyles.label(color: AppColors.muted)),
                const SizedBox(height: AppDimens.space2),
                SizedBox(
                  height: 96,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _libraryCategories.length,
                    separatorBuilder: (_, __) => const SizedBox(width: AppDimens.space3),
                    itemBuilder: (context, i) {
                      final category = _libraryCategories[i];
                      return Container(
                        width: 160,
                        padding: const EdgeInsets.all(AppDimens.space3),
                        decoration: BoxDecoration(
                          color: AppColors.cardFillDark,
                          borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                          border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if ((category.icon ?? '').isNotEmpty) Text(category.icon!, style: const TextStyle(fontSize: 18)),
                            const Spacer(),
                            Text(category.name, style: AppTextStyles.bodyBold().copyWith(fontSize: 13), maxLines: 2, overflow: TextOverflow.ellipsis),
                            if ((category.blurb ?? '').isNotEmpty)
                              Text(category.blurb!, style: AppTextStyles.secondary(), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
              if (_challenges.isNotEmpty) ...[
                const SizedBox(height: AppDimens.space5),
                Text('CHALLENGES', style: AppTextStyles.label(color: AppColors.muted)),
                const SizedBox(height: AppDimens.space2),
                for (final challenge in _challenges) ...[
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: AppDimens.space2),
                    padding: const EdgeInsets.all(AppDimens.space3),
                    decoration: BoxDecoration(
                      color: AppColors.cardFillDark,
                      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                      border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(challenge.title, style: AppTextStyles.bodyBold()),
                              Text(
                                challenge.joined
                                    ? '${challenge.daysCompleted} day${challenge.daysCompleted == 1 ? '' : 's'} completed · ${challenge.pointsPerDay} pts/day'
                                    : '${challenge.pointsPerDay} pts/day',
                                style: AppTextStyles.secondary(),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(
                          width: 90,
                          child: OutlinedButton(
                            onPressed: () => _advanceChallenge(challenge),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.lime,
                              side: const BorderSide(color: AppColors.lime),
                              padding: const EdgeInsets.symmetric(vertical: 6),
                            ),
                            child: Text(challenge.joined ? 'Next day' : 'Start', style: AppTextStyles.label(color: AppColors.lime)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
              const SizedBox(height: AppDimens.space5),
              if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppDimens.space6),
                  child: Center(child: Text('Nothing here yet.', style: AppTextStyles.secondary())),
                )
              else
                for (final item in items) ...[
                  AppCard(
                    onTap: () => context.push('/community/sound/${item.id}'),
                    margin: const EdgeInsets.only(bottom: AppDimens.space3),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 46,
                          height: 46,
                          child: SoundThumbnail(
                            storagePath: item.thumbnailStoragePath,
                            url: item.thumbnailUrl,
                            borderRadius: AppDimens.radiusCard,
                            seed: item.avatarSeed,
                          ),
                        ),
                        const SizedBox(width: AppDimens.space3),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(item.title, style: AppTextStyles.bodyBold()),
                              const SizedBox(height: 2),
                              Text('${item.category} · ${item.duration}', style: AppTextStyles.secondary()),
                            ],
                          ),
                        ),
                        GestureDetector(
                          onTap: () async {
                            try {
                              await _repository.toggleLike(item.id, liked: !item.liked);
                              await _load();
                            } catch (error) {
                              if (mounted) BackendError.showSnackBar(context, error);
                            }
                          },
                          child: Icon(
                            item.liked ? Icons.favorite : Icons.favorite_border,
                            color: item.liked ? AppColors.lime : AppColors.muted,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: AppDimens.space3),
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: AppColors.lime, width: 1.2),
                          ),
                          child: const Icon(Icons.play_arrow, color: AppColors.lime, size: 16),
                        ),
                      ],
                    ),
                  ),
                ],
              const SizedBox(height: AppDimens.space6),
            ],
          ),
        ),
      ),
    );
  }
}
