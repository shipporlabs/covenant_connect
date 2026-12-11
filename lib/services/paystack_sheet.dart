import 'package:flutter/services.dart';
import 'package:paystack_flutter_sdk/paystack_flutter_sdk.dart';
import '../config/app_config.dart';

enum SheetResult { success, cancelled, failed, unavailable }

/// Paystack's native card sheet (v4.1 §3). Everything that touches the
/// beta `paystack_flutter_sdk` lives here, so an API change in that
/// package only needs fixing in this file.
class PaystackSheet {
  PaystackSheet._();

  static final Paystack _paystack = Paystack();
  static bool _ready = false;

  /// False when no public key was built in — payments then go straight
  /// to the in-app Paystack page.
  static bool get isConfigured => AppConfig.paystackPublicKey.isNotEmpty;

  static Future<void> initialize() async {
    if (!isConfigured || _ready) return;
    try {
      await _paystack.initialize(AppConfig.paystackPublicKey, false);
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  /// A `success` is only a hint — nothing is unlocked until
  /// `checkout-status` says paid.
  static Future<SheetResult> launch(String accessCode) async {
    try {
      await initialize();
      if (!_ready) return SheetResult.unavailable;
      final result = await _paystack.launch(accessCode);
      final status = result.status.toString().toLowerCase();
      if (status.contains('success')) return SheetResult.success;
      if (status.contains('cancel')) return SheetResult.cancelled;
      return SheetResult.failed;
    } on PlatformException {
      return SheetResult.unavailable;
    } on MissingPluginException {
      return SheetResult.unavailable;
    } catch (_) {
      return SheetResult.unavailable;
    }
  }
}
