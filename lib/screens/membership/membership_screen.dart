import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../models/membership_plan.dart';
import '../../models/payment.dart';
import '../../repositories/home_repository.dart';
import '../../repositories/membership_repository.dart';
import '../../services/in_app_payment.dart';
import '../../services/pending_payment_watcher.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';

/// Membership plans. Paying happens inside the app (mobile API v4.1):
/// Paystack's card sheet, or Paystack's page in an in-app WebView for
/// "Pay another way", then `GET /checkout-status?reference=`. The plan is
/// never granted by the app — a paid check only triggers a refresh.
class MembershipScreen extends StatefulWidget {
  const MembershipScreen({super.key});

  @override
  State<MembershipScreen> createState() => _MembershipScreenState();
}

class _MembershipScreenState extends State<MembershipScreen> {
  final _repository = MembershipRepository();
  List<MembershipPlan> _plans = [];
  bool _loading = true;
  bool _upgrading = false;
  bool _annual = false;
  bool _confirming = false;

  @override
  void initState() {
    super.initState();
    PendingPaymentWatcher.check();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final plans = await _repository.fetchPlans(annual: _annual);
      if (mounted) setState(() => _plans = plans);
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _setAnnual(bool annual) async {
    if (_annual == annual) return;
    setState(() => _annual = annual);
    await _load();
  }

  Future<void> _openCheckout(Future<CheckoutStart> Function() startCheckout) async {
    setState(() => _upgrading = true);
    try {
      final start = await startCheckout();
      if (!mounted) return;
      final check = await payInApp(
        context,
        start: start,
        kind: 'membership',
        onPhase: (p) {
          if (mounted) setState(() => _confirming = p == PayPhase.confirming);
        },
      );
      if (!mounted) return;
      if (check.paid) {
        // v4.1 §7: refresh — membership_tier is now the new plan.
        HomeRepository.clearCache();
        await _load();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Payment confirmed — your membership is active.')),
          );
        }
      } else if (check.failed) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(paymentFailedMessage)));
      } else if (!check.cancelled) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(stillConfirmingMessage)));
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) {
        setState(() {
          _upgrading = false;
          _confirming = false;
        });
      }
    }
  }

  Future<void> _upgrade(String tier) => _openCheckout(() => _repository.startCheckout(tier: tier, interval: _annual ? 'annual' : 'monthly'));

  Future<void> _buyGoldPass() => _openCheckout(_repository.startGoldPassCheckout);

  /// v3.9: bundle ids are starter/regular/plus/max — the Buy Points
  /// screen reads them from the server.
  Future<void> _openBuyPointsSheet() async {
    await context.push('/profile/points/buy');
  }

  @override
  Widget build(BuildContext context) {
    final currentPlan = _plans.firstWhere(
      (p) => p.isCurrent,
      orElse: () => const MembershipPlan(name: 'Seeker', price: 'Free', features: ''),
    );
    final busy = _upgrading || _confirming;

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
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Membership', style: AppTextStyles.heading()),
                            Text('You are on ${currentPlan.name}', style: AppTextStyles.secondary()),
                          ],
                        ),
                      ],
                    ),
                    if (_confirming) ...[
                      const SizedBox(height: AppDimens.space2),
                      Row(
                        children: [
                          const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.lime),
                          ),
                          const SizedBox(width: AppDimens.space2),
                          Text('Confirming payment…', style: AppTextStyles.secondary(color: AppColors.lime)),
                        ],
                      ),
                    ],
                    const SizedBox(height: AppDimens.space2),
                    Text('Choose how you want to be introduced', style: AppTextStyles.secondary()),
                    const SizedBox(height: AppDimens.space4),
                    Row(
                      children: [
                        GestureDetector(
                          onTap: () => _setAnnual(false),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: AppDimens.space4, vertical: AppDimens.space2),
                            decoration: BoxDecoration(
                              color: !_annual ? AppColors.lime : AppColors.cardFillDark,
                              borderRadius: BorderRadius.circular(AppDimens.radiusPill),
                              border: !_annual ? null : Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                            ),
                            child: Text('Monthly', style: AppTextStyles.label(color: !_annual ? AppColors.ink : AppColors.cream)),
                          ),
                        ),
                        const SizedBox(width: AppDimens.space2),
                        GestureDetector(
                          onTap: () => _setAnnual(true),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: AppDimens.space4, vertical: AppDimens.space2),
                            decoration: BoxDecoration(
                              color: _annual ? AppColors.lime : AppColors.cardFillDark,
                              borderRadius: BorderRadius.circular(AppDimens.radiusPill),
                              border: _annual ? null : Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                            ),
                            child: Text('Annual · 2 months free', style: AppTextStyles.label(color: _annual ? AppColors.ink : AppColors.cream)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppDimens.space6),
                    for (final plan in _plans)
                      _PlanTile(plan: plan, busy: busy, onUpgrade: () => _upgrade(plan.name.toLowerCase())),
                    const SizedBox(height: AppDimens.space3),
                    AppCard(
                      onTap: busy ? null : _buyGoldPass,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('ONE-OFF · NO RENEWAL', style: AppTextStyles.label(color: AppColors.lime)),
                          const SizedBox(height: AppDimens.space2),
                          Text('7-Day Gold Pass', style: AppTextStyles.displaySmall().copyWith(fontSize: 15)),
                          const SizedBox(height: 2),
                          Text('Try verified-only matching for a week. Once per member.', style: AppTextStyles.secondary()),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppDimens.space3),
                    AppCard(
                      onTap: busy ? null : _openBuyPointsSheet,
                      child: Row(
                        children: [
                          const Icon(Icons.bolt, color: AppColors.lime, size: 20),
                          const SizedBox(width: AppDimens.space3),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Buy Covenant Points', style: AppTextStyles.bodyBold()),
                                Text('For extra connects, boosts and more', style: AppTextStyles.secondary()),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right, color: AppColors.lime, size: 18),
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
  const _PlanTile({required this.plan, required this.busy, required this.onUpgrade});
  final MembershipPlan plan;
  final bool busy;
  final VoidCallback onUpgrade;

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
                if (!plan.isCurrent) ...[
                  const SizedBox(height: AppDimens.space3),
                  PrimaryButton(label: busy ? '...' : 'Upgrade to ${plan.name}', onPressed: busy ? null : onUpgrade),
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
