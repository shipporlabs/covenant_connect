import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// v4.1 §6 — the payment in progress, saved the moment `POST /checkout`
/// answers, so a payment finished while the app was closed still shows
/// its result next time.
class PendingPayment {
  const PendingPayment({required this.reference, required this.kind, required this.startedAt});
  final String reference;

  /// membership / points / spark
  final String kind;
  final DateTime startedAt;

  bool get expired => DateTime.now().difference(startedAt) > const Duration(hours: 24);
}

class PendingPaymentStore {
  PendingPaymentStore._();

  static const _key = 'pending_payment_v1';
  static const _storage = FlutterSecureStorage();

  static Future<void> save(String reference, String kind) async {
    if (reference.isEmpty) return;
    await _storage.write(
      key: _key,
      value: jsonEncode({'reference': reference, 'kind': kind, 'started_at': DateTime.now().toUtc().toIso8601String()}),
    );
  }

  static Future<PendingPayment?> load() async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null) return null;
      final m = jsonDecode(raw);
      if (m is! Map) return null;
      final reference = (m['reference'] ?? '').toString();
      if (reference.isEmpty) return null;
      return PendingPayment(
        reference: reference,
        kind: (m['kind'] ?? '').toString(),
        startedAt: DateTime.tryParse((m['started_at'] ?? '').toString()) ?? DateTime.now(),
      );
    } catch (_) {
      return null;
    }
  }

  /// Clears only if [reference] is still the saved one (a newer payment
  /// may have replaced it).
  static Future<void> clear([String? reference]) async {
    if (reference != null) {
      final current = await load();
      if (current != null && current.reference != reference) return;
    }
    await _storage.delete(key: _key);
  }
}
