/// Covenant Points — mobile API v3.9. Everything comes from
/// `GET /settings/points` (§2): wallet, monthly_allowance,
/// active_benefits, unlocks, bundles, activity, usage, purchases.
/// Prices and wording come from the server; the lists below are only a
/// fallback for when the section can't be read.

int? _int(Object? v) {
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v.replaceAll(',', '').trim()) ?? double.tryParse(v)?.toInt();
  return null;
}

String? _str(Object? v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}

DateTime? _date(Object? v) => _str(v) == null ? null : DateTime.tryParse(v.toString());

List<Map<String, dynamic>> _list(Object? raw) =>
    raw is List ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [];

Map<String, dynamic> _map(Object? raw) => raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};

/// How long each extra lasts (v3.9 §6).
Duration? benefitLength(String kind) => switch (kind) {
      'intro_priority' => const Duration(days: 14),
      'spotlight_reveal' => const Duration(days: 30),
      'profile_boost' || 'viewer_insight' || 'extra_connect' => const Duration(hours: 24),
      _ => null,
    };

/// Short names used on the wallet, benefits and activity screens.
String shortLabelFor(String kind) => switch (kind) {
      'phone_exchange' => 'Share phone number',
      'chat_unlock' => 'Chat extras',
      'extra_connect' => 'Extra Pray & Connect',
      'spotlight_reveal' => 'Spotlight reveal',
      'profile_boost' => 'Profile boost',
      'viewer_insight' => 'Viewer insight',
      'intro_priority' => 'Warm-intro priority',
      _ => kind.isEmpty ? 'Points' : (kind[0].toUpperCase() + kind.substring(1)).replaceAll('_', ' '),
    };

class PointsUnlock {
  const PointsUnlock({required this.kind, required this.label, required this.cost, this.blurb});
  final String kind;
  final String label;
  final int cost;
  final String? blurb;

  /// Need somewhere else in the app to be bought (§6.2, §6.3, §6.1 target).
  bool get isPhone => kind == 'phone_exchange';
  bool get isChatUnlock => kind == 'chat_unlock';
  bool get isSpotlight => kind == 'spotlight_reveal';

  /// Bought straight from the Points screens with `POST /settings/points`.
  bool get buyableHere => !isPhone && !isChatUnlock && !isSpotlight;

  static const defaults = [
    PointsUnlock(kind: 'phone_exchange', label: 'Share phone number', cost: 60, blurb: 'Both of you must accept'),
    PointsUnlock(kind: 'chat_unlock', label: 'Chat extras', cost: 40, blurb: 'Reactions, read receipts and typing in one chat'),
    PointsUnlock(kind: 'extra_connect', label: 'Extra Pray & Connect', cost: 15, blurb: 'One more request today'),
    PointsUnlock(kind: 'spotlight_reveal', label: 'Early Spotlight reveal', cost: 25, blurb: 'See a Spotlight for 30 days'),
    PointsUnlock(kind: 'profile_boost', label: '24-hour profile boost', cost: 50, blurb: 'Top of matches for a day'),
    PointsUnlock(kind: 'viewer_insight', label: '24-hour viewer insight', cost: 35, blurb: 'See everyone who viewed you'),
    PointsUnlock(kind: 'intro_priority', label: 'Warm-intro priority', cost: 100, blurb: 'Front of the queue for 14 days'),
  ];

  static PointsUnlock? fromMap(Map<String, dynamic> m) {
    final kind = _str(m['kind']);
    final cost = _int(m['cost']);
    if (kind == null || cost == null) return null;
    return PointsUnlock(kind: kind, label: _str(m['label']) ?? shortLabelFor(kind), cost: cost, blurb: _str(m['blurb']));
  }
}

class PointsBenefit {
  const PointsBenefit({required this.kind, this.targetId, this.cost, this.endsAt});
  final String kind;
  final String? targetId;
  final int? cost;
  final DateTime? endsAt;

  String get label => shortLabelFor(kind);
  bool get isActive => endsAt == null || endsAt!.isAfter(DateTime.now());

  String get leftLabel {
    final end = endsAt;
    if (end == null) return 'Active';
    final left = end.difference(DateTime.now());
    if (left.isNegative) return 'Ended';
    if (left.inDays >= 2) return '${left.inDays} days left';
    if (left.inHours >= 1) return '${left.inHours} ${left.inHours == 1 ? 'hour' : 'hours'} left';
    return '${left.inMinutes.clamp(1, 59)} min left';
  }

