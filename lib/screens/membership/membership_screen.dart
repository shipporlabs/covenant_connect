import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../data/mock_data.dart';
import '../../models/membership_plan.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';

class MembershipScreen extends StatelessWidget {
  const MembershipScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final currentPlan = MockData.plans.firstWhere((p) => p.isCurrent, orElse: () => MockData.plans.first);

    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: SingleChildScrollView(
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
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Membership', style: AppTextStyles.heading()),
                      Text('You are on ${currentPlan.name}', style: AppTextStyles.secondary()),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: AppDimens.space4),
              Text(
                'Choose the plan that matches how seriously you are praying about this season.',
                style: AppTextStyles.body(),
              ),
              const SizedBox(height: AppDimens.space6),
              for (final plan in MockData.plans) _PlanTile(plan: plan),
              const SizedBox(height: AppDimens.space3),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('7-day Gold Pass · NGN 2,400', style: AppTextStyles.bodyBold()),
                    const SizedBox(height: 2),
                    Text('One per member. Returns to your current plan after.', style: AppTextStyles.secondary()),
                  ],
                ),
              ),
              const SizedBox(height: AppDimens.space8),
              _FaqItem(
                question: 'Can I pay once instead of subscribing?',
                answer: 'Yes. A one-off month gives full access for 30 days, then returns to Seeker.',
              ),
              const SizedBox(height: AppDimens.space4),
              _FaqItem(
                question: 'What happens to my chats if I downgrade?',
                answer: 'Existing conversations stay open. Only new matches and connects are limited.',
              ),
              const SizedBox(height: AppDimens.space6),
              Text('Pay by card, bank transfer, USSD or one-off month.', style: AppTextStyles.secondary()),
              const SizedBox(height: AppDimens.space6),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlanTile extends StatelessWidget {
  const _PlanTile({required this.plan});
  final MembershipPlan plan;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppDimens.space3),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AppCard(
            active: plan.mostChosen,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: Text(plan.name, style: AppTextStyles.displaySmall().copyWith(fontSize: 16))),
                    Text(
                      plan.price,
                      style: AppTextStyles.bodyBold(color: plan.mostChosen ? AppColors.lime : AppColors.cream),
                    ),
                  ],
                ),
                const SizedBox(height: AppDimens.space2),
                Text(plan.features, style: AppTextStyles.secondary()),
                if (plan.mostChosen) ...[
                  const SizedBox(height: AppDimens.space3),
                  PrimaryButton(label: 'Upgrade to Gold', onPressed: () {}),
                ],
              ],
            ),
          ),
          if (plan.mostChosen)
            Positioned(
              top: -10,
              right: AppDimens.space3,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: AppDimens.space2, vertical: 3),
                decoration: BoxDecoration(color: AppColors.lime, borderRadius: BorderRadius.circular(AppDimens.radiusPill)),
                child: Text('Most chosen', style: AppTextStyles.label(color: AppColors.ink)),
              ),
            ),
        ],
      ),
    );
  }
}

class _FaqItem extends StatelessWidget {
  const _FaqItem({required this.question, required this.answer});
  final String question;
  final String answer;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(question, style: AppTextStyles.bodyBold()),
        const SizedBox(height: AppDimens.space1),
        Text(answer, style: AppTextStyles.secondary()),
      ],
    );
  }
}
