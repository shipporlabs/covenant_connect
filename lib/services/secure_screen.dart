import 'package:flutter/services.dart';

/// Blocks screenshots and screen recording while sensitive screens are
/// open (v4.4 §9). Android only — uses FLAG_SECURE via MainActivity; on
/// other platforms the calls are quietly ignored.
class SecureScreen {
  SecureScreen._();

  static const _channel = MethodChannel('covenant_connect/secure_screen');
  static int _holders = 0;

  static Future<void> enable() async {
    _holders++;
    if (_holders == 1) await _call('enable');
  }

  static Future<void> disable() async {
    if (_holders == 0) return;
    _holders--;
    if (_holders == 0) await _call('disable');
  }

  static Future<void> _call(String method) async {
    try {
      await _channel.invokeMethod<void>(method);
    } catch (_) {
      // Not available on this platform.
    }
  }
}
