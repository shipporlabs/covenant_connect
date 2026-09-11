import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../data/mock_data.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_card.dart';
import '../../widgets/avatar_placeholder.dart';
import '../../widgets/screen_header.dart';

class BrowseScreen extends StatefulWidget {
  const BrowseScreen({super.key});

  @override
  State<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends State<BrowseScreen> {
  int _filter = 0;
  final _filters = const ['All', 'Verified', 'Lagos', 'Within a year'];

  @override
  Widget build(BuildContext context) {
    final members = MockData.members;
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppDimens.space3),
              ScreenHeader(title: 'Browse members', subtitle: 'Shuffled for you · ${members.length} members'),
              const SizedBox(height: AppDimens.space4),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3),
                      decoration: BoxDecoration(
                        color: AppColors.cardFillDark,
                        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                        border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.search, size: 18, color: AppColors.muted),
                          const SizedBox(width: AppDimens.space2),
                          Expanded(
                            child: TextField(
                              style: AppTextStyles.body(),
                              decoration: InputDecoration(
                                hintText: 'Search name, city, church',
                                hintStyle: AppTextStyles.secondary(),
                                border: InputBorder.none,
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: AppDimens.space3),
                  Container(
                    width: AppDimens.minTapTarget,
                    height: AppDimens.minTapTarget,
                    decoration: BoxDecoration(
                      color: AppColors.cardFillActive,
                      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                      border: Border.all(color: AppColors.lime, width: AppDimens.borderWidth),
                    ),
                    child: const Icon(Icons.tune, size: 18, color: AppColors.lime),
                  ),
                ],
              ),
              const SizedBox(height: AppDimens.space3),
              SizedBox(
                height: 34,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _filters.length,
                  separatorBuilder: (_, __) => const SizedBox(width: AppDimens.space2),
                  itemBuilder: (context, i) => GestureDetector(
                    onTap: () => setState(() => _filter = i),
                    child: AppPill(label: _filters[i], filled: i == _filter),
                  ),
                ),
              ),
              const SizedBox(height: AppDimens.space4),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.only(bottom: AppDimens.space4),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: AppDimens.space3,
                    crossAxisSpacing: AppDimens.space3,
                    childAspectRatio: 0.78,
                  ),
                  itemCount: members.length,
                  itemBuilder: (context, i) {
                    final m = members[i];
                    return GestureDetector(
                      onTap: () => context.push('/browse/member/${m.id}'),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                        child: Container(
                          decoration: BoxDecoration(
                            border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: AvatarPlaceholder(seed: m.avatarSeed)),
                              Container(
                                width: double.infinity,
                                color: AppColors.ink,
                                padding: const EdgeInsets.all(AppDimens.space3),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('${m.name}, ${m.age}', style: AppTextStyles.bodyBold()),
                                    const SizedBox(height: 2),
                                    Text('${m.city} · ${m.maritalStatus}', style: AppTextStyles.secondary()),
                                    const SizedBox(height: AppDimens.space2),
                                    if (m.verified) const AppPill(label: 'Verified', active: true),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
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