  /// Share still to run (the lime part of the bar).
  double get remainingFraction {
    final end = endsAt;
    final length = benefitLength(kind);
    if (end == null || length == null) return 1;
    return (end.difference(DateTime.now()).inSeconds / length.inSeconds).clamp(0.0, 1.0);
  }

  factory PointsBenefit.fromMap(Map<String, dynamic> m, {int? cost}) => PointsBenefit(
        kind: _str(m['kind']) ?? '',
        targetId: _str(m['target_id']),
        cost: cost,
        endsAt: _date(m['expires_at']),
      );
}

class PointsBundle {
  const PointsBundle({
    required this.id,
    required this.points,
    required this.ngnMinor,
    this.usdMinor,
    this.tagline,
    this.best = false,
  });

  /// starter / regular / plus / max (v3.9 §3).
  final String id;
  final int points;
  final int ngnMinor;
  final int? usdMinor;
  final String? tagline;
  final bool best;

  int? minorFor(String currency) => currency == 'USD' ? usdMinor : ngnMinor;

  static const defaults = [
    PointsBundle(id: 'starter', points: 50, ngnMinor: 100000, usdMinor: 150, tagline: 'Try one unlock'),
    PointsBundle(id: 'regular', points: 150, ngnMinor: 250000, usdMinor: 350, tagline: 'Most popular', best: true),
    PointsBundle(id: 'plus', points: 400, ngnMinor: 600000, usdMinor: 800, tagline: 'Better value'),
    PointsBundle(id: 'max', points: 1000, ngnMinor: 1250000, usdMinor: 1600, tagline: 'Best value'),
  ];

  static PointsBundle? fromMap(Map<String, dynamic> m) {
    final id = _str(m['id']);
    final points = _int(m['credits']);
    final ngn = _int(m['ngn']);
    if (id == null || points == null || ngn == null) return null;
    return PointsBundle(
      id: id,
      points: points,
      ngnMinor: ngn,
      usdMinor: _int(m['usd']),
      tagline: _str(m['tagline']),
      best: m['best'] == true,
    );
  }
}

class PointsActivity {
  const PointsActivity({required this.label, required this.delta, required this.kind, required this.at, this.balanceAfter});
  final String label;
  final int delta;

  /// purchase, allowance, reward, refund, admin, spend.
  final String kind;
  final DateTime at;
  final int? balanceAfter;

  bool get earned => delta > 0;

  static PointsActivity? fromMap(Map<String, dynamic> m) {
    final delta = _int(m['delta']);
    if (delta == null) return null;
    final kind = _str(m['kind']) ?? (delta > 0 ? 'purchase' : 'spend');
    return PointsActivity(
      label: _str(m['reason']) ?? (delta > 0 ? 'Points added' : 'Points spent'),
      delta: delta,
      kind: kind,
      at: _date(m['created_at']) ?? DateTime.now(),
      balanceAfter: _int(m['balance_after']),
    );
  }

  /// The extra this spend line bought, from its ready-made reason.
  String? get spentOnKind {
    if (kind != 'spend') return null;
    final r = label.toLowerCase();
    if (r.contains('boost')) return 'profile_boost';
    if (r.contains('views') || r.contains('viewer') || r.contains('likes')) return 'viewer_insight';
    if (r.contains('warm-intro') || r.contains('warm intro')) return 'intro_priority';
    if (r.contains('spotlight')) return 'spotlight_reveal';
    if (r.contains('pray & connect') || r.contains('pray and connect')) return 'extra_connect';
    return null;
  }
}

/// One row of `purchases` (§9.1).
class PointsPayment {
  const PointsPayment({
    required this.reference,
    required this.credits,
    required this.currency,
    required this.amountMinor,
    required this.status,
    required this.at,
  });
  final String reference;
  final int credits;
  final String currency;
  final int amountMinor;
  final String status;
  final DateTime at;

  bool get paid => status == 'paid';
  bool get failed => status == 'failed';

