/// Covenant Points — screens 56–61. Read from `GET /settings/points`
/// (wallet, monthly_allowance, active_benefits, unlocks, bundles,
/// activity). The guide names those parts but not every field inside
/// them, so parsing accepts the likely spellings, and the unlock list
/// and bundles fall back to the ones in the design when the server
/// doesn't send them.

int? _int(Object? v) {
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v.replaceAll(',', '').trim()) ?? double.tryParse(v)?.toInt();
  return null;
}

int? _first(Map m, List<String> keys) {
  for (final k in keys) {
    final v = _int(m[k]);
    if (v != null) return v;
  }
  return null;
}

String? _str(Map m, List<String> keys) {
  for (final k in keys) {
    final v = m[k];
    if (v != null && v.toString().trim().isNotEmpty) return v.toString();
  }
  return null;
}

DateTime? _date(Map m, List<String> keys) {
  final s = _str(m, keys);
  return s == null ? null : DateTime.tryParse(s);
}

List<Map<String, dynamic>> _list(Object? raw) =>
    raw is List ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [];

/// How long each benefit lasts, for the progress bars (screen 59 note).
Duration? benefitLength(String kind) {
  final k = kind.toLowerCase();
  if (k.contains('intro')) return const Duration(days: 14);
  if (k.contains('spotlight') || k.contains('reveal')) return const Duration(days: 30);
  if (k.contains('boost') || k.contains('viewer') || k.contains('insight')) return const Duration(hours: 24);
  return null;
}

String _labelFor(String kind) {
  final k = kind.toLowerCase();
  if (k.contains('intro')) return 'Warm-intro priority';
  if (k.contains('spotlight') || k.contains('reveal')) return 'Spotlight reveal';
  if (k.contains('viewer') || k.contains('insight')) return 'Viewer insight';
  if (k.contains('boost')) return 'Profile boost';
  if (k.contains('connect')) return 'Extra Pray & Connect';
  if (k.contains('phone')) return 'Phone number shared';
  if (kind.isEmpty) return 'Points';
  final t = kind.replaceAll('_', ' ');
  return t[0].toUpperCase() + t.substring(1);
}

class PointsUnlock {
  const PointsUnlock({required this.kind, required this.label, required this.cost, this.blurb, this.shortLabel});
  final String kind;
  final String label;
  final int cost;
  final String? blurb;

  /// The wallet's "Spend your Points" list uses shorter names.
  final String? shortLabel;

  String get listLabel => shortLabel ?? label;

  bool get isPhone => kind.contains('phone');
  bool get isSpotlight => kind.contains('spotlight') || kind.contains('reveal');
  bool get isIntro => kind.contains('intro');

  static const defaults = [
    PointsUnlock(kind: 'phone_exchange', label: 'Share phone number', cost: 60, blurb: 'Both of you must accept'),
    PointsUnlock(
        kind: 'extra_connect',
        label: 'Extra Pray & Connect',
        shortLabel: 'Extra Pray & Connect today',
        cost: 15,
        blurb: 'One more request today'),
    PointsUnlock(kind: 'spotlight_reveal', label: 'Early Spotlight reveal', cost: 25, blurb: 'See a Spotlight for 30 days'),
    PointsUnlock(kind: 'profile_boost', label: '24-hour profile boost', cost: 50, blurb: 'Top of matches for a day'),
    PointsUnlock(kind: 'viewer_insight', label: '24-hour viewer insight', cost: 35, blurb: 'See everyone who viewed you'),
    PointsUnlock(kind: 'intro_priority', label: 'Warm-intro priority', cost: 100, blurb: 'Front of the queue for 14 days'),
  ];

  static PointsUnlock? fromMap(Map<String, dynamic> m) {
    final kind = _str(m, ['kind', 'key', 'id', 'type']) ?? '';
    final cost = _first(m, ['cost', 'points', 'price', 'amount']);
    if (kind.isEmpty || cost == null) return null;
    return PointsUnlock(
      kind: kind,
      label: _str(m, ['label', 'title', 'name']) ?? _labelFor(kind),
      cost: cost,
      blurb: _str(m, ['blurb', 'description', 'subtitle']),
    );
  }
}

class PointsBenefit {
  const PointsBenefit({required this.kind, required this.label, this.cost, this.startedAt, this.endsAt});
  final String kind;
  final String label;
  final int? cost;
  final DateTime? startedAt;
  final DateTime? endsAt;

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

