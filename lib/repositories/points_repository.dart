import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/checkout_status.dart';
import '../models/intro_exchange.dart';
import '../models/points.dart';
import 'home_repository.dart';
import 'membership_repository.dart';
import 'settings_repository.dart';
import 'spotlight_repository.dart';

/// Covenant Points screens 56–61.
///
/// Reads `GET /settings/points`; if that section can't be read, the
/// balance comes from `my_credit_wallet` and active benefits from
/// `my_boosts`, with the design's unlocks and bundles. Buying goes
/// through Paystack (`POST /checkout { kind: points, bundle }`) and
/// `GET /checkout-status`.
class PointsRepository {
  PointsRepository({
    SettingsRepository? settings,
    SpotlightRepository? spotlight,
    MembershipRepository? membership,
  })  : _settings = settings ?? SettingsRepository(),
        _spotlight = spotlight ?? SpotlightRepository(),
        _membership = membership ?? MembershipRepository();

  final SettingsRepository _settings;
  final SpotlightRepository _spotlight;
  final MembershipRepository _membership;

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

  Future<PointsWallet> load() async {
    final plan = await _planName();
    try {
      final section = await _settings.fetchPoints();
      final wallet = PointsWallet.fromSection(section, planName: plan);
      if (section.isNotEmpty) return wallet;
    } catch (_) {
      // Fall through to the RPCs below.
    }
    final total = await _spotlight.myPoints().catchError((_) => 0);
    final boosts = await _spotlight.myBoosts().catchError((_) => <Boost>[]);
    final active = <PointsBenefit>[];
    for (final b in boosts) {
      final benefit = PointsBenefit.fromMap({'kind': b.kind, 'expires_at': b.expiresAt?.toIso8601String()});
      if (benefit.isActive) active.add(benefit);
    }
    return PointsWallet(total: total, planName: plan, active: active);
  }

  /// Spends Points on [unlock]. Warm-intro priority uses the confirmed
  /// `buy_boost('intro_priority')`; the rest go to `POST /settings/points
  /// { kind, target_id? }`.
  Future<void> unlock(PointsUnlock unlock, {String? targetId}) async {
    if (unlock.isIntro) {
      await _spotlight.buyBoost('intro_priority');
      return;
    }
    await _settings.spendPoints(unlock.kind, targetId: targetId);
  }

  Future<String> startCheckout(PointsBundle bundle) =>
      _membership.startPointsCheckout(bundle: bundle.id, currency: bundle.currency);

  Future<CheckoutStatus> checkoutStatus() => _membership.checkoutStatus();

  /// Builds screen 61's details from a settled checkout.
  Future<PointsPurchase> purchaseFrom(CheckoutStatus status, PointsBundle bundle) async {
    final row = status.latestPoints.isNotEmpty ? status.latestPoints.first : const <String, dynamic>{};
    int? n(Object? v) => v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);
    var paid = n(row['amount']) ?? n(row['price']);
    final kobo = n(row['amount_kobo']);
    if (paid == null && kobo != null) paid = kobo ~/ 100;
    final wallet = status.wallet;
    var balance = wallet == null ? null : (n(wallet['total']) ?? n(wallet['balance']));
    balance ??= await _spotlight.myPoints().then<int?>((v) => v).catchError((_) => null);
    return PointsPurchase(
      points: n(row['points']) ?? n(row['credits']) ?? bundle.points,
      paid: paid ?? bundle.price,
      currency: (row['currency'] ?? bundle.currency).toString(),
      receipt: (row['receipt_number'] ?? row['invoice_number'] ?? row['reference'] ?? row['provider_reference'])?.toString(),
      newBalance: balance,
      email: Supabase.instance.client.auth.currentUser?.email,
    );
  }
}
