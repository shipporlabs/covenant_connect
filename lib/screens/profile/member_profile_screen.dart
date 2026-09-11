import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../data/mock_data.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/avatar_placeholder.dart';

class MemberProfileScreen extends StatelessWidget {
  const MemberProfileScreen({super.key, required this.memberId});

  final String memberId;

  @override
  Widget build(BuildContext context) {
    final member = MockData.members.firstWhere(
      (m) => m.id == memberId,
      orElse: () => MockData.members.first,
    );

    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 300,
                child: Stack(
                  children: [
                    Positioned.fill(child: AvatarPlaceholder(seed: member.avatarSeed)),
                    Positioned(
                      top: AppDimens.space2,
                      left: AppDimens.pageMargin,
                      child: IconButton(
                        onPressed: () => context.pop(),
                        icon: const Icon(Icons.chevron_left, color: AppColors.cream),
                      ),
                    ),
                    Positioned(
                      top: AppDimens.space4,
                      right: AppDimens.pageMargin,
                      child: Text('Report', style: AppTextStyles.bodyBold(color: AppColors.cream)),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: AppDimens.space4),
                    Text('${member.name}, ${member.age}', style: AppTextStyles.displaySmall()),
                    const SizedBox(height: AppDimens.space1),
                    Text('${member.city} · ${member.maritalStatus}', style: AppTextStyles.secondary()),
                    const SizedBox(height: AppDimens.space3),
                    Wrap(
                      spacing: AppDimens.space2,
                      runSpacing: AppDimens.space2,
                      children: member.tags
                          .map((t) => AppPill(label: t, active: t.toLowerCase().contains('verified')))
                          .toList(),
                    ),
                    const SizedBox(height: AppDimens.space4),
                    AppCard(
                      active: true,
                      onTap: () {},
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Seek warm intro', style: AppTextStyles.bodyBold(color: AppColors.ink)),
                                const SizedBox(height: 2),
                                Text(
                                  'An advisor calls you, then sets up the meet',
                                  style: AppTextStyles.secondary(color: AppColors.ink.withOpacity(0.7)),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            width: 34,
                            height: 34,
                            decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.lime),
                            child: const Icon(Icons.arrow_forward, size: 18, color: AppColors.ink),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppDimens.space3),
                    Row(
                      children: [
                        Expanded(
                          child: SecondaryButton(label: 'Pray & Connect', onPressed: () => context.push('/chats/${member.id}')),
                        ),
                        const SizedBox(width: AppDimens.space3),
                        Expanded(child: SecondaryButton(label: 'Save', onPressed: () {})),
                      ],
                    ),
                    const SizedBox(height: AppDimens.space6),
                    Text('HER ANSWERS', style: AppTextStyles.label(color: AppColors.muted)),
                    const SizedBox(height: AppDimens.space4),
                    if (member.faithJourney != null) ...[
                      Text('Faith journey', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                      const SizedBox(height: AppDimens.space1),
                      Text(member.faithJourney!, style: AppTextStyles.body()),
                      const SizedBox(height: AppDimens.space4),
                    ],
                    if (member.prayingFor != null) ...[
                      Text('What she is praying for', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                      const SizedBox(height: AppDimens.space1),
                      Text(member.prayingFor!, style: AppTextStyles.body()),
                    ],
                    const SizedBox(height: AppDimens.space8),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
