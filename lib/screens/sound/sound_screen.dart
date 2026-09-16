import 'package:flutter/material.dart';
import '../../config/app_config.dart';
import '../../models/sound_item.dart';
import '../../repositories/sound_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_card.dart';
import '../../widgets/member_avatar.dart';
import '../../widgets/screen_header.dart';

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
      if (mounted) setState(() => _items = items);
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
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
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppDimens.space3),
              const ScreenHeader(title: 'The Covenant Sound', subtitle: 'Fresh order every day'),
              const SizedBox(height: AppDimens.space4),
              if (featured != null)
                ClipRRect(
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
                                child: MemberAvatar(
                                  storagePath: featured.thumbnailStoragePath,
                                  bucket: AppConfig.bucketSoundThumbnails,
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
              const SizedBox(height: AppDimens.space4),
              Expanded(
                child: items.isEmpty
                    ? Center(child: Text('Nothing here yet.', style: AppTextStyles.secondary()))
                    : RefreshIndicator(
                        onRefresh: _load,
                        color: AppColors.lime,
                        child: ListView.separated(
                          itemCount: items.length,
                          separatorBuilder: (_, __) => const SizedBox(height: AppDimens.space3),
                          itemBuilder: (context, i) {
                            final item = items[i];
                            return AppCard(
                              onTap: () {},
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 46,
                                    height: 46,
                                    child: MemberAvatar(
                                      storagePath: item.thumbnailStoragePath,
                                      bucket: AppConfig.bucketSoundThumbnails,
                                      borderRadius: AppDimens.radiusCard,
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
                            );
                          },
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
