import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:paystack_flutter_sdk/paystack_flutter_sdk.dart';
import '../config/app_config.dart';

enum SheetResult { success, cancelled, failed, unavailable }

/// Paystack's native card sheet (v4.1 §3). Everything that touches the
/// beta `paystack_flutter_sdk` lives here, so an API change in that
/// package only needs fixing in this file.
///
/// Crash guard: a native crash inside the sheet can't be caught in Dart.
/// A marker is written just before the sheet opens and removed when it
/// answers. If the app starts and finds the marker, the last sheet took
/// the app down — the sheet is then skipped for 3 days and payments use
/// Paystack's page inside the app instead.
class PaystackSheet {
  PaystackSheet._();

  static final Paystack _paystack = Paystack();
  static const _storage = FlutterSecureStorage();
  static const _launchingKey = 'paystack_sheet_launching';
  static const _disabledUntilKey = 'paystack_sheet_disabled_until';

  static bool _ready = false;
  static DateTime? _disabledUntil;

  /// False when no public key was built in.
  static bool get isConfigured => AppConfig.paystackPublicKey.isNotEmpty;

  /// The card option is offered only when this is true.
  static bool get isAvailable =>
      isConfigured && (_disabledUntil == null || DateTime.now().isAfter(_disabledUntil!));

  static Future<void> initialize() async {
    try {
      if (await _storage.read(key: _launchingKey) == 'true') {
        _disabledUntil = DateTime.now().add(const Duration(days: 3));
        await _storage.write(key: _disabledUntilKey, value: _disabledUntil!.toIso8601String());
        await _storage.delete(key: _launchingKey);
      } else {
        final until = DateTime.tryParse(await _storage.read(key: _disabledUntilKey) ?? '');
        _disabledUntil = until != null && until.isAfter(DateTime.now()) ? until : null;
      }
    } catch (_) {}
    if (!isAvailable || _ready) return;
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
    if (!isAvailable) return SheetResult.unavailable;
    try {
      await initialize();
      if (!_ready) return SheetResult.unavailable;
      await _storage.write(key: _launchingKey, value: 'true');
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
    } finally {
      try {
        await _storage.delete(key: _launchingKey);
      } catch (_) {}
    }
  }
}