  static PointsPayment? fromMap(Map<String, dynamic> m) {
    final credits = _int(m['credits']);
    if (credits == null) return null;
    return PointsPayment(
      reference: _str(m['reference']) ?? '',
      credits: credits,
      currency: _str(m['currency']) ?? 'NGN',
      amountMinor: _int(m['amount_minor']) ?? ((_int(m['amount']) ?? 0) * 100),
      status: (_str(m['status']) ?? 'pending').toLowerCase(),
      at: _date(m['granted_at']) ?? _date(m['created_at']) ?? DateTime.now(),
    );
  }
}

class PointsWallet {
  const PointsWallet({
    required this.total,
    this.allowanceBalance,
    this.purchasedBalance,
    this.monthlyAllowance,
    this.planName,
    this.unlocks = PointsUnlock.defaults,
    this.active = const [],
    this.ended = const [],
    this.bundles = PointsBundle.defaults,
    this.activity = const [],
    this.lifetimePurchased,
    this.lifetimeSpent,
    this.payments = const [],
  });

  final int total;

  /// This month's plan Points still unused — spent first, don't carry over.
  final int? allowanceBalance;

  /// Bought, earned and refunded Points — never expire.
  final int? purchasedBalance;

  /// Seeker 0, Silver 50, Gold 150, Platinum 400.
  final int? monthlyAllowance;
  final String? planName;
  final List<PointsUnlock> unlocks;
  final List<PointsBenefit> active;
  final List<PointsBenefit> ended;
  final List<PointsBundle> bundles;
  final List<PointsActivity> activity;
  final int? lifetimePurchased;
  final int? lifetimeSpent;
  final List<PointsPayment> payments;

