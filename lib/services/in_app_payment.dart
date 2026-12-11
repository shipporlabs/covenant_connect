import 'package:flutter/material.dart';
import '../models/payment.dart';
import '../repositories/payments_repository.dart';
import '../screens/payments/secure_payment_screen.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';
import '../widgets/screen_kit.dart';
import 'paystack_sheet.dart';
import 'pending_payment_store.dart';
import 'pending_payment_watcher.dart';

/// What the pay buttons show while [payInApp] runs.
enum PayPhase { card, page, confirming }

const stillConfirmingMessage = "We're still confirming your payment. We'll update you as soon as it lands.";
const paymentFailedMessage = "That payment didn't go through. You have not been charged.";

/// Takes one payment without leaving the app — mobile API v4.1.
///
/// 1. Saves the reference (§6).
/// 2. `native_sheet` → Paystack's card sheet (§3). Cancelled or declined →
///    "Try card again" / "Pay another way". Sheet can't open → straight to
///    the in-app page.
/// 3. Otherwise, or "Pay another way" → Paystack's page in a WebView (§4).
/// 4. Sheet success or the return address → ask `checkout-status` every
///    3 s for a minute (then every 5 s up to 3 min, for bank transfers).
///    Member closed the page → ask once, then back to the choices.
///
/// Returns the last check: paid, failed, pending (still confirming —
/// the reference stays saved) or cancelled (the member gave up). One
/// `POST /checkout` per attempt; switching methods reuses [start].
Future<PaymentCheck> payInApp(
  BuildContext context, {
  required CheckoutStart start,
  required String kind,
  ValueChanged<PayPhase>? onPhase,
}) async {
  PendingPaymentWatcher.activeFlows++;
  try {
    return await _payInApp(context, start: start, kind: kind, onPhase: onPhase);
  } finally {
    PendingPaymentWatcher.activeFlows--;
  }
}

Future<PaymentCheck> _payInApp(
  BuildContext context, {
  required CheckoutStart start,
  required String kind,
  ValueChanged<PayPhase>? onPhase,
}) async {
  final repository = PaymentsRepository();
  await PendingPaymentStore.save(start.reference, kind);

  final cardAvailable = start.nativeSheet && (start.accessCode ?? '').isNotEmpty && PaystackSheet.isConfigured;
  var useCard = cardAvailable;
  String? message;

  while (true) {
    if (!context.mounted) return const PaymentCheck(status: 'pending');
    if (useCard) {
      onPhase?.call(PayPhase.card);
      final result = await PaystackSheet.launch(start.accessCode!);
      switch (result) {
        case SheetResult.success:
          onPhase?.call(PayPhase.confirming);
          return _confirm(repository, start.reference, long: false);
        case SheetResult.unavailable:
          useCard = false;
          continue; // §3.2: open the embedded page without asking.
        case SheetResult.cancelled:
        case SheetResult.failed:
          message = result == SheetResult.failed ? "That card payment didn't go through." : null;
          final once = await _checkOnce(repository, start.reference);
          if (once != null && once.paid) return once;
      }
    } else {
      onPhase?.call(PayPhase.page);
      if (!context.mounted) return const PaymentCheck(status: 'pending');
      final reachedReturn = await Navigator.of(context, rootNavigator: true).push<bool>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => SecurePaymentScreen(url: start.url, returnUrl: start.returnUrl),
        ),
      );
      if (reachedReturn == true) {
        onPhase?.call(PayPhase.confirming);
        return _confirm(repository, start.reference, long: true);
      }
      onPhase?.call(PayPhase.confirming);
      final once = await _checkOnce(repository, start.reference);
      if (once != null && once.settled) return once;
      message = null;
    }

    if (!context.mounted) return const PaymentCheck(status: 'pending');
    final choice = await _showChoices(context, cardAvailable: cardAvailable, message: message);
    if (choice == null) return const PaymentCheck(status: 'cancelled');
    useCard = choice == _Choice.card;
  }
}

Future<PaymentCheck?> _checkOnce(PaymentsRepository repository, String reference) async {
  if (reference.isEmpty) return null;
  try {
    final c = await repository.check(reference);
    if (c.paid || c.failed) await PendingPaymentStore.clear(reference);
    return c;
  } catch (_) {
    return null;
  }
}

/// §5 timing: every 3 s for 60 s; after the embedded page ([long]) keep
/// going every 5 s up to 3 minutes in case it was a bank transfer.
Future<PaymentCheck> _confirm(PaymentsRepository repository, String reference, {required bool long}) async {
  final started = DateTime.now();
  final limit = long ? const Duration(minutes: 3) : const Duration(seconds: 60);
  PaymentCheck? last;
  while (DateTime.now().difference(started) < limit) {
    last = await _checkOnce(repository, reference) ?? last;
    if (last != null && last.settled) return last;
    final elapsed = DateTime.now().difference(started);
    await Future<void>.delayed(elapsed < const Duration(seconds: 60) ? const Duration(seconds: 3) : const Duration(seconds: 5));
  }
  return last ?? const PaymentCheck(status: 'pending');
}

enum _Choice { card, other }

Future<_Choice?> _showChoices(BuildContext context, {required bool cardAvailable, String? message}) {
  return showModalBottomSheet<_Choice>(
    context: context,
    useRootNavigator: true,
    backgroundColor: AppColors.ink,
    shape: const RoundedRectangleBorder(),
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space5, AppDimens.pageMargin, AppDimens.space4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Finish your payment', style: AppTextStyles.displayMedium()),
            const SizedBox(height: AppDimens.space2),
            Text(
              message ?? 'Nothing has been charged. Choose how you would like to pay.',
              style: AppTextStyles.body(color: message == null ? AppColors.muted : AppColors.alert),
            ),
            const SizedBox(height: AppDimens.space5),
            if (cardAvailable) ...[
              BigPrimaryButton(label: 'Try card again', onPressed: () => Navigator.of(sheet).pop(_Choice.card)),
              const SizedBox(height: AppDimens.space3),
              BigSecondaryButton(label: 'Pay another way', onPressed: () => Navigator.of(sheet).pop(_Choice.other)),
            ] else
              BigPrimaryButton(label: 'Open payment again', onPressed: () => Navigator.of(sheet).pop(_Choice.other)),
            const SizedBox(height: AppDimens.space2),
            Center(
              child: TextButton(
                onPressed: () => Navigator.of(sheet).pop(),
                child: Text('Not now', style: AppTextStyles.secondary()),
              ),
            ),
            if (cardAvailable)
              Center(
                child: Text('Bank transfer, USSD and other methods are under "Pay another way".',
                    style: AppTextStyles.secondary(), textAlign: TextAlign.center),
              ),
          ],
        ),
      ),
    ),
  );
}
