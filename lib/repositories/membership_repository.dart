import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/membership_plan.dart';
import '../services/public_api_client.dart';

/// Commerce (§6). Pricing must always come from `platform_settings` —
/// the guide is explicit: "Read live values ... never hard-code." The
/// checkout call itself goes through [PublicApiClient] because
/// `startCheckout` is a web server function, not a Supabase RPC (§4b).
class MembershipRepository {
  MembershipRepository({PublicApiClient? apiClient}) : _api = apiClient ?? PublicApiClient();

  final PublicApiClient _api;

  SupabaseClient get _client => Supabase.instance.client;

  static const _tierOrder = ['seeker', 'silver', 'gold', 'platinum'];

  /// `platform_settings` has "limited public read" per §2 — this assumes
  /// pricing rows are readable and keyed by tier name. Adjust the column
  /// lookups if the actual shape differs once you can see
  /// `src/integrations/supabase/types.ts`.
  ///
  /// [annual] toggles the "Annual · 2 months free" pricing shown in
  /// "20-membership" — the guide never mentions a separate annual price
  /// column, so this assumes `price_ngn_annual` alongside `price_ngn` and
  /// falls back to 10x the monthly price (= "2 months free") when that
  /// column is absent, purely as a display computation. Confirm the real
  /// column (or whether annual billing is even server-supported yet)
  /// before wiring `startCheckout` to send a billing-period parameter.
  Future<List<MembershipPlan>> fetchPlans({bool annual = false}) async {
    final rows = await _client.from('platform_settings').select().inFilter('tier', _tierOrder);
    final byTier = {for (final r in (rows as List).cast<Map<String, dynamic>>()) r['tier'] as String: r};

    String currentTier = 'seeker';
    try {
      final myProfile = await _client.rpc('my_profile');
      final map = myProfile is List ? (myProfile.isNotEmpty ? myProfile.first : null) : myProfile;
      if (map is Map && map['membership_tier'] != null) {
        currentTier = map['membership_tier'].toString();
      }
    } catch (_) {
      // Not signed in yet, or no profile row — show pricing with Seeker
      // as the assumed current tier rather than failing the whole screen.
    }

    return _tierOrder.map((tier) {
      final row = byTier[tier];
      final monthlyPrice = row?['price_ngn'];
      final annualPrice = row?['price_ngn_annual'];
      String price;
      if (monthlyPrice == null || monthlyPrice == 0) {
        price = 'Free';
      } else if (annual) {
        final effectiveAnnual = annualPrice ?? (monthlyPrice as num) * 10;
        price = 'NGN ${_formatMoney(effectiveAnnual)}/yr';
      } else {
        price = 'NGN ${_formatMoney(monthlyPrice)}/mo';
      }
      return MembershipPlan(
        name: tier[0].toUpperCase() + tier.substring(1),
        price: price,
        features: row?['features_summary'] as String? ?? '',
        mostChosen: row?['is_most_chosen'] as bool? ?? false,
        isCurrent: tier == currentTier,
      );
    }).toList();
  }

  /// Starts a Paystack checkout for a membership tier. §6 flow: this
  /// returns an authorisation URL the app opens in an in-app browser;
  /// the webhook (not the browser result) is the only source of truth,
  /// so don't grant access here — just refetch billing state on return.
  Future<String> startCheckout({required String tier}) async {
    final result = await _api.post('/api/public/start-checkout', {'tier': tier});
    final url = result['authorization_url'] as String?;
    if (url == null) throw StateError('start-checkout did not return an authorization_url.');
    return url;
  }

  Future<String> startGoldPassCheckout() async {
    final result = await _api.post('/api/public/start-checkout', {'product': 'gold_pass_7day'});
    final url = result['authorization_url'] as String?;
    if (url == null) throw StateError('start-checkout did not return an authorization_url.');
    return url;
  }

  Future<Map<String, dynamic>> getMyBilling() => _api.get('/api/public/my-billing');

  Future<void> cancelAutoRenew() => _api.post('/api/public/cancel-auto-renew', {});

  Future<List<Map<String, dynamic>>> listMyInvoices() async {
    final result = await _api.get('/api/public/my-invoices');
    return (result['invoices'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
  }

  static String _formatMoney(dynamic value) {
    final n = value is num ? value : num.tryParse(value.toString()) ?? 0;
    final s = n.toInt().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buffer.write(',');
      buffer.write(s[i]);
    }
    return buffer.toString();
  }
}
