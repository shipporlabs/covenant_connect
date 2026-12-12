/// Membership — mobile API v4.2. Everything on the Membership screen comes
/// from `GET /membership` in one call.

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

DateTime? _date(Object? v) => _str(v) == null ? null : DateTime.tryParse(v.toString());

Map<String, dynamic> _map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

List<Map<String, dynamic>> _list(Object? v) =>
    v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [];

/// One price: `{amount_minor, amount, display}` — show [display].
class Price {
  const Price({required this.minor, required this.display});
  final int minor;
  final String display;

  static Price? fromMap(Object? raw) {
    final m = _map(raw);
    final minor = _int(m['amount_minor']);
    if (minor == null) return null;
    return Price(minor: minor, display: _str(m['display']) ?? '');
  }
}

/// `{NGN: Price, USD: Price}`.
Map<String, Price> _prices(Object? raw) {
  final out = <String, Price>{};
  _map(raw).forEach((currency, value) {
    final p = Price.fromMap(value);
    if (p != null) out[currency.toUpperCase()] = p;
  });
  return out;
}

/// The latest membership payment that went through (also each row of
/// `payments[]`).
class MembershipSubscription {
  const MembershipSubscription({
    required this.reference,
    required this.tier,
    required this.tierName,
    required this.interval,
    this.isWeekPass = false,
    this.status = 'active',
    this.currency,
    this.amountMinor,
    this.autoRenew = false,
    this.periodEnd,
    this.startedAt,
  });

  final String reference;
  final String tier;
  final String tierName;

  /// monthly / annual / week.
  final String interval;
  final bool isWeekPass;

  /// active / past_due / canceled / expired.
  final String status;
  final String? currency;
  final int? amountMinor;
  final bool autoRenew;
  final DateTime? periodEnd;
  final DateTime? startedAt;

  static MembershipSubscription? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final m = Map<String, dynamic>.from(raw);
    return MembershipSubscription(
      reference: _str(m['reference']) ?? '',
      tier: _str(m['tier']) ?? 'free',
      tierName: _str(m['tier_name']) ?? tierLabel(_str(m['tier']) ?? 'free'),
      interval: _str(m['interval']) ?? 'monthly',
      isWeekPass: m['is_week_pass'] == true,
      status: _str(m['status']) ?? 'active',
      currency: _str(m['currency']),
      amountMinor: _int(m['amount_minor']),
      autoRenew: m['auto_renew'] == true,
      periodEnd: _date(m['current_period_end']),
      startedAt: _date(m['started_at']),
    );
  }
}

/// `membership` — what the member has now (§2.1).
class MembershipStatus {
  const MembershipStatus({
    required this.tier,
    required this.tierName,
    required this.isPaid,
    required this.state,
    this.stateLabel,
    this.expiresAt,
    this.daysLeft,
    this.canStopRenewal = false,
    this.autoRenew = false,
    this.weekPassActive = false,
    this.monthlyPoints = 0,
    this.subscription,
  });

  final String tier;
  final String tierName;
  final bool isPaid;

  /// free / active / renewing / ending / past_due.
  final String state;

  /// Ready-made wording, date already in West Africa Time.
  final String? stateLabel;
  final DateTime? expiresAt;
  final int? daysLeft;
  final bool canStopRenewal;
  final bool autoRenew;
  final bool weekPassActive;
  final int monthlyPoints;
  final MembershipSubscription? subscription;

  bool get isFree => state == 'free';

  factory MembershipStatus.fromMap(Map<String, dynamic> m) => MembershipStatus(
        tier: _str(m['tier']) ?? 'free',
        tierName: _str(m['tier_name']) ?? tierLabel(_str(m['tier']) ?? 'free'),
        isPaid: m['is_paid'] == true,
        state: _str(m['state']) ?? 'free',
        stateLabel: _str(m['state_label']),
        expiresAt: _date(m['expires_at']),
        daysLeft: _int(m['days_left']),
        canStopRenewal: m['can_stop_renewal'] == true,
        autoRenew: m['auto_renew'] == true,
        weekPassActive: m['week_pass_active'] == true,
        monthlyPoints: _int(m['monthly_points']) ?? 0,
        subscription: MembershipSubscription.fromMap(m['subscription']),
      );
}

