import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/points.dart';
import '../services/public_api_client.dart';
import 'home_repository.dart';

/// Covenant Points — mobile API v3.9.
///
/// §2 `GET /settings/points` for everything on the Points screens.
/// §4 `POST /checkout { kind: points, bundle, currency, return_url }` →
///    Paystack → `GET /checkout-status?reference=`.
/// §6.1 `POST /settings/points { kind, target_id? }` for boosts.
/// §6.3 `rpc('unlock_chat_thread', { _partner_id })` for chat extras.
/// The number exchange itself stays `request_phone_exchange` (v3.7).
class PointsRepository {
  PointsRepository({PublicApiClient? apiClient}) : _api = apiClient ?? PublicApiClient();

  final PublicApiClient _api;

  static const returnUrl = 'https://covenantconnect.app/dashboard/wallet?paid=1';

  SupabaseClient get _client => Supabase.instance.client;

  Future<String?> _planName() async {
    try {
      final tier = (await HomeRepository().me()).me.membershipTier;
      if (tier == null || tier.isEmpty) return null;
      final t = tier.toLowerCase();
      if (t == 'free') return 'Seeker';
      return t[0].toUpperCase() + t.substring(1);
    } catch (_) {
      return null;
    }
  }

  /// [limit] 1–100 for the activity list (default 50 on the server).
  Future<PointsWallet> load({int? limit}) async {
    final results = await Future.wait<Object?>([
      _api.get('/api/public/mobile/settings/points', query: {if (limit != null) 'limit': '$limit'}),
      _planName(),
    ]);
    return PointsWallet.fromSection(results[0] as Map<String, dynamic>, planName: results[1] as String?);
  }

  /// Quick balance (§2): `rpc('my_credit_wallet')` → total.
  Future<int> balance() async {
    final raw = await _client.rpc('my_credit_wallet');
    final row = raw is List ? (raw.isEmpty ? null : raw.first) : raw;
    if (row is Map && row['total'] is num) return (row['total'] as num).toInt();
    return 0;
  }

  /// §6.1 — boosts, extra Pray & Connect, viewer insight, warm-intro
  /// priority, and `spotlight_reveal` with [targetId]. Returns the new
  /// balance. Refusals come back as [PointsSpendException].
  Future<int?> spend(String kind, {String? targetId}) async {
    try {
      final r = await _api.post('/api/public/mobile/settings/points', {
        'kind': kind,
        if (targetId != null) 'target_id': targetId,
      });
      final wallet = r['wallet'];
      return wallet is Map && wallet['total'] is num ? (wallet['total'] as num).toInt() : null;
    } on PublicApiException catch (e) {
      throw PointsSpendException.from(e) ?? e;
    }
  }

  /// §6.3 — 40 Points once per conversation; again for the same one is free.
  Future<void> unlockChatThread(String partnerId) async {
    try {
      await _client.rpc('unlock_chat_thread', params: {'_partner_id': partnerId});
    } on PostgrestException catch (e) {
      if (e.message.toLowerCase().contains('enough credits')) throw PointsSpendException.notEnough();
      rethrow;
    }
  }

  Future<Set<String>> unlockedChatPartners() async {
    final rows = await _client.from('chat_thread_unlocks').select('partner_id');
    return (rows as List).whereType<Map>().map((r) => r['partner_id'].toString()).toSet();
  }

  /// §4.1. Returns the Paystack page and this payment's reference.
  Future<({String url, String reference})> startCheckout(PointsBundle bundle, String currency) async {
    final r = await _api.post('/api/public/mobile/checkout', {
      'kind': 'points',
      'bundle': bundle.id,
      'currency': currency,
      'return_url': returnUrl,
    });
    final url = (r['url'] ?? '').toString();
    final reference = (r['reference'] ?? '').toString();
    if (url.isEmpty) throw StateError("Couldn't open the payment page. Please try again.");
    return (url: url, reference: reference);
  }

  /// §4.3 — has this one payment gone through?
  Future<PaymentCheck> checkPayment(String reference) async {
    final r = await _api.get('/api/public/mobile/checkout-status', query: {'reference': reference});
    return PaymentCheck.fromStatus(r);
  }

  PointsPurchase purchaseFrom(PaymentCheck check, PointsBundle bundle, String currency) => PointsPurchase(
        points: check.credits ?? bundle.points,
        paidMinor: check.amountMinor ?? bundle.minorFor(currency),
        currency: check.currency ?? currency,
        receipt: check.reference,
        newBalance: check.walletTotal,
        email: _client.auth.currentUser?.email,
      );
}

/// §6.1 refusals. Switch on [code], not the HTTP status (402 is used for
/// both): `not_enough_points` → offer a top-up; `rejected` → show
/// [message], nothing was taken.
class PointsSpendException implements Exception {
  PointsSpendException(this.code, this.message);

  factory PointsSpendException.notEnough() =>
      PointsSpendException('not_enough_points', 'You do not have enough Covenant Points. Top up to continue.');

  final String code;
  final String message;

  bool get notEnough => code == 'not_enough_points';

  static PointsSpendException? from(PublicApiException e) {
    final code = e.errorCode ?? '';
    if (code == 'not_enough_points') return PointsSpendException.notEnough();
    if (code == 'rejected') return PointsSpendException('rejected', e.message ?? "That can't be bought right now.");
    return null;
  }

  @override
  String toString() => message;
}

/// True for the server's "not enough credits" answer from any call.
bool isNotEnoughPoints(Object error) =>
    (error is PointsSpendException && error.notEnough) || error.toString().toLowerCase().contains('enough credits');
