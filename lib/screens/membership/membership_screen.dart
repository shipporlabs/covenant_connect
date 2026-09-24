import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/membership_plan.dart';
import '../../repositories/membership_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';

/// Checkout flow is now wired against the **confirmed** v3 mobile API:
/// `POST /api/public/mobile/checkout` returns a Paystack URL, which this
/// screen opens in an in-app browser tab; `GET
/// /api/public/mobile/checkout-status` is then polled every 3 seconds
/// for up to 60 seconds once the member returns to the app (detected via
/// [WidgetsBindingObserver] resume, since there's no webview-close
/// callback without embedding a real webview) — matching the guide's own
/// polling instructions. The plan/tier is never granted client-side; a
/// `paid`/`active` status from the poll is only a signal to refetch the
/// profile and plans.
class MembershipScreen extends StatefulWidget {
  const MembershipScreen({super.key});

  @override
  State<MembershipScreen> createState() => _MembershipScreenState();
}

class _MembershipScreenState extends State<MembershipScreen> with WidgetsBindingObserver {
  final _repository = MembershipRepository();
  List<MembershipPlan> _plans = [];
  bool _loading = true;
  bool _upgrading = false;
  bool _annual = false;

  bool _awaitingReturn = false;
  bool _confirming = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _awaitingReturn) {
      _awaitingReturn = false;
      _pollCheckoutStatus();
    }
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

  Future<void> _openCheckout(Future<String> Function() startCheckout) async {
    setState(() => _upgrading = true);
    try {
      final url = await startCheckout();
      final opened = await launchUrl(Uri.parse(url), mode: LaunchMode.inAppBrowserView);
      if (!opened) throw StateError('Could not open the checkout page.');
      // The webview has no close callback we can hook without embedding
      // a full webview package — the confirmed signal instead is the
      // member returning to this app, which we pick up in
      // didChangeAppLifecycleState and turn into the documented
      // 3s/60s status poll.
      _awaitingReturn = true;
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _upgrading = false);
    }
  }

  Future<void> _upgrade(String tier) => _openCheckout(() => _repository.startCheckout(tier: tier, interval: _annual ? 'annual' : 'monthly'));

  Future<void> _buyGoldPass() => _openCheckout(_repository.startGoldPassCheckout);

  Future<void> _buyPoints(String bundle) => _openCheckout(() => _repository.startPointsCheckout(bundle: bundle));

  /// Polls `checkout-status` every 3 seconds for up to 60 seconds (20
  /// attempts) — exactly the guide's documented window. Stops early once
  /// [CheckoutStatus.isSettled], then reloads plans so the "current
  /// plan" badge reflects whatever the webhook actually granted.
  Future<void> _pollCheckoutStatus() async {
    if (!mounted) return;
    setState(() => _confirming = true);
    try {
      for (var attempt = 0; attempt < 20; attempt++) {
        if (!mounted) return;
        final status = await _repository.checkoutStatus();
        if (status.isSettled) {
          if (mounted) {
            final paid = status.latestMemberships.isNotEmpty && status.latestMemberships.first['status'] == 'active' ||
                status.latestPoints.isNotEmpty && status.latestPoints.first['status'] == 'paid';
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(paid ? 'Payment confirmed!' : 'Checkout finished — check your billing status.')),
            );
          }
          await _load();
          return;
        }
        await Future.delayed(const Duration(seconds: 3));
      }
      // Timed out without a settled status — payment may still confirm
      // later via the webhook; say so rather than implying it failed.
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Still waiting for confirmation — this can take a minute. Pull to refresh shortly.")),
        );
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  Future<void> _openBuyPointsSheet() async {
    // The guide confirms the request shape (`bundle` is a free-text
    // identifier, e.g. `"240"`) but not the set of bundles actually on
    // sale — these four are a placeholder guess for the picker until the
    // team confirms the real list.
    const bundles = ['60', '150', '240', '500'];
    final chosen = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.ink,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppDimens.space4),
              child: Text('Buy Covenant Points', style: AppTextStyles.bodyBold()),
            ),
            for (final bundle in bundles)
              ListTile(
                title: Text('$bundle Points', style: AppTextStyles.body()),
                trailing: const Icon(Icons.chevron_right, color: AppColors.lime),
                onTap: () => context.pop(bundle),
              ),
            const SizedBox(height: AppDimens.space3),
          ],
        ),
      ),
    );
    if (chosen != null) await _buyPoints(chosen);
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
