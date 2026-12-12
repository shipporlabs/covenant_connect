import 'package:flutter/material.dart';
import '../../models/membership.dart' show tierLabel, watLongDate;
import '../../models/payment.dart';
import '../../models/points.dart' show formatCount, formatMoney;
import '../../repositories/payments_repository.dart';
import '../../services/paystack_sheet.dart';
import '../../services/pending_payment_store.dart';
import '../../services/pending_payment_watcher.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/screen_kit.dart';
import 'secure_payment_screen.dart';

enum PayMethod { card, other }

/// The summary card at the top of the Pay screen ("YOU'RE BUYING").
class PaySummary {
  const PaySummary({required this.title, this.subtitle, this.amountLabel, this.note});

  /// A line under the methods, e.g. "Your new plan starts today…".
  final String? note;

  /// "Regular bundle", "Gold · monthly", "Whole Before Two".
  final String title;

  /// "150 Covenant Points", "→ Tolu Adeyemi".
  final String? subtitle;

  /// "₦2,500".
  final String? amountLabel;

  String get line => [title, if (subtitle != null) subtitle!].join(' · ');
}

enum _Stage { choose, working, confirming, pending, failed, paid }

/// Screens 80 and 83–86 (mobile API v4.1). Pops with the last
/// [PaymentCheck].
class PaymentScreen extends StatefulWidget {
  const PaymentScreen({
    super.key,
    required this.start,
    required this.kind,
    required this.summary,
    this.initialMethod,
    this.showSuccess = true,
  });

  final CheckoutStart start;

  /// membership / points / spark.
  final String kind;
  final PaySummary summary;
  final PayMethod? initialMethod;
  final bool showSuccess;

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  final _repository = PaymentsRepository();
  _Stage _stage = _Stage.choose;
  PaymentCheck _last = const PaymentCheck(status: 'cancelled');
  bool _cardFailed = false;
  String? _note;

  bool get _cardAvailable =>
      widget.start.nativeSheet && (widget.start.accessCode ?? '').isNotEmpty && PaystackSheet.isAvailable;

