import 'package:flutter/material.dart';
import '../models/points.dart';
import '../repositories/points_repository.dart';
import '../services/backend_error.dart';
import '../services/in_app_payment.dart';
import '../services/paystack_sheet.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';
import 'screen_kit.dart';

/// Screen 87 — the top-up sheet for any "not enough Points" moment
/// (v3.9 §5, paid in the app per v4.1). It sits over the current screen,
/// so closing it returns the member to where they were (a chat keeps its
/// typed message). The smallest bundle that covers the gap is suggested;
/// "See all bundles" opens the rest. Pay with card / Pay another way go
/// straight to the card sheet (81) or Paystack's page (82), then
/// Confirming (83). Once paid the sheet closes with the check so the
/// caller can ask again (88) — nothing is ever spent automatically.
Future<PaymentCheck?> showTopUpSheet(
  BuildContext context, {
  required int cost,
  required String what,
  String? body,
  String? footnote,
}) {
  return showModalBottomSheet<PaymentCheck>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    backgroundColor: const Color(0xFF111210),
    shape: const RoundedRectangleBorder(),
    builder: (_) => _TopUpSheet(cost: cost, what: what, body: body, footnote: footnote),
  );
}

class _TopUpSheet extends StatefulWidget {
  const _TopUpSheet({required this.cost, required this.what, this.body, this.footnote});
  final int cost;
  final String what;
  final String? body;
  final String? footnote;

  @override
  State<_TopUpSheet> createState() => _TopUpSheetState();
}

class _TopUpSheetState extends State<_TopUpSheet> {
  final _repository = PointsRepository();
  PointsWallet? _wallet;
  PointsBundle? _selected;
  String _currency = 'NGN';
  bool _loading = true;
  bool _busy = false;
  bool _showAll = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final w = await _repository.load(limit: 1);
      if (!mounted) return;
      setState(() {
        _wallet = w;
        _selected = _preselect(w);
      });
    } catch (error) {
      if (mounted) setState(() => _error = BackendError.messageFor(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int get _gap => (widget.cost - (_wallet?.total ?? 0)).clamp(0, 1 << 30);

  /// The smallest bundle that covers the gap on its own.
  PointsBundle? _preselect(PointsWallet w) {
    final gap = (widget.cost - w.total).clamp(0, 1 << 30);
    final sorted = [...w.bundles]..sort((a, b) => a.points.compareTo(b.points));
    for (final b in sorted) {
      if (b.points >= gap) return b;
    }
    return sorted.isEmpty ? null : sorted.last;
  }

  Future<void> _buy(PayMethod method) async {
    final bundle = _selected;
    if (bundle == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final start = await _repository.startCheckout(bundle, _currency);
      if (!mounted) return;
      final check = await payInApp(
        context,
        start: start,
        kind: 'points',
        initialMethod: method,
        showSuccess: false,
        summary: PaySummary(
          title: '${bundleName(bundle.id)} bundle',
          subtitle: '${formatCount(bundle.points)} Points',
          amountLabel: formatMoney(bundle.minorFor(_currency) ?? 0, _currency),
        ),
      );
      if (!mounted) return;
      if (check.paid) {
        Navigator.of(context).pop(check);
      } else if (check.failed) {
        setState(() => _error = paymentFailedMessage);
      } else if (check.status == 'pending') {
        Navigator.of(context).pop();
      }
    } catch (error) {
      if (mounted) setState(() => _error = BackendError.messageFor(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = _wallet;
    final gap = _gap;
    final selected = _selected;
    final cardOk = PaystackSheet.isAvailable;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppDimens.pageMargin,
          AppDimens.space3,
          AppDimens.pageMargin,
          AppDimens.space4 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: _loading
            ? const SizedBox(height: 180, child: Center(child: CircularProgressIndicator(color: AppColors.lime)))
            : w == null
                ? SizedBox(
                    height: 180,
                    child: Center(child: Text(_error ?? "Couldn't load the bundles.", style: AppTextStyles.secondary())),
                  )
                : SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Container(
                            width: 60,
                            height: 4,
                            decoration: BoxDecoration(color: AppColors.cream.withOpacity(0.3), borderRadius: BorderRadius.circular(2)),
                          ),
                        ),
                        const SizedBox(height: AppDimens.space5),
                        Text(gap > 0 ? 'You need $gap more Points' : 'Top up your Points', style: AppTextStyles.displayLarge()),
                        const SizedBox(height: AppDimens.space3),
                        Text(
                          widget.body ??
                              '${widget.what} costs ${widget.cost} Covenant Points. You have ${formatCount(w.total)}. '
                                  "Top up now and you'll come straight back here.",
                          style: AppTextStyles.body(color: AppColors.cream.withOpacity(0.85)).copyWith(height: 1.5),
                        ),
                        const SizedBox(height: AppDimens.space5),
                        if (!_showAll && selected != null)
                          _Suggested(bundle: selected, currency: _currency)
                        else ...[
                          CurrencySwitch(value: _currency, onChanged: _busy ? null : (c) => setState(() => _currency = c)),
                          const SizedBox(height: AppDimens.space3),
                          for (final b in w.bundles)
                            if (b.minorFor(_currency) != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: AppDimens.space2),
                                child: BundleTile(
                                  bundle: b,
                                  currency: _currency,
                                  selected: b.id == selected?.id,
                                  notEnough: b.points < gap,
                                  onTap: _busy ? null : () => setState(() => _selected = b),
                                ),
                              ),
                        ],
                        if (!_showAll)
                          Center(
                            child: TextButton(
                              onPressed: () => setState(() => _showAll = true),
                              child: Text(
                                'See all bundles',
                                style: AppTextStyles.bodyBold(color: AppColors.lime).copyWith(
                                  decoration: TextDecoration.underline,
                                  decorationColor: AppColors.lime,
                                ),
                              ),
                            ),
                          ),
                        if (_error != null) ...[
                          const SizedBox(height: AppDimens.space2),
                          Text(_error!, style: AppTextStyles.body(color: AppColors.alert)),
                        ],
                        const SizedBox(height: AppDimens.space4),
                        if (cardOk) ...[
                          BigPrimaryButton(
                            label: 'PAY WITH CARD',
                            busy: _busy,
                            onPressed: selected == null ? null : () => _buy(PayMethod.card),
                          ),
                          const SizedBox(height: AppDimens.space3),
                          _OutlineLime(label: 'PAY ANOTHER WAY', onPressed: _busy || selected == null ? null : () => _buy(PayMethod.other)),
                        ] else
                          BigPrimaryButton(
                            label: 'PAY NOW',
                            busy: _busy,
                            onPressed: selected == null ? null : () => _buy(PayMethod.other),
                          ),
                        if (widget.footnote != null) ...[
                          const SizedBox(height: AppDimens.space4),
                          Center(child: Text(widget.footnote!, style: AppTextStyles.secondary(), textAlign: TextAlign.center)),
                        ],
                      ],
                    ),
                  ),
      ),
    );
  }
}

