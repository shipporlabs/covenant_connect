import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/membership.dart';
import '../../models/spark.dart' show formatSparkMoney;
import '../../repositories/home_repository.dart';
import '../../repositories/membership_repository.dart';
import '../../repositories/payments_repository.dart';
import '../../services/backend_error.dart';
import '../../services/in_app_payment.dart';
import '../../services/pending_payment_store.dart';
import '../../services/pending_payment_watcher.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/screen_kit.dart';
import '../../widgets/top_up_sheet.dart' show CurrencySwitch;
import '../payments/secure_payment_screen.dart';

/// Membership — mobile API v4.2. One call (`GET /membership`) for the
/// current plan, plans and prices, the 7-day Gold pass, team invoices and
/// recent receipts. Paying is the in-app flow from v4.1 (screens 80–86).
/// The plan is never granted by the app: after a confirmed payment it
/// reloads `GET /membership` and `GET /home`.
class MembershipScreen extends StatefulWidget {
  const MembershipScreen({super.key});

  @override
  State<MembershipScreen> createState() => _MembershipScreenState();
}

class _MembershipScreenState extends State<MembershipScreen> {
  final _repository = MembershipRepository();
  MembershipOverview? _data;
  String? _error;
  bool _annual = false;
  late String _currency = _deviceCurrency();
  bool _busy = false;
  String? _checkingRequestId;
  bool _showCompare = false;

  /// §2.3 — suggest ₦ in Nigeria and $ elsewhere; the member can switch.
  static String _deviceCurrency() {
    final country = WidgetsBinding.instance.platformDispatcher.locale.countryCode;
    return country == null || country.toUpperCase() == 'NG' ? 'NGN' : 'USD';
  }

  @override
  void initState() {
    super.initState();
    PendingPaymentWatcher.check().whenComplete(_load);
  }

