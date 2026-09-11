import 'package:flutter/material.dart';
import '../../data/mock_data.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_card.dart';
import '../../widgets/avatar_placeholder.dart';
import '../../widgets/screen_header.dart';

class SoundScreen extends StatefulWidget {
  const SoundScreen({super.key});

  @override
  State<SoundScreen> createState() => _SoundScreenState();
}

class _SoundScreenState extends State<SoundScreen> {
  int _category = 0;
  final _categories = const ['All', 'Worship', 'Teaching', 'Testimony', 'Packs'];

  @override
  Widget build(BuildContext context) {
    final items = MockData.soundItems;
    final featured = items.first;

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
                            Positioned.fill(child: AvatarPlaceholder(seed: featured.avatarSeed)),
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
                            Text('Waiting Well · Episode 12', style: AppTextStyles.bodyBold()),
                            const SizedBox(height: 2),
                            Text('Teaching · 18 min · Pastor Ada', style: AppTextStyles.secondary()),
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
                            child: AvatarPlaceholder(borderRadius: AppDimens.radiusCard, seed: item.avatarSeed),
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
            ],
          ),
        ),
      ),
    );
  }
}