class _Suggested extends StatelessWidget {
  const _Suggested({required this.bundle, required this.currency});
  final PointsBundle bundle;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final price = bundle.minorFor(currency);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(color: kTintFill, border: Border.all(color: kTintBorder)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('SUGGESTED', style: AppTextStyles.label(color: AppColors.lime)),
                const SizedBox(height: 6),
                Text('${bundleName(bundle.id)} · ${formatCount(bundle.points)} Points', style: AppTextStyles.heading()),
              ],
            ),
          ),
          if (price != null) Text(formatMoney(price, currency), style: AppTextStyles.displayMedium().copyWith(color: AppColors.lime)),
        ],
      ),
    );
  }
}

class _OutlineLime extends StatelessWidget {
  const _OutlineLime({required this.label, required this.onPressed});
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(side: const BorderSide(color: AppColors.lime), shape: const RoundedRectangleBorder()),
        child: Text(label, style: AppTextStyles.bodyBold(color: AppColors.lime)),
      ),
    );
  }
}

/// Naira | US dollars.
class CurrencySwitch extends StatelessWidget {
  const CurrencySwitch({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      children: [
        SquareChip(label: 'Naira ₦', selected: value == 'NGN', onTap: () => onChanged?.call('NGN')),
        SquareChip(label: 'US dollars \$', selected: value == 'USD', onTap: () => onChanged?.call('USD')),
      ],
    );
  }
}

/// One bundle — used on Buy Points (57) and the top-up sheet.
class BundleTile extends StatelessWidget {
  const BundleTile({
    super.key,
    required this.bundle,
    required this.currency,
    required this.selected,
    required this.onTap,
    this.notEnough = false,
    this.large = false,
  });

  final PointsBundle bundle;
  final String currency;
  final bool selected;
  final bool notEnough;
  final bool large;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tag = notEnough ? 'Not enough on its own' : bundle.tagline;
    final price = bundle.minorFor(currency);
    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: notEnough && !selected ? 0.55 : 1,
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(horizontal: 20, vertical: large ? 22 : 16),
          decoration: BoxDecoration(
            color: selected ? kTintFill : kFieldFill,
            border: Border.all(color: selected ? kTintBorder : AppColors.cream.withOpacity(0.15)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${formatCount(bundle.points)} Points',
                      style: large ? AppTextStyles.displayMedium() : AppTextStyles.heading(),
                    ),
                    if (tag != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        tag,
                        style: AppTextStyles.body(
                          color: notEnough ? AppColors.muted : (bundle.best || selected ? AppColors.lime : AppColors.muted),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    price == null ? '—' : formatMoney(price, currency),
                    style: AppTextStyles.heading(color: selected ? AppColors.lime : AppColors.cream),
                  ),
                  const SizedBox(height: 4),
                  Text(selected ? 'Selected' : 'Select', style: AppTextStyles.body(color: AppColors.muted)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
