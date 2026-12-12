import '../models/checkout_status.dart';
import '../models/membership.dart';
import '../models/payment.dart';
import '../services/public_api_client.dart';
import 'payments_repository.dart';

/// Membership — mobile API v4.2.
///
/// `GET /membership` for the whole screen; `POST /checkout` (kind
/// membership) paid in the app per v4.1; `POST /membership` to stop
/// automatic renewal or re-check a team invoice; `GET /invoices` for
/// receipts.
class MembershipRepository {
  MembershipRepository({PublicApiClient? apiClient}) : _api = apiClient ?? PublicApiClient();

  final PublicApiClient _api;

  static const returnUrl = 'https://covenantconnect.app/dashboard/account?paid=1';

  /// §2 — on open, on pull-to-refresh and after any confirmed payment.
  Future<MembershipOverview> overview() async {
    final r = await _api.get('/api/public/mobile/membership');
    return MembershipOverview.fromMap(r);
  }

  /// §4. [interval] monthly / annual / week (Gold only); [mode] subscribe
  /// (renews if paid by a reusable card) or once. Refusals are thrown as
  /// [MembershipCheckoutException] with the server's `code`.
  Future<CheckoutStart> startCheckout({
    required String tier,
    String interval = 'monthly',
    String currency = 'NGN',
    String mode = 'subscribe',
  }) async {
    try {
      return await PaymentsRepository().start({
        'kind': 'membership',
        'tier': tier,
        'interval': interval,
        'currency': currency,
        'mode': interval == 'week' ? 'once' : mode,
        'return_url': returnUrl,
      }, fallbackReturnUrl: returnUrl);
    } on PublicApiException catch (e) {
      throw MembershipCheckoutException(e.code ?? e.errorCode ?? 'checkout_failed', e.message ?? "Couldn't start the payment. Please try again.");
    }
  }

  /// §3 — the 7-day Gold pass: one payment, no renewal, once per member.
  Future<CheckoutStart> startGoldPassCheckout({String currency = 'NGN'}) =>
      startCheckout(tier: 'gold', interval: 'week', currency: currency, mode: 'once');

  /// §7 — returns the date access lasts until (null if the server didn't
  /// say). `already_off` counts as success.
  Future<DateTime?> stopRenewal() async {
    final r = await _api.post('/api/public/mobile/membership', {'action': 'stop_renewal'});
    final until = r['access_until'];
    return until == null ? null : DateTime.tryParse(until.toString());
  }

  /// §8 — asks Paystack directly whether a team invoice is paid.
  Future<bool> checkRequest(String id) async {
    final r = await _api.post('/api/public/mobile/membership', {'action': 'check_request', 'id': id});
    return r['paid'] == true;
  }

  /// §9 — membership receipts only, newest first.
  Future<List<MembershipReceipt>> receipts() async {
    final r = await _api.get('/api/public/mobile/invoices', query: {'kind': 'membership'});
    return (r['invoices'] is List ? r['invoices'] as List : const [])
        .map(MembershipReceipt.fromMap)
        .whereType<MembershipReceipt>()
        .toList();
  }

  /// §9 — one receipt with a fresh 1-hour `pdf_url` (null for a few
  /// seconds after payment while the PDF is made).
  Future<MembershipReceipt?> receipt(String id) async {
    final r = await _api.get('/api/public/mobile/invoices', query: {'id': id});
    return MembershipReceipt.fromMap(r['invoice']);
  }

  /// Older combined status — kept for callers that poll without a reference.
  Future<CheckoutStatus> checkoutStatus() async {
    final result = await _api.get('/api/public/mobile/checkout-status');
    return CheckoutStatus.fromMap(result);
  }
}

/// §4 refusals: week_pass_used, week_pass_gold_only, no_profile,
/// no_email, checkout_failed. [message] is the server's wording.
class MembershipCheckoutException implements Exception {
  MembershipCheckoutException(this.code, this.message);
  final String code;
  final String message;

  @override
  String toString() => message;
}