  @override
  void initState() {
    super.initState();
    PendingPaymentWatcher.activeFlows++;
    PendingPaymentStore.save(widget.start.reference, widget.kind);
    final first = widget.initialMethod;
    if (first != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (first == PayMethod.card && _cardAvailable) {
          _payByCard();
        } else {
          _payAnotherWay();
        }
      });
    }
  }

  @override
  void dispose() {
    PendingPaymentWatcher.activeFlows--;
    super.dispose();
  }

  void _close() => Navigator.of(context).pop(_last);

  // ── Paying ────────────────────────────────────────────────────────────

  Future<void> _payByCard() async {
    setState(() {
      _stage = _Stage.working;
      _note = null;
    });
    final result = await PaystackSheet.launch(widget.start.accessCode!);
    if (!mounted) return;
    switch (result) {
      case SheetResult.success:
        await _confirm(long: false);
      case SheetResult.unavailable:
        // §3.2: the sheet can't open → Paystack's page, without asking.
        await _payAnotherWay();
      case SheetResult.cancelled:
        final once = await _checkOnce();
        if (!mounted) return;
        if (once != null && once.paid) {
          _settle(once);
        } else {
          setState(() => _stage = _Stage.choose);
        }
      case SheetResult.failed:
        final once = await _checkOnce();
        if (!mounted) return;
        if (once != null && once.paid) {
          _settle(once);
        } else {
          setState(() {
            _cardFailed = true;
            _stage = _Stage.failed;
          });
        }
    }
  }

  Future<void> _payAnotherWay() async {
    setState(() {
      _stage = _Stage.working;
      _note = null;
    });
    final reachedReturn = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => SecurePaymentScreen(url: widget.start.url, returnUrl: widget.start.returnUrl),
      ),
    );
    if (!mounted) return;
    if (reachedReturn == true) {
      await _confirm(long: true);
      return;
    }
    // Closed by the member — ask once, then back to the choices.
    setState(() => _stage = _Stage.confirming);
    final once = await _checkOnce();
    if (!mounted) return;
    if (once != null && once.settled) {
      _settle(once);
    } else {
      setState(() => _stage = _Stage.choose);
    }
  }

  Future<PaymentCheck?> _checkOnce() async {
    if (widget.start.reference.isEmpty) return null;
    try {
      final c = await _repository.check(widget.start.reference);
      _last = c;
      if (c.paid || c.failed) await PendingPaymentStore.clear(widget.start.reference);
      return c;
    } catch (_) {
      return null;
    }
  }

  /// §5: every 3 s for a minute; after Paystack's page ([long]) keep going
  /// every 5 s up to 3 minutes for bank transfers.
  Future<void> _confirm({required bool long, Duration? limit}) async {
    setState(() => _stage = _Stage.confirming);
    final started = DateTime.now();
    final until = limit ?? (long ? const Duration(minutes: 3) : const Duration(seconds: 60));
    while (mounted && DateTime.now().difference(started) < until) {
      final c = await _checkOnce();
      if (!mounted) return;
      if (c != null && c.settled) {
        _settle(c);
        return;
      }
      final elapsed = DateTime.now().difference(started);
      await Future<void>.delayed(elapsed < const Duration(seconds: 60) ? const Duration(seconds: 3) : const Duration(seconds: 5));
    }
    if (mounted) {
      _last = _last.paid ? _last : const PaymentCheck(status: 'pending');
      setState(() => _stage = _Stage.pending);
    }
  }

  void _settle(PaymentCheck c) {
    _last = c;
    if (c.paid) {
      if (!widget.showSuccess) {
        _close();
        return;
      }
      setState(() => _stage = _Stage.paid);
    } else if (c.failed) {
      setState(() {
        _cardFailed = false;
        _stage = _Stage.failed;
      });
    } else {
      // missing — no payment with that reference for this member.
      setState(() {
        _note = "We couldn't find this payment. Please try again.";
        _stage = _Stage.choose;
      });
    }
  }

  // ── Layout ────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final title = _stage == _Stage.choose || _stage == _Stage.working ? 'Pay' : 'Payment';
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _stage != _Stage.working) _close();
      },
      child: Scaffold(
        backgroundColor: AppColors.inkDeep,
        body: SafeArea(
          child: Column(
            children: [
              TitleBar(title: title, onBack: _stage == _Stage.working ? () {} : _close),
              Divider(height: 1, thickness: 1, color: AppColors.cream.withOpacity(0.12)),
              Expanded(child: _body()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body() {
    switch (_stage) {
      case _Stage.choose:
      case _Stage.working:
        return _choose(dimmed: _stage == _Stage.working);
      case _Stage.confirming:
        return _status(
          icon: const SizedBox(
            width: 92,
            height: 92,
            child: CircularProgressIndicator(strokeWidth: 4, color: AppColors.lime, backgroundColor: Color(0xFF2A2A2A)),
          ),
          title: 'Confirming your payment…',
          body: 'This usually takes a few seconds. Please keep the app open.',
          trailing: widget.summary.amountLabel,
        );
      case _Stage.pending:
        return _status(
          icon: const Icon(Icons.schedule, color: AppColors.lime, size: 96),
          title: "We're still confirming",
          body: _pendingBody,
          trailing: 'Pending',
          trailingLime: true,
          primary: ('Carry on', _close),
          secondary: ('Check again', () => _confirm(long: false, limit: const Duration(seconds: 15))),
        );
      case _Stage.failed:
        return _status(
          icon: Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppColors.alert, width: 3)),
            child: const Icon(Icons.close, color: AppColors.alert, size: 52),
          ),
          title: "That didn't go through",
          body: _cardFailed
              ? 'Your card payment wasn\'t completed and you have not been charged. You can try your card again or pay another way.'
              : "That payment didn't go through. You have not been charged.",
          trailing: widget.summary.amountLabel,
          primary: _cardAvailable ? ('Try card again', _payByCard) : ('Pay another way', _payAnotherWay),
          secondary: _cardAvailable ? ('Pay another way', _payAnotherWay) : null,
        );
      case _Stage.paid:
        return _paid();
    }
  }

  String get _pendingBody => switch (widget.kind) {
        'points' =>
          "Bank transfers can take a few minutes. Your Points will appear as soon as your payment lands, and we'll send you a notice. You can carry on using the app.",
        'spark' =>
          "Bank transfers can take a few minutes. Your Spark will appear in My Sparks as soon as it's confirmed, and we'll send you a notice.",
        _ =>
          "Bank transfers can take a few minutes. Your plan will update as soon as your payment lands, and we'll send you a notice. You can carry on using the app.",
      };

  Widget _choose({required bool dimmed}) {
    final s = widget.summary;
    return Opacity(
      opacity: dimmed ? 0.45 : 1,
      child: IgnorePointer(
        ignoring: dimmed,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space5, AppDimens.pageMargin, AppDimens.space6),
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
              decoration: BoxDecoration(color: kFieldFill, border: Border.all(color: AppColors.cream.withOpacity(0.15))),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text("YOU'RE BUYING", style: AppTextStyles.label(color: AppColors.lime)),
                        const SizedBox(height: 6),
                        Text(s.title, style: AppTextStyles.displayMedium()),
                        if (s.subtitle != null) ...[
                          const SizedBox(height: 4),
                          Text(s.subtitle!, style: AppTextStyles.body(color: AppColors.muted)),
                        ],
                      ],
                    ),
                  ),
                  if (s.amountLabel != null)
                    Text(s.amountLabel!, style: AppTextStyles.displayMedium().copyWith(color: AppColors.lime)),
                ],
              ),
            ),
            const SizedBox(height: AppDimens.space6),
            Text('HOW WOULD YOU LIKE TO PAY?', style: AppTextStyles.label(color: AppColors.lime)),
            const SizedBox(height: AppDimens.space3),
            if (_cardAvailable) ...[
              _MethodTile(
                icon: Icons.credit_card,
                title: 'Pay with card',
                subtitle: 'Opens a secure card form',
                highlighted: true,
                onTap: _payByCard,
              ),
              const SizedBox(height: AppDimens.space3),
            ],
            _MethodTile(
              icon: Icons.account_balance_outlined,
              title: _cardAvailable ? 'Pay another way' : 'Pay now',
              subtitle: _cardAvailable ? 'Bank transfer, USSD and more' : 'Card, bank transfer, USSD and more',
              highlighted: !_cardAvailable,
              onTap: _payAnotherWay,
            ),
            if (s.note != null) ...[
              const SizedBox(height: AppDimens.space4),
              TintNote(s.note!),
            ],
            if (_note != null) ...[
              const SizedBox(height: AppDimens.space3),
              Text(_note!, style: AppTextStyles.body(color: AppColors.alert)),
            ],
            const SizedBox(height: AppDimens.space6),
            Text(
              'You stay in the app the whole time. Nothing is added until your payment is confirmed.',
              style: AppTextStyles.secondary(),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppDimens.space8),
            const _SecuredBy(),
          ],
        ),
      ),
    );
  }

  Widget _status({
    required Widget icon,
    required String title,
    required String body,
    String? trailing,
    bool trailingLime = false,
    (String, VoidCallback)? primary,
    (String, VoidCallback)? secondary,
  }) {
    return LayoutBuilder(
      builder: (context, c) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: c.maxHeight),
          child: Column(
            children: [
              SizedBox(height: c.maxHeight * 0.14),
              SizedBox(width: 100, height: 100, child: Center(child: icon)),
              const SizedBox(height: AppDimens.space6),
              Text(title, style: AppTextStyles.displayLarge(), textAlign: TextAlign.center),
              const SizedBox(height: AppDimens.space3),
              Text(body, style: AppTextStyles.body(color: AppColors.muted).copyWith(height: 1.5), textAlign: TextAlign.center),
              const SizedBox(height: AppDimens.space6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
                decoration: BoxDecoration(color: kFieldFill, border: Border.all(color: AppColors.cream.withOpacity(0.15))),
                child: Row(
                  children: [
                    Expanded(child: Text(widget.summary.line, style: AppTextStyles.body(color: AppColors.cream.withOpacity(0.85)))),
                    if (trailing != null)
                      Text(trailing, style: AppTextStyles.heading(color: trailingLime ? AppColors.lime : AppColors.cream)),
                  ],
                ),
              ),
              const SizedBox(height: AppDimens.space8),
              if (primary != null) BigPrimaryButton(label: primary.$1.toUpperCase(), onPressed: primary.$2),
              if (secondary != null) ...[
                const SizedBox(height: AppDimens.space3),
                _LimeOutlineButton(label: secondary.$1.toUpperCase(), onPressed: secondary.$2),
              ],
              if (primary == null) const _SecuredBy(),
              const SizedBox(height: AppDimens.space5),
            ],
          ),
        ),
      ),
    );
  }

  Widget _paid() {
    final c = _last;
    final String title;
    final String body;
    Widget? box;
    switch (widget.kind) {
      case 'points':
        title = c.credits != null ? '${formatCount(c.credits!)} Points added' : 'Points added';
        body = 'Your payment is confirmed and your Points are ready to use.';
        if (c.walletTotal != null) {
          box = Container(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
            decoration: BoxDecoration(color: kFieldFill, border: Border.all(color: AppColors.cream.withOpacity(0.15))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('NEW BALANCE', style: AppTextStyles.label(color: AppColors.lime)),
                const SizedBox(height: 4),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(formatCount(c.walletTotal!), style: AppTextStyles.displayLarge().copyWith(fontSize: 48)),
                    const SizedBox(width: 10),
                    Expanded(child: Text('Covenant Points', style: AppTextStyles.heading(color: AppColors.cream.withOpacity(0.85)))),
                    if (c.amountMinor != null && c.currency != null)
                      Text('Paid ${formatMoney(c.amountMinor!, c.currency!)}', style: AppTextStyles.body(color: AppColors.muted)),
                  ],
                ),
              ],
            ),
          );
        }
      case 'spark':
        title = 'Spark placed';
        body = 'Your payment is confirmed. Your order shows what happens next.';
      default:
        final name = c.tier == null ? null : tierLabel(c.tier!);
        if (c.interval == 'week') {
          title = 'Your 7-day Gold pass is live';
        } else {
          title = name == null ? 'Membership active' : '$name is active';
        }
        final end = c.periodEnd;
        if (end == null) {
          body = 'Your payment is confirmed and your new plan is ready.';
        } else if (c.autoRenew == true) {
          body = 'Your payment is confirmed. Renews automatically on ${watLongDate(end)}.';
        } else {
          body = 'Your payment is confirmed. Access until ${watLongDate(end)}.';
        }
    }
    return LayoutBuilder(
      builder: (context, cons) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: cons.maxHeight),
          child: Column(
            children: [
              SizedBox(height: cons.maxHeight * 0.14),
              Container(
                width: 96,
                height: 96,
                decoration: const BoxDecoration(color: AppColors.lime, shape: BoxShape.circle),
                child: const Icon(Icons.check, color: AppColors.ink, size: 54),
              ),
              const SizedBox(height: AppDimens.space6),
              Text(title, style: AppTextStyles.displayLarge(), textAlign: TextAlign.center),
              const SizedBox(height: AppDimens.space3),
              Text(body, style: AppTextStyles.body(color: AppColors.muted), textAlign: TextAlign.center),
              const SizedBox(height: AppDimens.space6),
              if (box != null) box,
              const SizedBox(height: AppDimens.space8),
              BigPrimaryButton(label: widget.kind == 'spark' ? 'VIEW MY SPARK' : 'DONE', onPressed: _close),
              const SizedBox(height: AppDimens.space5),
            ],
          ),
        ),
      ),
    );
  }
}

