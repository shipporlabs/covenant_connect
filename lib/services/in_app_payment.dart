import 'package:flutter/material.dart';
import '../models/payment.dart';
import '../screens/payments/payment_screen.dart';
import 'paystack_sheet.dart';

export '../screens/payments/payment_screen.dart' show PaySummary, PayMethod;

const stillConfirmingMessage = "We're still confirming your payment. We'll update you as soon as it lands.";
const paymentFailedMessage = "That payment didn't go through. You have not been charged.";

/// True when the card sheet can be offered for this payment.
bool cardAvailableFor(CheckoutStart start) =>
    start.nativeSheet && (start.accessCode ?? '').isNotEmpty && PaystackSheet.isAvailable;

/// Takes one payment without leaving the app — mobile API v4.1, screens
/// 80–86. Opens the Pay screen (80) over everything; from there the
/// member picks the card sheet (81) or "Pay another way" (82), then sees
/// Confirming (83) → Confirmed (86), Still confirming (84) or Didn't go
/// through (85).
///
/// [initialMethod] skips the choice on screen 80 (the top-up sheet, 87,
/// has its own buttons). [showSuccess] false closes the Pay screen the
/// moment the payment is confirmed (back to the chat, 88).
///
/// Returns the last check: paid, failed, pending (still confirming — the
/// reference stays saved) or cancelled (the member backed out).
Future<PaymentCheck> payInApp(
  BuildContext context, {
  required CheckoutStart start,
  required String kind,
  required PaySummary summary,
  PayMethod? initialMethod,
  bool showSuccess = true,
}) async {
  final result = await Navigator.of(context, rootNavigator: true).push<PaymentCheck>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => PaymentScreen(
        start: start,
        kind: kind,
        summary: summary,
        initialMethod: initialMethod,
        showSuccess: showSuccess,
      ),
    ),
  );
  return result ?? const PaymentCheck(status: 'cancelled');
}
