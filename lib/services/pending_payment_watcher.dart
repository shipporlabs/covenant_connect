import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/payment.dart';
import '../repositories/home_repository.dart';
import '../repositories/payments_repository.dart';
import '../routing/app_router.dart';
import 'pending_payment_store.dart';

/// v4.1 §6 — on app start, on return to the foreground and when a pay or
/// wallet screen opens: if a payment reference is saved, ask
/// `checkout-status` once. Paid → show the result and clear it. Failed →
/// clear it. Still pending after 24 hours → clear it silently.
class PendingPaymentWatcher {
  PendingPaymentWatcher._();

  /// Given to MaterialApp so results can show on any screen.
  static final messengerKey = GlobalKey<ScaffoldMessengerState>();

  static bool _busy = false;

  /// Set while a pay screen is confirming its own payment, so the result
  /// isn't announced twice.
  static int activeFlows = 0;

  static Future<void> check() async {
    if (_busy || activeFlows > 0 || Supabase.instance.client.auth.currentSession == null) return;
    _busy = true;
    try {
      final pending = await PendingPaymentStore.load();
      if (pending == null) return;
      final result = await PaymentsRepository().check(pending.reference);
      if (result.paid) {
        await PendingPaymentStore.clear(pending.reference);
        HomeRepository.clearCache();
        _announce(result, pending.kind);
      } else if (result.failed || result.missing || pending.expired) {
        await PendingPaymentStore.clear(pending.reference);
      }
    } catch (_) {
      // Try again next time.
    } finally {
      _busy = false;
    }
  }

  static void _announce(PaymentCheck c, String savedKind) {
    final messenger = messengerKey.currentState;
    if (messenger == null) return;
    final kind = c.kind ?? savedKind;
    final String text;
    SnackBarAction? action;
    switch (kind) {
      case 'points':
        text = c.walletTotal != null
            ? '${c.credits ?? ''} Points added. Your balance is ${c.walletTotal}.'.trim()
            : 'Your Points have been added.';
      case 'spark':
        text = c.title != null ? 'Your Spark "${c.title}" is confirmed.' : 'Your Spark is confirmed.';
        final orderId = c.orderId;
        if (orderId != null) {
          action = SnackBarAction(label: 'View', onPressed: () => appRouter.push('/community/sparks/orders/$orderId'));
        }
      default:
        text = 'Payment confirmed — your membership is active.';
    }
    messenger.showSnackBar(SnackBar(content: Text(text), action: action, duration: const Duration(seconds: 6)));
  }
}
