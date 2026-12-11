import 'package:flutter/material.dart';
import '../models/points.dart';
import '../repositories/points_repository.dart';
import '../services/backend_error.dart';
import '../services/in_app_payment.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';
import 'screen_kit.dart';

/// v3.9 §5 step 2 — the top-up sheet for any "not enough Points" moment.
/// It sits over the current screen, so closing it returns the member to
/// where they were (a chat keeps its typed message). Returns the paid
/// check, or null if they closed it or it's still confirming.
Future<PaymentCheck?> showTopUpSheet(
  BuildContext context, {
  required int cost,
  required String what,
}) {
  return showModalBottomSheet<PaymentCheck>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    backgroundColor: AppColors.ink,
    shape: const RoundedRectangleBorder(),
    builder: (_) => _TopUpSheet(cost: cost, what: what),
  );
}

class _TopUpSheet extends StatefulWidget {
  const _TopUpSheet({required this.cost, required this.what});
  final int cost;
  final String what;

  @override
  State<_TopUpSheet> createState() => _TopUpSheetState();
}

class _TopUpSheetState extends State<_TopUpSheet> {
  final _repository = PointsRepository();
  PointsWallet? _wallet;
  PointsBundle? _selected;
  String _currency = 'NGN';
  bool _loading = true;
  PayPhase? _phase;
  bool _starting = false;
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

  int get _gap => ((widget.cost) - (_wallet?.total ?? 0)).clamp(0, 1 << 30);

  /// The smallest bundle that covers the gap on its own.
  PointsBundle? _preselect(PointsWallet w) {
    final gap = (widget.cost - w.total).clamp(0, 1 << 30);
    final sorted = [...w.bundles]..sort((a, b) => a.points.compareTo(b.points));
    for (final b in sorted) {
      if (b.points >= gap) return b;
    }
    return sorted.isEmpty ? null : sorted.last;
  }

  /// v4.1: paid inside the app — card sheet, or Paystack's page for
  /// "Pay another way" — while this sheet stays open underneath.
  Future<void> _buy() async {
    final bundle = _selected;
    if (bundle == null || _busy) return;
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      final start = await _repository.startCheckout(bundle, _currency);
      if (!mounted) return;
      setState(() => _starting = false);
      final check = await payInApp(
        context,
        start: start,
        kind: 'points',
        onPhase: (p) {
          if (mounted) setState(() => _phase = p);
        },
      );
      if (!mounted) return;
      if (check.paid) {
        Navigator.of(context).pop(check);
      } else if (check.failed) {
        setState(() => _error = paymentFailedMessage);
      } else if (!check.cancelled) {
        final messenger = ScaffoldMessenger.of(context);
        Navigator.of(context).pop();
        messenger.showSnackBar(const SnackBar(content: Text(stillConfirmingMessage)));
      }
    } catch (error) {
      if (mounted) setState(() => _error = BackendError.messageFor(error));
    } finally {
      if (mounted) {
        setState(() {
          _starting = false;
          _phase = null;
        });
      }
    }
  }

  bool get _busy => _starting || _phase != null;

  @override
  Widget build(BuildContext context) {
    final w = _wallet;
    final gap = _gap;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppDimens.pageMargin,
          AppDimens.space4,
          AppDimens.pageMargin,
          AppDimens.space4 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: _loading
            ? const SizedBox(height: 160, child: Center(child: CircularProgressIndicator(color: AppColors.lime)))
            : w == null
                ? SizedBox(
                    height: 160,
                    child: Center(child: Text(_error ?? "Couldn't load the bundles.", style: AppTextStyles.secondary())),
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              gap > 0 ? 'You need $gap more Points' : 'Top up your Points',
                              style: AppTextStyles.displayMedium(),
                            ),
                          ),
                          IconButton(
                            onPressed: _busy ? null : () => Navigator.of(context).pop(),
                            icon: const Icon(Icons.close, color: AppColors.cream),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'You have ${formatCount(w.total)} Points. ${widget.what} is ${widget.cost}.',
                        style: AppTextStyles.body(color: AppColors.muted),
                      ),
                      const SizedBox(height: AppDimens.space4),
                      CurrencySwitch(
                        value: _currency,
                        onChanged: _busy ? null : (c) => setState(() => _currency = c),
                      ),
                      const SizedBox(height: AppDimens.space3),
                      ConstrainedBox(
                        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.45),
                        child: SingleChildScrollView(
                          child: Column(
                            children: [
                              for (final b in w.bundles)
                                if (b.minorFor(_currency) != null)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: AppDimens.space2),
                                    child: BundleTile(
                                      bundle: b,
                                      currency: _currency,
                                      selected: b.id == _selected?.id,
                                      notEnough: b.points < gap,
                                      onTap: _busy ? null : () => setState(() => _selected = b),
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: AppDimens.space2),
                        Text(_error!, style: AppTextStyles.body(color: AppColors.alert)),
                      ],
                      const SizedBox(height: AppDimens.space3),
                      BigPrimaryButton(
                        label: _phase == PayPhase.confirming
                            ? 'Confirming your payment…'
                            : _selected == null
                                ? 'Choose a bundle'
                                : 'Buy ${formatCount(_selected!.points)} Points · ${formatMoney(_selected!.minorFor(_currency) ?? 0, _currency)}',
                        busy: _busy,
                        onPressed: _selected == null ? null : _buy,
                      ),
                      const SizedBox(height: AppDimens.space2),
                      Center(child: Text('Pay by card, transfer or USSD without leaving the app. Points never expire.', style: AppTextStyles.secondary(), textAlign: TextAlign.center)),
                    ],
                  ),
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