  /// Share of the benefit still to run (the lime part of the bar).
  double get remainingFraction {
    final end = endsAt;
    if (end == null) return 1;
    final start = startedAt ?? (benefitLength(kind) == null ? null : end.subtract(benefitLength(kind)!));
    if (start == null) return 1;
    final total = end.difference(start).inSeconds;
    if (total <= 0) return 0;
    return (end.difference(DateTime.now()).inSeconds / total).clamp(0.0, 1.0);
  }

  factory PointsBenefit.fromMap(Map<String, dynamic> m) {
    final kind = _str(m, ['kind', 'type', 'key']) ?? '';
    return PointsBenefit(
      kind: kind,
      label: _str(m, ['label', 'title', 'name']) ?? _labelFor(kind),
      cost: _first(m, ['cost', 'points', 'spent']),
      startedAt: _date(m, ['started_at', 'starts_at', 'created_at', 'purchased_at']),
      endsAt: _date(m, ['expires_at', 'ends_at', 'ended_at', 'until']),
    );
  }
}

class PointsBundle {
  const PointsBundle({required this.id, required this.points, required this.price, this.currency = 'NGN', this.tagline, this.popular = false});
  final String id;
  final int points;
  final int price;
  final String currency;
  final String? tagline;
  final bool popular;

  static const defaults = [
    PointsBundle(id: '80', points: 80, price: 2200, tagline: 'Starter'),
    PointsBundle(id: '240', points: 240, price: 6000, tagline: 'Most popular · 9% extra', popular: true),
    PointsBundle(id: '500', points: 500, price: 11500, tagline: 'Best value · 15% extra'),
    PointsBundle(id: '1000', points: 1000, price: 21000, tagline: 'For the long journey'),
  ];

  static PointsBundle? fromMap(Map<String, dynamic> m) {
    final points = _first(m, ['points', 'credits', 'amount_points']);
    if (points == null) return null;
    var price = _first(m, ['price', 'amount', 'price_ngn', 'naira']);
    final kobo = _first(m, ['price_kobo', 'amount_kobo']);
    if (price == null && kobo != null) price = kobo ~/ 100;
    if (price == null) return null;
    final bonus = _first(m, ['bonus_percent', 'extra_percent', 'bonus']);
    var tag = _str(m, ['tagline', 'label', 'description', 'subtitle']);
    final popular = m['popular'] == true || m['most_popular'] == true || (tag ?? '').toLowerCase().contains('popular');
    if (tag == null && bonus != null && bonus > 0) tag = '$bonus% extra';
    return PointsBundle(
      id: _str(m, ['bundle', 'id', 'key']) ?? '$points',
      points: points,
      price: price,
      currency: _str(m, ['currency']) ?? 'NGN',
      tagline: tag,
      popular: popular,
    );
  }
}

class PointsActivity {
  const PointsActivity({required this.label, required this.amount, required this.at});
  final String label;
  final int amount;
  final DateTime at;

  bool get earned => amount > 0;

  static PointsActivity? fromMap(Map<String, dynamic> m) {
    var amount = _first(m, ['amount', 'delta', 'points', 'change', 'credits']);
    if (amount == null) return null;
    final dir = (_str(m, ['direction', 'type', 'entry_type']) ?? '').toLowerCase();
    if (amount > 0 && (dir == 'debit' || dir == 'spend' || dir == 'spent')) amount = -amount;
    final kind = _str(m, ['kind', 'reason', 'source']) ?? '';
    var label = _str(m, ['label', 'description', 'title', 'note']);
    if (label == null) {
      final k = kind.toLowerCase();
      if (k.contains('purchase') || k.contains('bought') || k.contains('buy')) {
        label = 'Bought $amount Points';
      } else if (k.contains('monthly') || k.contains('allowance') || k.contains('membership')) {
        label = 'Monthly Points';
      } else {
        label = _labelFor(kind);
      }
    }
    return PointsActivity(label: label, amount: amount, at: _date(m, ['created_at', 'at', 'date']) ?? DateTime.now());
  }
}

class PointsWallet {
  const PointsWallet({
    required this.total,
    this.fromPlan,
    this.bought,
    this.planName,
    this.unlocks = PointsUnlock.defaults,
    this.active = const [],
    this.ended = const [],
    this.bundles = PointsBundle.defaults,
    this.activity = const [],
  });