/// One of `plans[]` (§2.2).
class PlanOption {
  const PlanOption({
    required this.id,
    required this.name,
    this.tagline,
    this.badge,
    this.highlight = false,
    this.perks = const [],
    this.monthlyPoints = 0,
    this.isCurrent = false,
    this.change = 'upgrade',
    this.purchasable = false,
    this.monthly = const {},
    this.annual = const {},
  });

  final String id;
  final String name;
  final String? tagline;
  final String? badge;
  final bool highlight;
  final List<String> perks;
  final int monthlyPoints;
  final bool isCurrent;

  /// current / upgrade / downgrade.
  final String change;
  final bool purchasable;
  final Map<String, Price> monthly;
  final Map<String, Price> annual;

  Price? price(String interval, String currency) => (interval == 'annual' ? annual : monthly)[currency];

  factory PlanOption.fromMap(Map<String, dynamic> m) {
    final prices = _map(m['prices']);
    return PlanOption(
      id: _str(m['id']) ?? '',
      name: _str(m['name']) ?? tierLabel(_str(m['id']) ?? ''),
      tagline: _str(m['tagline']),
      badge: _str(m['badge']),
      highlight: m['highlight'] == true,
      perks: (m['perks'] is List ? m['perks'] as List : const []).map((e) => e.toString()).toList(),
      monthlyPoints: _int(m['monthly_points']) ?? 0,
      isCurrent: m['is_current'] == true,
      change: _str(m['change']) ?? 'upgrade',
      purchasable: m['purchasable'] == true,
      monthly: _prices(prices['monthly']),
      annual: _prices(prices['annual']),
    );
  }
}

/// The 7-day Gold pass offer (§3).
class WeekPassOffer {
  const WeekPassOffer({this.tier = 'gold', this.days = 7, this.available = false, this.used = false, this.prices = const {}});
  final String tier;
  final int days;
  final bool available;
  final bool used;
  final Map<String, Price> prices;

  factory WeekPassOffer.fromMap(Map<String, dynamic> m) => WeekPassOffer(
        tier: _str(m['tier']) ?? 'gold',
        days: _int(m['days']) ?? 7,
        available: m['available'] == true,
        used: m['used'] == true,
        prices: _prices(m['prices']),
      );
}

class CurrencyOption {
  const CurrencyOption({required this.code, required this.symbol, this.region, this.blurb});
  final String code;
  final String symbol;
  final String? region;
  final String? blurb;
}

class ComparisonRow {
  const ComparisonRow(this.label, this.values);
  final String label;
  final List<String> values;
}

/// An unpaid invoice our team sent (§8).
class MembershipRequest {
  const MembershipRequest({
    required this.id,
    required this.reference,
    required this.tierName,
    required this.months,
    required this.currency,
    required this.amountMinor,
    required this.payUrl,
    required this.returnUrl,
  });

  final String id;
  final String reference;
  final String tierName;
  final int months;
  final String currency;
  final int amountMinor;
  final String payUrl;
  final String returnUrl;

  static MembershipRequest? fromMap(Map<String, dynamic> m) {
    final id = _str(m['id']);
    final payUrl = _str(m['pay_url']);
    if (id == null || payUrl == null) return null;
    return MembershipRequest(
      id: id,
      reference: _str(m['reference']) ?? '',
      tierName: _str(m['tier_name']) ?? tierLabel(_str(m['tier']) ?? ''),
      months: _int(m['months']) ?? 1,
      currency: _str(m['currency']) ?? 'NGN',
      amountMinor: _int(m['amount_minor']) ?? 0,
      payUrl: payUrl,
      returnUrl: _str(m['return_url']) ?? 'https://covenantconnect.app/dashboard/receipts',
    );
  }
}

/// A receipt (`receipts[]`, `GET /invoices`).
class MembershipReceipt {
  const MembershipReceipt({
    required this.id,
    this.invoiceNumber,
    this.label,
    this.tier,
    this.interval,
    this.currency,
    this.amountMinor,
    this.issuedAt,
    this.periodEnd,
    this.pdfUrl,
  });