class _MethodTile extends StatelessWidget {
  const _MethodTile({required this.icon, required this.title, required this.subtitle, required this.onTap, this.highlighted = false});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 22, 16, 22),
        decoration: BoxDecoration(
          color: highlighted ? kTintFill : kFieldFill,
          border: Border.all(color: highlighted ? kTintBorder : AppColors.cream.withOpacity(0.15)),
        ),
        child: Row(
          children: [
            Icon(icon, color: AppColors.lime, size: 30),
            const SizedBox(width: AppDimens.space4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTextStyles.heading()),
                  const SizedBox(height: 4),
                  Text(subtitle, style: AppTextStyles.body(color: AppColors.muted)),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: highlighted ? AppColors.lime : AppColors.muted, size: 30),
          ],
        ),
      ),
    );
  }
}

class _LimeOutlineButton extends StatelessWidget {
  const _LimeOutlineButton({required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: AppColors.lime),
          shape: const RoundedRectangleBorder(),
        ),
        child: Text(label, style: AppTextStyles.bodyBold(color: AppColors.lime)),
      ),
    );
  }
}

class _SecuredBy extends StatelessWidget {
  const _SecuredBy();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.lock_outline, size: 18, color: AppColors.muted),
        const SizedBox(width: 6),
        Text('Secure payment by Paystack', style: AppTextStyles.secondary()),
      ],
    );
  }
}
