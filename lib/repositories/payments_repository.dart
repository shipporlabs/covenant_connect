import '../models/payment.dart';
import '../services/public_api_client.dart';

/// `POST /checkout` and `GET /checkout-status?reference=` for every kind
/// of payment (membership, points, spark). Bodies per kind: membership
/// (v3.5), points (v3.9 §4.1), spark (v4.0 §4).
class PaymentsRepository {
  PaymentsRepository({PublicApiClient? apiClient}) : _api = apiClient ?? PublicApiClient();

  final PublicApiClient _api;

  Future<CheckoutStart> start(Map<String, dynamic> body, {String fallbackReturnUrl = 'https://covenantconnect.app/dashboard'}) async {
    final r = await _api.post('/api/public/mobile/checkout', body);
    return CheckoutStart.fromMap(r, fallbackReturnUrl: fallbackReturnUrl);
  }

  Future<PaymentCheck> check(String reference) async {
    final r = await _api.get('/api/public/mobile/checkout-status', query: {'reference': reference});
    return PaymentCheck.fromStatus(r);
  }
}