  final String id;
  final String? invoiceNumber;
  final String? label;
  final String? tier;
  final String? interval;
  final String? currency;
  final int? amountMinor;
  final DateTime? issuedAt;
  final DateTime? periodEnd;

  /// Lasts 1 hour; may be null for a few seconds after payment.
  final String? pdfUrl;

  String get title {
    if (tier != null) {
      final i = switch (interval) { 'annual' => ' · yearly', 'week' => ' · 7-day pass', 'monthly' => ' · monthly', _ => '' };
      return '${tierLabel(tier!)}$i';
    }
    return label ?? 'Membership';
  }

  static MembershipReceipt? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final m = Map<String, dynamic>.from(raw);
    final id = _str(m['id']);
    if (id == null) return null;
    return MembershipReceipt(
      id: id,
      invoiceNumber: _str(m['invoice_number']),
      label: _str(m['label']),
      tier: _str(m['tier']),
      interval: _str(m['interval']),
      currency: _str(m['currency']),
      amountMinor: _int(m['amount_minor']),
      issuedAt: _date(m['issued_at']),
      periodEnd: _date(m['period_end']),
      pdfUrl: _str(m['pdf_url']),
    );
  }
}

/// The whole `GET /membership` answer.
class MembershipOverview {
  const MembershipOverview({
    required this.membership,
    this.plans = const [],
    this.weekPass = const WeekPassOffer(),
    this.currencies = const [],
    this.comparisonColumns = const [],
    this.comparisonRows = const [],
    this.requests = const [],
    this.payments = const [],
    this.receipts = const [],
  });

  final MembershipStatus membership;
  final List<PlanOption> plans;
  final WeekPassOffer weekPass;
  final List<CurrencyOption> currencies;
  final List<String> comparisonColumns;
  final List<ComparisonRow> comparisonRows;
  final List<MembershipRequest> requests;
  final List<MembershipSubscription> payments;
  final List<MembershipReceipt> receipts;

  PlanOption? plan(String id) {
    for (final p in plans) {
      if (p.id == id) return p;
    }
    return null;
  }

  factory MembershipOverview.fromMap(Map<String, dynamic> m) {
    final comparison = _map(m['comparison']);
    return MembershipOverview(
      membership: MembershipStatus.fromMap(_map(m['membership'])),
      plans: _list(m['plans']).map(PlanOption.fromMap).toList(),
      weekPass: WeekPassOffer.fromMap(_map(m['week_pass'])),
      currencies: _list(m['currencies'])
          .map((c) => CurrencyOption(
                code: (_str(c['code']) ?? 'NGN').toUpperCase(),
                symbol: _str(c['symbol']) ?? '',
                region: _str(c['region']),
                blurb: _str(c['blurb']),
              ))
          .toList(),
      comparisonColumns: (comparison['columns'] is List ? comparison['columns'] as List : const []).map((e) => e.toString()).toList(),
      comparisonRows: _list(comparison['rows'])
          .map((r) => ComparisonRow(
                _str(r['label']) ?? '',
                (r['values'] is List ? r['values'] as List : const []).map((e) => e.toString()).toList(),
              ))
          .toList(),
      requests: _list(m['requests']).map(MembershipRequest.fromMap).whereType<MembershipRequest>().toList(),
      payments: _list(m['payments']).map(MembershipSubscription.fromMap).whereType<MembershipSubscription>().toList(),
      receipts: _list(m['receipts']).map(MembershipReceipt.fromMap).whereType<MembershipReceipt>().toList(),
    );
  }
}

/// free → Seeker.
String tierLabel(String tier) => switch (tier.toLowerCase()) {
      'free' || 'seeker' || '' => 'Seeker',
      final t => t[0].toUpperCase() + t.substring(1),
    };

const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

/// "11 January 2027" in West Africa Time.
String watLongDate(DateTime d) {
  final w = d.toUtc().add(const Duration(hours: 1));
  return '${w.day} ${_months[w.month - 1]} ${w.year}';
}