  Future<void> _load() async {
    try {
      final d = await _repository.overview();
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
        final codes = d.currencies.map((c) => c.code).toList();
        if (codes.isNotEmpty && !codes.contains(_currency)) _currency = codes.first;
      });
    } catch (error) {
      if (mounted) setState(() => _error = BackendError.messageFor(error));
    }
  }

  void _say(String m, {SnackBarAction? action}) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m), action: action));

  // ── Paying ──────────────────────────────────────────────────────────

  Future<void> _buy({required String tier, required String interval, required String title, String? priceLabel}) async {
    final d = _data;
    if (d == null || _busy) return;
    final m = d.membership;

    // §6.2 / §6.4: the new period starts today; an older card renewal stops.
    String? note;
    if (interval != 'week' && m.isPaid && !m.weekPassActive) {
      final changing = m.tier != tier || m.subscription?.interval != interval;
      if (changing) {
        note = 'Your new plan starts today. Time left on your ${m.tierName} plan is not added on'
            '${m.autoRenew ? ', and its renewal stops so you are not charged twice' : ''}.';
      } else {
        note = 'This starts a new period today. Time left on your current period is not added on.';
      }
    } else if (interval == 'week' && m.isPaid) {
      note = 'Your ${m.tierName} plan carries on underneath and comes back when the pass ends.';
    }

    setState(() => _busy = true);
    try {
      final start = interval == 'week'
          ? await _repository.startGoldPassCheckout(currency: _currency)
          : await _repository.startCheckout(tier: tier, interval: interval, currency: _currency);
      if (!mounted) return;
      final plan = start.raw['plan'];
      String? amount = priceLabel;
      if (plan is Map && plan['amount_minor'] is num) {
        amount = formatSparkMoney((plan['amount_minor'] as num).toInt(), (plan['currency'] ?? _currency).toString());
      }
      final check = await payInApp(
        context,
        start: start,
        kind: 'membership',
        summary: PaySummary(
          title: title,
          subtitle: switch (interval) {
            'week' => 'Full Gold for 7 days · no renewal',
            'annual' => 'Yearly · 2 months free',
            _ => 'Monthly',
          },
          amountLabel: amount,
          note: note,
        ),
      );
      if (!mounted) return;
      if (check.paid) {
        HomeRepository.clearCache();
        await _load();
      }
    } on MembershipCheckoutException catch (e) {
      if (!mounted) return;
      switch (e.code) {
        case 'week_pass_used':
          _say(e.message);
          await _load();
        case 'no_profile':
          _say(e.message, action: SnackBarAction(label: 'Profile', onPressed: () => context.push('/profile/settings/edit')));
        default:
          _say(e.message);
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stopRenewal() async {
    final m = _data?.membership;
    if (m == null) return;
    final until = m.expiresAt == null ? 'the end of this period' : watLongDate(m.expiresAt!);
    final yes = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: AppColors.ink,
        shape: const RoundedRectangleBorder(),
        title: Text('Stop automatic renewal?', style: AppTextStyles.heading()),
        content: Text("You keep ${m.tierName} until $until and won't be charged again.",
            style: AppTextStyles.body(color: AppColors.muted)),
        actions: [
          TextButton(onPressed: () => Navigator.of(d).pop(false), child: Text('Keep renewing', style: AppTextStyles.secondary())),
          TextButton(
            onPressed: () => Navigator.of(d).pop(true),
            child: Text('Stop renewal', style: AppTextStyles.bodyBold(color: AppColors.lime)),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final accessUntil = await _repository.stopRenewal();
      if (!mounted) return;
      _say(accessUntil == null
          ? "Automatic renewal is off. You won't be charged again."
          : "Automatic renewal is off. You keep ${m.tierName} until ${watLongDate(accessUntil)}.");
      await _load();
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// §8 — a team invoice: Paystack's page in the app (no card sheet), then
  /// `checkout-status` for 30 s, then `check_request` once.
  Future<void> _payRequest(MembershipRequest r) async {
    if (_checkingRequestId != null) return;
    await PendingPaymentStore.save(r.reference, 'membership');
    if (!mounted) return;
    await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(fullscreenDialog: true, builder: (_) => SecurePaymentScreen(url: r.payUrl, returnUrl: r.returnUrl)),
    );
    if (!mounted) return;
    setState(() => _checkingRequestId = r.id);
    PendingPaymentWatcher.activeFlows++;
    var paid = false;
    try {
      final payments = PaymentsRepository();
      final started = DateTime.now();
      while (DateTime.now().difference(started) < const Duration(seconds: 30)) {
        try {
          final c = await payments.check(r.reference);
          if (c.paid) {
            paid = true;
            break;
          }
          if (c.failed) break;
        } catch (_) {}
        await Future<void>.delayed(const Duration(seconds: 3));
      }
      if (!paid) {
        try {
          paid = await _repository.checkRequest(r.id);
        } catch (_) {}
      }
      if (paid) await PendingPaymentStore.clear(r.reference);
    } finally {
      PendingPaymentWatcher.activeFlows--;
    }
    if (!mounted) return;
    setState(() => _checkingRequestId = null);
    if (paid) {
      HomeRepository.clearCache();
      _say('Payment confirmed — ${r.tierName} for ${r.months} ${r.months == 1 ? 'month' : 'months'} is active.');
      await _load();
    } else {
      _say(stillConfirmingMessage);
    }
  }

  Future<void> _openReceipt(MembershipReceipt r) async {
    // §9: pdf_url lasts an hour and can be null for a few seconds — fetch
    // a fresh one each time, retrying briefly.
    _say('Preparing your receipt…');
    for (var i = 0; i < 5; i++) {
      try {
        final fresh = await _repository.receipt(r.id);
        final url = fresh?.pdfUrl;
        if (url != null) {
          if (mounted) ScaffoldMessenger.of(context).hideCurrentSnackBar();
          await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
          return;
        }
      } catch (_) {}
      await Future<void>.delayed(const Duration(seconds: 3));
    }
    if (mounted) _say('Your receipt is still being prepared. Please try again in a moment.');
  }

  // ── Layout ──────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Column(
          children: [
            TitleBar(title: 'Membership', onBack: () => context.pop()),
            Expanded(
              child: d == null
                  ? Center(
                      child: _error == null
                          ? const CircularProgressIndicator(color: AppColors.lime)
                          : TextButton(
                              onPressed: _load,
                              child: Text('$_error\nTap to retry.',
                                  textAlign: TextAlign.center, style: AppTextStyles.secondary(color: AppColors.lime)),
                            ),
                    )
                  : RefreshIndicator(color: AppColors.lime, onRefresh: _load, child: _body(d)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(MembershipOverview d) {
    final m = d.membership;
    final interval = _annual ? 'annual' : 'monthly';
    final pass = d.weekPass;
    final passPrice = pass.prices[_currency];
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space2, AppDimens.pageMargin, AppDimens.space8),
      children: [
        _CurrentPlanCard(
          membership: m,
          busy: _busy,
          onStopRenewal: _stopRenewal,
          onRenew: m.subscription == null
              ? null
              : () => _buy(
                    tier: m.subscription!.tier,
                    interval: m.subscription!.interval == 'week' ? 'monthly' : m.subscription!.interval,
                    title: '${m.subscription!.tierName} membership',
                  ),
        ),
        for (final r in d.requests) ...[
          const SizedBox(height: AppDimens.space3),
          _RequestBanner(
            request: r,
            checking: _checkingRequestId == r.id,
            onPay: () => _payRequest(r),
          ),
        ],
        const SizedBox(height: AppDimens.space6),
        Text('CHOOSE YOUR PLAN', style: AppTextStyles.label(color: AppColors.lime)),
        const SizedBox(height: AppDimens.space3),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            SquareChip(label: 'Monthly', selected: !_annual, onTap: () => setState(() => _annual = false)),
            SquareChip(label: 'Annual · 2 months free', selected: _annual, onTap: () => setState(() => _annual = true)),
          ],
        ),
        const SizedBox(height: AppDimens.space3),
        CurrencySwitch(value: _currency, onChanged: _busy ? null : (c) => setState(() => _currency = c)),
        const SizedBox(height: AppDimens.space4),
        for (final p in d.plans) ...[
          _PlanCard(
            plan: p,
            interval: interval,
            currency: _currency,
            busy: _busy,
            onChoose: () => _buy(
              tier: p.id,
              interval: interval,
              title: '${p.name} membership',
              priceLabel: p.price(interval, _currency)?.display,
            ),
          ),
          const SizedBox(height: AppDimens.space3),
        ],
        if (pass.available && passPrice != null) ...[
          const SizedBox(height: AppDimens.space2),
          GestureDetector(
            onTap: _busy
                ? null
                : () => _buy(tier: 'gold', interval: 'week', title: '7-day Gold pass', priceLabel: passPrice.display),
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
              decoration: BoxDecoration(color: kTintFill, border: Border.all(color: kTintBorder)),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('ONE-OFF · NO RENEWAL', style: AppTextStyles.label(color: AppColors.lime)),
                        const SizedBox(height: 4),
                        Text('7-day Gold pass', style: AppTextStyles.heading()),
                        const SizedBox(height: 2),
                        Text('Full Gold for ${pass.days} days. One per member.', style: AppTextStyles.secondary()),
                      ],
                    ),
                  ),
                  Text('${passPrice.display} once', style: AppTextStyles.heading(color: AppColors.lime)),
                  const Icon(Icons.chevron_right, color: AppColors.lime),
                ],
              ),
            ),
          ),
        ],
        if (d.comparisonRows.isNotEmpty) ...[
          const SizedBox(height: AppDimens.space5),
          GestureDetector(
            onTap: () => setState(() => _showCompare = !_showCompare),
            child: Row(
              children: [
                Expanded(child: Text('Compare plans', style: AppTextStyles.heading())),
                Icon(_showCompare ? Icons.expand_less : Icons.expand_more, color: AppColors.lime),
              ],
            ),
          ),
          if (_showCompare) ...[
            const SizedBox(height: AppDimens.space3),
            _CompareTable(columns: d.comparisonColumns, rows: d.comparisonRows),
          ],
        ],
        if (d.receipts.isNotEmpty) ...[
          const SizedBox(height: AppDimens.space6),
          Row(
            children: [
              const Expanded(child: SectionLabel('Recent receipts')),
              GestureDetector(
                onTap: () => context.push('/profile/settings/receipts'),
                child: Text('See all', style: AppTextStyles.bodyBold(color: AppColors.lime)),
              ),
            ],
          ),
          const SizedBox(height: AppDimens.space2),
          for (final r in d.receipts)
            InkWell(
              onTap: () => _openReceipt(r),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.cream.withOpacity(0.12)))),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r.title, style: AppTextStyles.body()),
                          Text(
                            [if (r.invoiceNumber != null) r.invoiceNumber!, if (r.issuedAt != null) watLongDate(r.issuedAt!)].join(' · '),
                            style: AppTextStyles.secondary(),
                          ),
                        ],
                      ),
                    ),
                    if (r.amountMinor != null && r.currency != null)
                      Text(formatSparkMoney(r.amountMinor!, r.currency!), style: AppTextStyles.bodyBold()),
                    const SizedBox(width: 6),
                    const Icon(Icons.picture_as_pdf_outlined, color: AppColors.muted, size: 20),
                  ],
                ),
              ),
            ),
        ],
        const SizedBox(height: AppDimens.space5),
        Text(
          'Card payments renew automatically; bank transfer and USSD give one period that ends. '
          'You can stop renewal any time and keep your plan until the end of the period.',
          style: AppTextStyles.secondary(),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _CurrentPlanCard extends StatelessWidget {
  const _CurrentPlanCard({required this.membership, required this.busy, required this.onStopRenewal, this.onRenew});
  final MembershipStatus membership;
  final bool busy;
  final VoidCallback onStopRenewal;
  final VoidCallback? onRenew;

  @override
  Widget build(BuildContext context) {
    final m = membership;
    final warn = m.state == 'past_due';
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      decoration: BoxDecoration(
        color: kTintFill,
        border: Border.all(color: warn ? AppColors.alert : kTintBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('YOUR PLAN', style: AppTextStyles.label(color: AppColors.lime)),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: Text(m.tierName, style: AppTextStyles.displayLarge())),
              if (m.weekPassActive)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: AppColors.lime)),
                  child: Text('7-day pass', style: AppTextStyles.secondary(color: AppColors.lime)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            m.stateLabel ?? (m.isFree ? 'Free plan' : 'Active'),
            style: AppTextStyles.body(color: warn ? AppColors.alert : AppColors.cream.withOpacity(0.85)),
          ),
          if (m.monthlyPoints > 0) ...[
            const SizedBox(height: 4),
            Text('${m.monthlyPoints} Covenant Points refreshed monthly', style: AppTextStyles.secondary()),
          ],
          if (m.state == 'renewing' && m.canStopRenewal) ...[
            const SizedBox(height: AppDimens.space4),
            BigSecondaryButton(label: 'Stop automatic renewal', onPressed: busy ? null : onStopRenewal),
          ],
          if ((m.state == 'ending' && !m.weekPassActive) || m.state == 'past_due') ...[
            if (onRenew != null) ...[
              const SizedBox(height: AppDimens.space4),
              BigPrimaryButton(label: warn ? 'Pay again' : 'Renew', busy: busy, onPressed: onRenew),
            ],
          ],
        ],
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.plan, required this.interval, required this.currency, required this.busy, required this.onChoose});
  final PlanOption plan;
  final String interval;
  final String currency;
  final bool busy;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) {
    final p = plan;
    final price = p.price(interval, currency);
    final perMonth = interval == 'annual' && price != null ? 'a year' : 'a month';
    final String? button = switch (p.change) {
      'current' => null,
      'downgrade' => 'Switch to ${p.name}',
      _ => 'Upgrade to ${p.name}',
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(
        color: p.highlight ? kTintFill : kFieldFill,
        border: Border.all(color: p.isCurrent ? AppColors.lime : (p.highlight ? kTintBorder : AppColors.cream.withOpacity(0.15))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(p.name, style: AppTextStyles.displayMedium()),
                        if (p.badge != null) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            color: AppColors.lime,
                            child: Text(p.badge!, style: AppTextStyles.secondary(color: AppColors.ink).copyWith(fontSize: 11)),
                          ),
                        ],
                      ],
                    ),
                    if (p.tagline != null) Text(p.tagline!, style: AppTextStyles.secondary()),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(price?.display ?? (p.purchasable ? '—' : 'Free'), style: AppTextStyles.heading(color: AppColors.lime)),
                  if (price != null) Text(perMonth, style: AppTextStyles.secondary()),
                ],
              ),
            ],
          ),
          if (p.perks.isNotEmpty) ...[
            const SizedBox(height: AppDimens.space3),
            for (final perk in p.perks)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(padding: EdgeInsets.only(top: 3), child: Icon(Icons.check, size: 16, color: AppColors.lime)),
                    const SizedBox(width: 8),
                    Expanded(child: Text(perk, style: AppTextStyles.body(color: AppColors.cream.withOpacity(0.85)))),
                  ],
                ),
              ),
          ],
          const SizedBox(height: AppDimens.space3),
          if (p.isCurrent)
            Text('Your plan', style: AppTextStyles.bodyBold(color: AppColors.lime))
          else if (p.purchasable && price != null && button != null)
            BigPrimaryButton(label: button, busy: busy, onPressed: onChoose),
        ],
      ),
    );
  }
}

