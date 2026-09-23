import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/membership_plan.dart';
import '../services/public_api_client.dart';
import 'profile_repository.dart';

/// Membership and payments (v2 guide "Membership and payments" section).
/// **There is no `platform_settings` table at all in the v2 table
/// reference** — the earlier code's pricing source was invented. The
/// confirmed real tables are `subscriptions` (the member's paid plan;
/// members can only *read* their own row — no insert/update rule is
/// listed for members, so upgrading/renewing/cancelling still has to go
/// through the backend, same as before) and `membership_invoices`
/// (receipts, also member-readable). Both are now read directly via
/// Supabase instead of the guessed `/api/public/my-billing` and
/// `/api/public/my-invoices` REST endpoints, since a confirmed table
/// read beats an unconfirmed endpoint guess. Checkout itself
/// (`startCheckout`/`startGoldPassCheckout`) and `cancelAutoRenew` still
/// go through [PublicApiClient] — §8/§9 describe checkout and payment
/// confirmation as backend-only actions, and there's no RPC for either
/// in §4's common-writes table.
class MembershipRepository {
  MembershipRepository({PublicApiClient? apiClient, ProfileRepository? profileRepository})
      : _api = apiClient ?? PublicApiClient(),
        _profileRepository = profileRepository ?? ProfileRepository();

  final PublicApiClient _api;
  final ProfileRepository _profileRepository;

  SupabaseClient get _client => Supabase.instance.client;

  static const _tierOrder = ['seeker', 'silver', 'gold', 'platinum'];

  /// Confirmed real values from `subscriptions.tier` (§13). Pricing
  /// itself has **no confirmed source** — no table, and no documented
  /// endpoint for it either — so these figures are a placeholder the
  /// Covenant Connect team needs to confirm or replace with a real
  /// pricing fetch once one exists. [annual] is a purely client-side
  /// display computation (÷10 months) for the same reason.
  static const _monthlyPricesNgn = {'seeker': 0, 'silver': 450000, 'gold': 900000, 'platinum': 1800000};
  static const _features = {
    'seeker': 'Browse, 3 Pray & Connect a day, 3 match reveals',
    'silver': '10 Pray & Connect a day, email/Instagram visible, 10 match reveals',
    'gold': '15 Pray & Connect a day, phone/WhatsApp visible, 15 match reveals',
    'platinum': 'Unlimited Pray & Connect, unlimited reveals, priority everything',
  };

  Future<List<MembershipPlan>> fetchPlans({bool annual = false}) async {
    String currentTier = 'seeker';
    try {
      final profile = await _profileRepository.myProfile();
      if ((profile.membershipTier ?? '').isNotEmpty && profile.membershipTier != 'free') {
        currentTier = profile.membershipTier!;
      }
    } catch (_) {
      // Not signed in yet, or no profile row — show pricing with Seeker
      // as the assumed current tier rather than failing the whole screen.
    }

    return _tierOrder.map((tier) {
      final monthlyPrice = _monthlyPricesNgn[tier] ?? 0;
      String price;
      if (monthlyPrice == 0) {
        price = 'Free';
      } else if (annual) {
        price = 'NGN ${_formatMoney(monthlyPrice * 10)}/yr';
      } else {
        price = 'NGN ${_formatMoney(monthlyPrice)}/mo';
      }
      return MembershipPlan(
        name: tier[0].toUpperCase() + tier.substring(1),
        price: price,
        features: _features[tier] ?? '',
        mostChosen: tier == 'gold',
        isCurrent: tier == currentTier,
      );
    }).toList();
  }

  /// Starts a Paystack checkout for a membership tier. Confirmed by §9:
  /// checkout creates a `subscriptions` row as `pending`, and only the
  /// verified webhook flips it to `active` — the app must never grant
  /// access itself, just refetch billing state on return. The exact
  /// endpoint path is still unconfirmed (§8 only describes this as "a
  /// server function", not a specific route).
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

  /// My current subscription row(s), most recent first — confirmed
  /// directly readable per §13's access rule ("Members can view their
  /// own subscriptions"), replacing a guessed `/api/public/my-billing`
  /// endpoint.
  Future<List<Map<String, dynamic>>> myBilling() async {
    final myProfileId = (await _profileRepository.myProfile()).id;
    final rows = await _client.from('subscriptions').select().eq('profile_id', myProfileId).order('created_at', ascending: false);
    return (rows as List).cast<Map<String, dynamic>>();
  }

  /// No insert/update rule is listed for members on `subscriptions`, so
  /// cancelling auto-renew still has to go through the backend.
  Future<void> cancelAutoRenew() => _api.post('/api/public/cancel-auto-renew', {});

  /// My receipts, most recent first — confirmed directly readable per
  /// §13's access rule ("Members read their own invoices"), replacing a
  /// guessed `/api/public/my-invoices` endpoint.
  Future<List<Map<String, dynamic>>> listMyInvoices() async {
    final myProfileId = (await _profileRepository.myProfile()).id;
    final rows =
        await _client.from('membership_invoices').select().eq('profile_id', myProfileId).order('issued_at', ascending: false);
    return (rows as List).cast<Map<String, dynamic>>();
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
