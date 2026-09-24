import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/checkout_status.dart';
import '../models/membership_plan.dart';
import '../services/public_api_client.dart';
import 'profile_repository.dart';

/// Membership and payments. Checkout is now **fully confirmed** by the
/// v3 mobile API guide ("Mobile API v3 (Matches, Members, Checkout)") —
/// `POST /api/public/mobile/checkout` and
/// `GET /api/public/mobile/checkout-status` are real, documented
/// endpoints with exact request/response shapes, replacing this file's
/// earlier `/api/public/start-checkout` guess (wrong path, wrong body,
/// wrong response key). See `startCheckout`/`startPointsCheckout`/
/// `checkoutStatus` below.
///
/// Everything else here is still from the v2 guide's "Membership and
/// payments" section: **there is no `platform_settings` table at all**
/// — pricing has no confirmed source (v3 doesn't cover it either, since
/// it's a matches/members/checkout guide, not a pricing one), so
/// `fetchPlans()` still shows a clearly-flagged placeholder. The
/// confirmed real tables `subscriptions` and `membership_invoices` are
/// read directly via Supabase (members can only *read* their own rows —
/// no insert/update rule is listed for either, so upgrading/cancelling
/// still goes through the backend).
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

  /// Starts a Paystack checkout for a membership tier — **confirmed**
  /// request/response shape (v3 guide):
  /// `POST /api/public/mobile/checkout` with
  /// `{"kind":"membership","tier":"silver","interval":"monthly","currency":"NGN","mode":"subscribe"}`,
  /// returns `{"url":"https://checkout.paystack.com/…"}`. Open that URL
  /// in an in-app browser/webview and close it when it reaches the
  /// return URL; the verified webhook — not the webview result — is what
  /// actually activates the tier, so this never grants access itself,
  /// just returns the URL to open. A `400` comes back as
  /// `{"error":"message to show the member"}` (e.g. "You have already
  /// used your 7-day Gold pass."), surfaced as-is via
  /// `PublicApiException.message`.
  ///
  /// [interval] is `'monthly'` or `'annual'` for a regular tier, or
  /// `'week'` for the one-off 7-Day Gold Pass (`tier: 'gold'`) — see
  /// [startGoldPassCheckout]. [mode] is `'subscribe'` unless the team
  /// confirms another value is needed.
  Future<String> startCheckout({
    required String tier,
    String interval = 'monthly',
    String currency = 'NGN',
    String mode = 'subscribe',
    String? returnUrl,
  }) async {
    final result = await _api.post('/api/public/mobile/checkout', {
      'kind': 'membership',
      'tier': tier,
      'interval': interval,
      'currency': currency,
      'mode': mode,
      if (returnUrl != null) 'return_url': returnUrl,
    });
    final url = result['url'] as String?;
    if (url == null) throw StateError('checkout did not return a url.');
    return url;
  }

  /// The 7-day pass is confirmed as exactly `tier:"gold", interval:"week"`
  /// — a one-off, no-renewal product, not a separate `kind`.
  Future<String> startGoldPassCheckout({String currency = 'NGN', String? returnUrl}) =>
      startCheckout(tier: 'gold', interval: 'week', currency: currency, returnUrl: returnUrl);

  /// Starts a Paystack checkout for a Covenant Points bundle —
  /// confirmed shape: `{"kind":"points","bundle":"240","currency":"NGN"}`,
  /// same `{"url": "..."}` response and webhook-only crediting as
  /// membership checkout. [bundle] is the bundle identifier the pricing
  /// screen shows (e.g. `"240"` for a 240-point bundle) — the guide
  /// doesn't enumerate the valid bundle values, so pass whatever the
  /// Points UI is offering.
  Future<String> startPointsCheckout({required String bundle, String currency = 'NGN', String? returnUrl}) async {
    final result = await _api.post('/api/public/mobile/checkout', {
      'kind': 'points',
      'bundle': bundle,
      'currency': currency,
      if (returnUrl != null) 'return_url': returnUrl,
    });
    final url = result['url'] as String?;
    if (url == null) throw StateError('checkout did not return a url.');
    return url;
  }

  /// Polls payment confirmation — confirmed shape:
  /// `GET /api/public/mobile/checkout-status`. Call this every 3 seconds
  /// for up to 60 seconds after the checkout webview closes;
  /// `CheckoutStatus.isSettled` tells you when to stop and refresh the
  /// rest of the app's state (profile, wallet).
  Future<CheckoutStatus> checkoutStatus() async {
    final result = await _api.get('/api/public/mobile/checkout-status');
    return CheckoutStatus.fromMap(result);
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