class _RequestBanner extends StatelessWidget {
  const _RequestBanner({required this.request, required this.checking, required this.onPay});
  final MembershipRequest request;
  final bool checking;
  final VoidCallback onPay;

  @override
  Widget build(BuildContext context) {
    final r = request;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      decoration: BoxDecoration(color: kFieldFill, border: Border.all(color: AppColors.lime)),
      child: Row(
        children: [
          const Icon(Icons.receipt_long_outlined, color: AppColors.lime),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Invoice from Covenant Connect: ${r.tierName} for ${r.months} ${r.months == 1 ? 'month' : 'months'}, '
              '${formatSparkMoney(r.amountMinor, r.currency)}',
              style: AppTextStyles.body(),
            ),
          ),
          const SizedBox(width: 8),
          checking
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.lime))
              : TextButton(
                  onPressed: onPay,
                  child: Text('Pay', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                ),
        ],
      ),
    );
  }
}

class _CompareTable extends StatelessWidget {
  const _CompareTable({required this.columns, required this.rows});
  final List<String> columns;
  final List<ComparisonRow> rows;

  @override
  Widget build(BuildContext context) {
    TableRow row(String label, List<String> values, {bool head = false}) => TableRow(
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.cream.withOpacity(0.1)))),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(label, style: head ? AppTextStyles.label(color: AppColors.muted) : AppTextStyles.secondary(color: AppColors.cream)),
            ),
            for (var i = 0; i < columns.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                child: Text(
                  i < values.length ? values[i] : '',
                  textAlign: TextAlign.center,
                  style: head ? AppTextStyles.label(color: AppColors.lime) : AppTextStyles.secondary(),
                ),
              ),
          ],
        );
    return Table(
      columnWidths: const {0: FlexColumnWidth(1.6)},
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        row('', columns, head: true),
        for (final r in rows) row(r.label, r.values),
      ],
    );
  }
}
