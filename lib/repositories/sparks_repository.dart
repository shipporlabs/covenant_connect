import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/payment.dart';
import '../models/spark.dart';
import '../services/public_api_client.dart';
import 'payments_repository.dart';

/// Covenant Sparks — mobile API v4.0, paid inside the app (v4.1).
class SparksRepository {
  SparksRepository({PublicApiClient? apiClient}) : _api = apiClient ?? PublicApiClient();

  final PublicApiClient _api;

  static const returnUrl = 'https://covenantconnect.app/dashboard/sparks';
  static const evidenceBucket = 'spark-evidence';

  /// §2 — reload each time the shop opens; never cache prices for long.
  Future<SparkShop> shop({String? type}) async {
    final r = await _api.get('/api/public/mobile/sparks', query: {if (type != null && type != 'all') 'type': type});
    return SparkShop.fromMap(r);
  }

  /// §2 `?id=` — `{product, recipients}`; 404 "That Spark is no longer available."
  Future<({SparkProduct product, List<SparkRecipient> recipients})> product(String id) async {
    final r = await _api.get('/api/public/mobile/sparks', query: {'id': id});
    final p = r['product'];
    if (p is! Map) throw StateError('That Spark is no longer available.');
    final recipients = (r['recipients'] is List ? r['recipients'] as List : const [])
        .whereType<Map>()
        .map((e) => SparkRecipient.fromMap(Map<String, dynamic>.from(e)))
        .toList();
    return (product: SparkProduct.fromMap(Map<String, dynamic>.from(p)), recipients: recipients);
  }

  /// §4 — the buy form. Refusals come back as [SparkCheckoutException]
  /// with the field they belong to.
  Future<CheckoutStart> checkout({
    required String productId,
    required String currency,
    String? recipientProfileId,
    String? note,
    String? scheduledFor,
    String? deliveryDetails,
  }) async {
    try {
      return await PaymentsRepository().start({
        'kind': 'spark',
        'product_id': productId,
        'currency': currency,
        'recipient_profile_id': recipientProfileId,
        if ((note ?? '').isNotEmpty) 'note': note,
        if (scheduledFor != null) 'scheduled_for': scheduledFor,
        if ((deliveryDetails ?? '').isNotEmpty) 'delivery_details': deliveryDetails,
        'return_url': returnUrl,
      }, fallbackReturnUrl: returnUrl);
    } on PublicApiException catch (e) {
      throw SparkCheckoutException.from(e);
    }
  }

  /// §6 — sent and received, newest first.
  Future<List<SparkOrder>> orders() async {
    final r = await _api.get('/api/public/mobile/spark-orders');
    return (r['orders'] is List ? r['orders'] as List : const [])
        .whereType<Map>()
        .map((e) => SparkOrder.fromMap(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// §7.
  Future<SparkOrderDetail> order(String id) async {
    final r = await _api.get('/api/public/mobile/spark-orders', query: {'id': id});
    return SparkOrderDetail.fromMap(r);
  }

  /// §7.2 — a fresh 5-minute link each tap; never saved.
  Future<String> openDelivery(String deliveryId) async {
    final r = await _api.post('/api/public/mobile/spark-orders', {'action': 'open_delivery', 'delivery_id': deliveryId});
    final url = (r['url'] ?? '').toString();
    if (url.isEmpty) throw StateError('That delivery is not available.');
    return url;
  }

  /// §8.1 — returns the refreshed order.
  Future<SparkOrderDetail> cancel(String orderId, String reason) async {
    final r = await _api.post('/api/public/mobile/spark-orders', {'action': 'cancel', 'order_id': orderId, 'reason': reason});
    return SparkOrderDetail.fromMap(r);
  }

  /// §8.2 — evidence goes to `spark-evidence/<user id>/<timestamp>-<name>`
  /// first (up to 5 files of 5 MB).
  Future<SparkOrderDetail> report(
    String orderId, {
    required String reason,
    String? detail,
    List<({Uint8List bytes, String name, String contentType})> evidence = const [],
  }) async {
    final client = Supabase.instance.client;
    final userId = client.auth.currentUser?.id;
    final paths = <String>[];
    if (evidence.isNotEmpty) {
      if (userId == null) throw StateError('Please sign in again.');
      for (final f in evidence.take(5)) {
        final safe = f.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
        var name = '${DateTime.now().millisecondsSinceEpoch}-$safe';
        if (name.length > 120) name = name.substring(name.length - 120);
        final path = '$userId/$name';
        await client.storage
            .from(evidenceBucket)
            .uploadBinary(path, f.bytes, fileOptions: FileOptions(contentType: f.contentType, upsert: false));
        paths.add(path);
      }
    }
    final r = await _api.post('/api/public/mobile/spark-orders', {
      'action': 'report',
      'order_id': orderId,
      'reason': reason,
      if ((detail ?? '').isNotEmpty) 'detail': detail,
      if (paths.isNotEmpty) 'evidence_paths': paths,
    });
    return SparkOrderDetail.fromMap(r);
  }
}

/// §4 refusals, tied to the form field they belong to.
class SparkCheckoutException implements Exception {
  SparkCheckoutException(this.message, {this.field, this.code, this.goBack = false, this.otherCurrency = false, this.toProfile = false});

  final String message;

  /// date, delivery or recipient.
  final String? field;
  final String? code;

  /// Product gone or vendor paused — back to the shop and reload.
  final bool goBack;
  final bool otherCurrency;
  final bool toProfile;

  factory SparkCheckoutException.from(PublicApiException e) {
    // The short code may be in `code` (with the sentence in `error`) or
    // in `error` (with the sentence in `message`) — accept both.
    final code = e.code ?? e.errorCode ?? '';
    final msg = e.message ?? 'Something went wrong. Please try again.';
    final lower = msg.toLowerCase();
    if (code.startsWith('date_')) return SparkCheckoutException(msg, field: 'date', code: code);
    if (code == 'delivery_required') return SparkCheckoutException(msg, field: 'delivery', code: code);
    if (code == 'not_connected') return SparkCheckoutException(msg, field: 'recipient', code: code);
    if (lower.contains('no longer available') || lower.contains('not accepting orders')) {
      return SparkCheckoutException(msg, goBack: true);
    }
    if (lower.contains('usd price') || lower.contains('ngn price')) return SparkCheckoutException(msg, otherCurrency: true);
    if (lower.contains('email address')) return SparkCheckoutException(msg, toProfile: true);
    return SparkCheckoutException(msg, code: code);
  }

  @override
  String toString() => message;
}