  /// "45 from Silver · 40 bought"
  String? get breakdown {
    final parts = <String>[
      if ((allowanceBalance ?? 0) > 0) '$allowanceBalance from ${planName ?? 'your plan'}',
      if ((purchasedBalance ?? 0) > 0) '$purchasedBalance bought',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  /// "{left} of {monthly} plan Points left this month" (§8).
  String? get allowanceLine {
    final monthly = monthlyAllowance;
    if (monthly == null || monthly <= 0) return null;
    return '${allowanceBalance ?? 0} of $monthly plan Points left this month';
  }

  PointsUnlock? unlock(String kind) {
    for (final u in unlocks) {
      if (u.kind == kind) return u;
    }
    for (final u in PointsUnlock.defaults) {
      if (u.kind == kind) return u;
    }
    return null;
  }

  int costOf(String kind) => unlock(kind)?.cost ?? 0;

  /// Hide the buy button for an extra already running (except extra_connect).
  bool isRunning(String kind) => kind != 'extra_connect' && active.any((b) => b.kind == kind && b.isActive);

  static PointsWallet fromSection(Map<String, dynamic> map, {String? planName}) {
    final wallet = _map(map['wallet']);
    final usage = _map(map['usage']);
    final unlocksRaw = _list(map['unlocks']).map(PointsUnlock.fromMap).whereType<PointsUnlock>().toList();
    final unlocks = unlocksRaw.isEmpty ? PointsUnlock.defaults : unlocksRaw;
    int? costFor(String kind) {
      for (final u in unlocks) {
        if (u.kind == kind) return u.cost;
      }
      return null;
    }

    final active = _list(map['active_benefits'])
        .map((m) => PointsBenefit.fromMap(m, cost: costFor(_str(m['kind']) ?? '')))
        .where((b) => b.isActive)
        .toList()
      ..sort((a, b) => (a.endsAt ?? DateTime(9999)).compareTo(b.endsAt ?? DateTime(9999)));

    final bundles = _list(map['bundles']).map(PointsBundle.fromMap).whereType<PointsBundle>().toList();
    final activity = _list(map['activity']).map(PointsActivity.fromMap).whereType<PointsActivity>().toList()
      ..sort((a, b) => b.at.compareTo(a.at));

    // "Recently ended": spends in the activity whose time has run out.
    final now = DateTime.now();
    final ended = <PointsBenefit>[];
    for (final a in activity) {
      final kind = a.spentOnKind;
      final length = kind == null ? null : benefitLength(kind);
      if (kind == null || length == null) continue;
      final end = a.at.add(length);
      if (end.isBefore(now) && now.difference(end).inDays <= 60) {
        ended.add(PointsBenefit(kind: kind, cost: -a.delta, endsAt: end));
      }
      if (ended.length >= 6) break;
    }

    final payments = _list(map['purchases']).map(PointsPayment.fromMap).whereType<PointsPayment>().toList();

    return PointsWallet(
      total: _int(wallet['total']) ?? 0,
      allowanceBalance: _int(wallet['allowance_balance']),
      purchasedBalance: _int(wallet['purchased_balance']),
      monthlyAllowance: _int(map['monthly_allowance']),
      planName: planName,
      unlocks: unlocks,
      active: active,
      ended: ended,
      bundles: bundles.isEmpty ? PointsBundle.defaults : bundles,
      activity: activity,
      lifetimePurchased: _int(usage['lifetime_purchased']),
      lifetimeSpent: _int(usage['lifetime_spent']),
      payments: payments,
    );
  }
}

/// `payment` from `GET /checkout-status?reference=` (§4.3).
class PaymentCheck {
  const PaymentCheck({required this.status, this.credits, this.currency, this.amountMinor, this.walletTotal, this.reference});

  /// paid / pending / failed / missing.
  final String status;
  final int? credits;
  final String? currency;
  final int? amountMinor;
  final int? walletTotal;
  final String? reference;

  bool get paid => status == 'paid';
  bool get failed => status == 'failed';
  bool get settled => status != 'pending';

  static PaymentCheck fromStatus(Map<String, dynamic> map) {
    final p = map['payment'];
    final wallet = _map(map['wallet']);
    if (p is! Map) return PaymentCheck(status: 'missing', walletTotal: _int(wallet['total']));
    final payment = Map<String, dynamic>.from(p);
    final raw = (_str(payment['status']) ?? 'pending').toLowerCase();
    final status = payment['paid'] == true || raw == 'paid' || raw == 'active' ? 'paid' : (raw == 'failed' ? 'failed' : 'pending');
    return PaymentCheck(
      status: status,
      credits: _int(payment['credits']),
      currency: _str(payment['currency']),
      amountMinor: _int(payment['amount_minor']),
      walletTotal: _int(wallet['total']),
      reference: _str(payment['reference']),
    );
  }
}

/// What screen 61 shows after a paid purchase.
class PointsPurchase {
  const PointsPurchase({required this.points, this.paidMinor, this.currency = 'NGN', this.receipt, this.newBalance, this.email});
  final int points;
  final int? paidMinor;
  final String currency;
  final String? receipt;
  final int? newBalance;
  final String? email;
}

String _group(int n) {
  final digits = n.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write(',');
    buf.write(digits[i]);
  }
  return '${n < 0 ? '−' : ''}$buf';
}

/// 1,000 (with a real minus sign for negatives).
String formatCount(int n) => _group(n);

/// Amounts arrive in the smallest unit (kobo, cents): ₦2,500 / $3.50.
String formatMoney(int minor, String currency) {
  if (currency.toUpperCase() == 'USD') {
    final dollars = minor ~/ 100;
    final cents = (minor % 100).toString().padLeft(2, '0');
    return '\$${_group(dollars)}.$cents';
  }
  final whole = minor ~/ 100;
  final symbol = currency.toUpperCase() == 'NGN' ? '₦' : '${currency.toUpperCase()} ';
  return '$symbol${_group(whole)}';
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// Dates in West Africa Time (UTC+1, no daylight saving), as v3.9 asks.
DateTime toWat(DateTime d) => d.toUtc().add(const Duration(hours: 1));

/// "20 Sep 2026", or "Yesterday" / "Today" when [relative].
String formatDay(DateTime d, {bool relative = false}) {
  final w = toWat(d);
  if (relative) {
    final now = toWat(DateTime.now());
    final days = DateTime(now.year, now.month, now.day).difference(DateTime(w.year, w.month, w.day)).inDays;
    if (days == 0) return 'Today';
    if (days == 1) return 'Yesterday';
  }
  return '${w.day} ${_months[w.month - 1]} ${w.year}';
}

/// "Active until 11 Dec, 10:20" (WAT).
String formatUntil(DateTime d) {
  final w = toWat(d);
  final hh = w.hour.toString().padLeft(2, '0');
  final mm = w.minute.toString().padLeft(2, '0');
  return 'Active until ${w.day} ${_months[w.month - 1]}, $hh:$mm';
}