  final int total;
  final int? fromPlan;
  final int? bought;
  final String? planName;
  final List<PointsUnlock> unlocks;
  final List<PointsBenefit> active;
  final List<PointsBenefit> ended;
  final List<PointsBundle> bundles;
  final List<PointsActivity> activity;

  /// "50 from Silver · 270 bought"
  String? get breakdown {
    final parts = <String>[
      if (fromPlan != null && fromPlan! > 0) '$fromPlan from ${planName ?? 'your plan'}',
      if (bought != null && bought! > 0) '$bought bought',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  PointsUnlock? unlockFor(String kindPart) {
    for (final u in unlocks) {
      if (u.kind.contains(kindPart)) return u;
    }
    return null;
  }

  static PointsWallet fromSection(Map<String, dynamic> map, {String? planName}) {
    final wallet = map['wallet'] is Map ? Map<String, dynamic>.from(map['wallet'] as Map) : <String, dynamic>{};
    final allowance = map['monthly_allowance'];
    final total = _first(wallet, ['total', 'balance', 'points']) ?? _first(map, ['balance', 'total', 'points_balance']) ?? 0;
    final fromPlan = _first(wallet, ['monthly', 'monthly_balance', 'allowance', 'membership', 'membership_balance', 'subscription']) ??
        (allowance is Map ? _first(allowance, ['remaining', 'balance']) : null);
    final bought = _first(wallet, ['purchased', 'bought', 'purchased_balance', 'topup', 'paid']);
    final tier = _str(wallet, ['tier', 'plan']) ?? (allowance is Map ? _str(allowance, ['tier', 'plan']) : null);

    final unlocks = _list(map['unlocks']).map(PointsUnlock.fromMap).whereType<PointsUnlock>().toList();
    final bundles = _list(map['bundles']).map(PointsBundle.fromMap).whereType<PointsBundle>().toList();
    final benefits = [
      ..._list(map['active_benefits']).map(PointsBenefit.fromMap),
    ];
    final ended = [
      ..._list(map['recently_ended'] ?? map['ended_benefits'] ?? map['past_benefits']).map(PointsBenefit.fromMap),
      ...benefits.where((b) => !b.isActive),
    ];
    final activity = _list(map['activity']).map(PointsActivity.fromMap).whereType<PointsActivity>().toList()
      ..sort((a, b) => b.at.compareTo(a.at));

    return PointsWallet(
      total: total,
      fromPlan: fromPlan,
      bought: bought,
      planName: _planName(tier) ?? planName,
      unlocks: unlocks.isEmpty ? PointsUnlock.defaults : unlocks,
      active: benefits.where((b) => b.isActive).toList(),
      ended: ended,
      bundles: bundles.isEmpty ? PointsBundle.defaults : bundles,
      activity: activity,
    );
  }

  static String? _planName(String? tier) {
    if (tier == null || tier.isEmpty) return null;
    final t = tier.toLowerCase();
    if (t == 'free' || t == 'seeker') return 'Seeker';
    return t[0].toUpperCase() + t.substring(1);
  }
}

/// What screen 61 shows after a Paystack purchase.
class PointsPurchase {
  const PointsPurchase({required this.points, this.paid, this.currency = 'NGN', this.receipt, this.newBalance, this.email});
  final int points;
  final int? paid;
  final String currency;
  final String? receipt;
  final int? newBalance;
  final String? email;
}

/// ₦6,000
String formatNaira(int amount, {String currency = 'NGN'}) {
  final digits = amount.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write(',');
    buf.write(digits[i]);
  }
  final symbol = currency.toUpperCase() == 'NGN' ? '₦' : '${currency.toUpperCase()} ';
  return '${amount < 0 ? '-' : ''}$symbol$buf';
}

/// 1,000
String formatCount(int n) => formatNaira(n, currency: '').replaceFirst(' ', '');

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "20 Sep 2026", or "Yesterday" / "Today" when [relative].
String formatDay(DateTime d, {bool relative = false}) {
  final local = d.toLocal();
  if (relative) {
    final now = DateTime.now();
    final days = DateTime(now.year, now.month, now.day).difference(DateTime(local.year, local.month, local.day)).inDays;
    if (days == 0) return 'Today';
    if (days == 1) return 'Yesterday';
  }
  return '${local.day} ${_months[local.month - 1]} ${local.year}';
}
