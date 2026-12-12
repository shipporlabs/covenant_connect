/// Paying inside the app — mobile API v4.1. Shared by membership,
/// Covenant Points and Sparks.

int? _int(Object? v) {
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v);
  return null;
}

String? _str(Object? v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}

/// What `POST /checkout` returns for every kind (v4.1 §2).
class CheckoutStart {
  const CheckoutStart({
    required this.url,
    required this.reference,
    required this.returnUrl,
    this.accessCode,
    this.nativeSheet = false,
    this.raw = const {},
  });

  /// The full Paystack page for this payment (embedded screen, §4).
  final String url;

  /// The only thing `GET /checkout-status` needs. Saved on the device.
  final String reference;

  /// Reaching this address means "the embedded screen is finished".
  final String returnUrl;

  /// For the native card sheet; null when [nativeSheet] is false.
  final String? accessCode;
  final bool nativeSheet;

  /// The whole response (`purchase` for Points, `order` for Sparks).
  final Map<String, dynamic> raw;

  Map<String, dynamic>? get order => raw['order'] is Map ? Map<String, dynamic>.from(raw['order'] as Map) : null;

  factory CheckoutStart.fromMap(Map<String, dynamic> map, {String fallbackReturnUrl = 'https://covenantconnect.app/dashboard'}) {
    final hasPaymentBlock = map['payment'] is Map;
    final payment = hasPaymentBlock ? Map<String, dynamic>.from(map['payment'] as Map) : const <String, dynamic>{};
    final url = _str(map['url']);
    if (url == null) throw StateError("Couldn't start the payment. Please try again.");
    // A Paystack checkout link is https://checkout.paystack.com/<access_code>,
    // so the code can be read from it when the server didn't send one
    // (servers from before v4.1 send only `url`).
    final accessCode = _str(map['access_code']) ?? accessCodeFromUrl(url);
    // Use the card sheet unless the server explicitly says not to.
    final nativeSheet = hasPaymentBlock ? payment['native_sheet'] != false : accessCode != null;
    var reference = _str(map['reference']) ?? '';
    if (reference.isEmpty) {
      final q = Uri.tryParse(url)?.queryParameters;
      reference = q?['reference'] ?? q?['trxref'] ?? '';
    }
    return CheckoutStart(
      url: url,
      reference: reference,
      returnUrl: _str(map['return_url']) ?? fallbackReturnUrl,
      accessCode: accessCode,
      nativeSheet: nativeSheet && accessCode != null,
      raw: map,
    );
  }
}

/// The access code inside a `checkout.paystack.com/<code>` link.
String? accessCodeFromUrl(String url) {
  final u = Uri.tryParse(url);
  if (u == null || !u.host.endsWith('checkout.paystack.com')) return null;
  final segments = u.pathSegments.where((s) => s.isNotEmpty).toList();
  if (segments.length != 1) return null;
  final code = segments.first;
  return RegExp(r'^[A-Za-z0-9_-]{6,}$').hasMatch(code) ? code : null;
}

/// `payment` from `GET /checkout-status?reference=` (v3.9 §4.3,
/// v4.0 §5, v4.1 §5).
class PaymentCheck {
  const PaymentCheck({
    required this.status,
    this.kind,
    this.credits,
    this.currency,
    this.amountMinor,
    this.walletTotal,
    this.reference,
    this.orderId,
    this.title,
    this.statusLabel,
    this.tier,
    this.interval,
    this.autoRenew,
    this.periodEnd,
  });

  /// paid / pending / failed / missing — plus cancelled when the member
  /// backed out of paying (set by the app, not the server).
  final String status;
  final String? kind;
  final int? credits;
  final String? currency;
  final int? amountMinor;
  final int? walletTotal;
  final String? reference;

  /// Sparks: the order to open once paid.
  final String? orderId;
  final String? title;
  final String? statusLabel;

  /// Membership (v4.2 §5): the plan bought and how it continues.
  final String? tier;
  final String? interval;
  final bool? autoRenew;
  final DateTime? periodEnd;

  bool get paid => status == 'paid';
  bool get failed => status == 'failed';
  bool get cancelled => status == 'cancelled';
  bool get missing => status == 'missing';
  bool get settled => paid || failed || missing;

  PaymentCheck withStatus(String s) => PaymentCheck(
        status: s,
        kind: kind,
        credits: credits,
        currency: currency,
        amountMinor: amountMinor,
        walletTotal: walletTotal,
        reference: reference,
        orderId: orderId,
        title: title,
        statusLabel: statusLabel,
        tier: tier,
        interval: interval,
        autoRenew: autoRenew,
        periodEnd: periodEnd,
      );

  static PaymentCheck fromStatus(Map<String, dynamic> map) {
    final p = map['payment'];
    final walletRaw = map['wallet'];
    final walletTotal = walletRaw is Map ? _int(walletRaw['total']) : null;
    if (p is! Map) return PaymentCheck(status: 'missing', walletTotal: walletTotal);
    final payment = Map<String, dynamic>.from(p);
    final raw = (_str(payment['status']) ?? 'pending').toLowerCase();
    final String status;
    if (payment['paid'] == true || raw == 'paid' || raw == 'active') {
      status = 'paid';
    } else if (raw == 'failed') {
      status = 'failed';
    } else {
      status = 'pending';
    }
    return PaymentCheck(
      status: status,
      kind: _str(payment['kind']),
      credits: _int(payment['credits']),
      currency: _str(payment['currency']),
      amountMinor: _int(payment['amount_minor']),
      walletTotal: walletTotal,
      reference: _str(payment['reference']),
      orderId: _str(payment['order_id']),
      title: _str(payment['title']),
      statusLabel: _str(payment['status_label']),
      tier: _str(payment['tier']) ?? _str(map['membership_tier']),
      interval: _str(payment['interval']),
      autoRenew: payment['auto_renew'] is bool ? payment['auto_renew'] as bool : null,
      periodEnd: DateTime.tryParse((payment['current_period_end'] ?? map['membership_expires_at'] ?? '').toString()),
    );
  }
}
