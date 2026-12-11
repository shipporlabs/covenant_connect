/// One entry from `GET /api/public/mobile/matches` (mobile API v3.4).
/// `id` is a direct `profiles.id`. A locked card is deliberately thin —
/// only `id`, `locked`, `percent`, `initial`, `photo_url` and
/// `membership_tier` are guaranteed — everything else is only present
/// when [locked] is false (an unlocked card carries "all public profile
/// fields").
///
/// Locked cards can't be opened (v3.4): blur the photo, show the initial
/// and percent only, and offer an Upgrade to `MatchesResult.nextTier`.
class MatchCard {
  const MatchCard({
    required this.id,
    required this.locked,
    this.fullName,
    this.age,
    this.location,
    this.denomination,
    this.photoUrl,
    this.percent,
    this.reasons = const [],
    this.initial,
    this.membershipTier,
    this.isVerified = false,
    this.quote,
  });

  final String id;
  final bool locked;
  final String? fullName;
  final int? age;
  final String? location;
  final String? denomination;

  /// A full `https://…` URL already — **not** a bucket-relative storage
  /// path. `MemberAvatar` detects this shape itself.
  final String? photoUrl;
  final int? percent;
  final List<String> reasons;

  /// Only present on a locked card — a single initial to show instead of
  /// the (blurred) photo.
  final String? initial;

  /// The matched member's own plan (`free`/`silver`/`gold`/`platinum`).
  /// Present on locked and unlocked cards alike in v3.4.
  final String? membershipTier;
  final bool isVerified;

  /// v3.6: the member's quote, shown on the match card.
  final String? quote;

  /// The initial to show on a tile without a photo, or on a locked card.
  String get displayInitial {
    if ((initial ?? '').isNotEmpty) return initial!;
    final n = (fullName ?? '').trim();
    return n.isEmpty ? '?' : n[0].toUpperCase();
  }

  factory MatchCard.fromMap(Map<String, dynamic> map) => MatchCard(
        id: map['id'].toString(),
        locked: map['locked'] as bool? ?? false,
        fullName: map['full_name'] as String?,
        age: (map['age'] as num?)?.toInt(),
        location: map['location'] as String?,
        denomination: map['denomination'] as String?,
        photoUrl: map['photo_url'] as String?,
        percent: (map['percent'] as num?)?.round(),
        // v3.6: each reason is `{ text }`; a plain string is accepted too.
        reasons: (map['reasons'] as List?)
                ?.map((e) => (e is Map ? (e['text'] ?? '') : e).toString())
                .where((e) => e.trim().isNotEmpty)
                .toList() ??
            const [],
        initial: map['initial'] as String?,
        membershipTier: map['membership_tier'] as String?,
        isVerified: map['is_verified'] as bool? ?? false,
        quote: map['quote'] as String?,
      );
}

/// The filters `GET /matches` accepts (v3.4). Every field is optional;
/// the server ignores the ones outside the member's plan and lists them
/// back in `filters_locked`, so the client never has to guess the plan.
///
/// Filter *names* (as used in `allowed_filters`, `filters_applied` and
/// `filters_locked`) are: `gender`, `goal`, `age`, `denomination`,
/// `location`, `timeline`, `values`, `faith_level`, `verified`. `age` is
/// one name covering both `age_min` and `age_max`.
class MatchFilters {
  const MatchFilters({
    this.gender,
    this.goal,
    this.ageMin,
    this.ageMax,
    this.denomination,
    this.location,
    this.timeline,
    this.values = const [],
    this.faithLevel,
    this.verified = false,
  });

  final String? gender;
  final String? goal;
  final int? ageMin;
  final int? ageMax;
  final String? denomination;
  final String? location;
  final String? timeline;
  final List<String> values;
  final String? faithLevel;
  final bool verified;

  static const empty = MatchFilters();

  /// Every filter name in the order the filter sheet shows them.
  static const allNames = ['gender', 'goal', 'age', 'denomination', 'location', 'timeline', 'values', 'faith_level', 'verified'];

  /// The lowest plan that includes a filter, from the v3.4 tier table.
  static String requiredTier(String filterName) {
    switch (filterName) {
      case 'gender':
      case 'goal':
      case 'age':
        return 'free';
      case 'denomination':
      case 'location':
        return 'silver';
      default:
        return 'gold';
    }
  }

  static String label(String filterName) {
    switch (filterName) {
      case 'gender':
        return 'Gender';
      case 'goal':
        return 'Relationship goal';
      case 'age':
        return 'Age';
      case 'denomination':
        return 'Denomination';
      case 'location':
        return 'Location';
      case 'timeline':
        return 'Marriage timeline';
      case 'values':
        return 'Core values';
      case 'faith_level':
        return 'Faith commitment';
      case 'verified':
        return 'Verified only';
      default:
        return filterName.replaceAll('_', ' ');
    }
  }

  /// Names of the filters that currently have a value.
  List<String> get activeNames => [
        if ((gender ?? '').isNotEmpty) 'gender',
        if ((goal ?? '').isNotEmpty) 'goal',
        if (ageMin != null || ageMax != null) 'age',
        if ((denomination ?? '').isNotEmpty) 'denomination',
        if ((location ?? '').isNotEmpty) 'location',
        if ((timeline ?? '').isNotEmpty) 'timeline',
        if (values.isNotEmpty) 'values',
        if ((faithLevel ?? '').isNotEmpty) 'faith_level',
        if (verified) 'verified',
      ];

  bool get isEmpty => activeNames.isEmpty;

  /// A short human summary of one active filter, for the removable chips
  /// above the deck.
  String describe(String filterName) {
    switch (filterName) {
      case 'gender':
        return gender ?? '';
      case 'goal':
        return goal ?? '';
      case 'age':
        if (ageMin != null && ageMax != null) return 'Age $ageMin–$ageMax';
        if (ageMin != null) return 'Age $ageMin+';
        return 'Up to $ageMax';
      case 'denomination':
        return denomination ?? '';
      case 'location':
        return location ?? '';
      case 'timeline':
        return timeline ?? '';
      case 'values':
        return values.join(', ');
      case 'faith_level':
        return faithLevel ?? '';
      case 'verified':
        return 'Verified only';
      default:
        return filterName;
    }
  }

  /// A copy with one filter cleared — used by the chips' remove button.
  MatchFilters without(String filterName) => MatchFilters(
        gender: filterName == 'gender' ? null : gender,
        goal: filterName == 'goal' ? null : goal,
        ageMin: filterName == 'age' ? null : ageMin,
        ageMax: filterName == 'age' ? null : ageMax,
        denomination: filterName == 'denomination' ? null : denomination,
        location: filterName == 'location' ? null : location,
        timeline: filterName == 'timeline' ? null : timeline,
        values: filterName == 'values' ? const [] : values,
        faithLevel: filterName == 'faith_level' ? null : faithLevel,
        verified: filterName == 'verified' ? false : verified,
      );

  /// Query params for `GET /matches`. `values` goes as one
  /// comma-separated param — the guide lists it as a single param name.
  Map<String, String> toQuery() => {
        if ((gender ?? '').isNotEmpty) 'gender': gender!,
        if ((goal ?? '').isNotEmpty) 'goal': goal!,
        if (ageMin != null) 'age_min': ageMin.toString(),
        if (ageMax != null) 'age_max': ageMax.toString(),
        if ((denomination ?? '').isNotEmpty) 'denomination': denomination!,
        if ((location ?? '').trim().isNotEmpty) 'location': location!.trim(),
        if ((timeline ?? '').isNotEmpty) 'timeline': timeline!,
        if (values.isNotEmpty) 'values': values.join(','),
        if ((faithLevel ?? '').isNotEmpty) 'faith_level': faithLevel!,
        if (verified) 'verified': 'true',
      };
}

/// The full response of `GET /api/public/mobile/matches` (v3.4) —
/// `matches` plus the plan/meter/filter fields that decide how to
/// present them.
class MatchesResult {
  const MatchesResult({
    required this.tier,
    this.tierLabel,
    this.reveal,
    this.allowedFilters = const [],
    this.nextTier,
    required this.profileReady,
    required this.verifiedOnly,
    required this.widened,
    required this.total,
    this.revealed = 0,
    this.summary,
    this.filtersApplied = const [],
    this.filtersLocked = const [],
    this.matches = const [],
  });

  /// `free`, `silver`, `gold` or `platinum`.
  final String tier;
  final String? tierLabel;

  /// How many matches are unlocked a day (referral bonuses included).
  /// `null` means Platinum — every match is unlocked.
  final int? reveal;

  /// Filter names this plan can use.
  final List<String> allowedFilters;

  /// The plan an Upgrade button should point to; `null` on Platinum.
  final String? nextTier;

  /// `false` means the member needs to finish their profile before any
  /// matches are computed — `matches` is empty and the screen shows
  /// "Complete your profile to see matches".
  final bool profileReady;

  /// Gold and Platinum only see verified members.
  final bool verifiedOnly;

  /// The server widened the pool today — show "We widened your matches
  /// today".
  final bool widened;
  final int total;
  final int revealed;

  /// Ready-to-show sentence, e.g. "Showing 3 of 299 matches today — your
  /// Seeker plan reveals 3 a day."
  final String? summary;

  /// Filters the server actually applied.
  final List<String> filtersApplied;

  /// Filters sent but ignored because the plan doesn't include them —
  /// show an upgrade prompt for these.
  final List<String> filtersLocked;
  final List<MatchCard> matches;

  bool get isPlatinum => reveal == null || tier == 'platinum';

  String get planName => (tierLabel ?? '').isNotEmpty ? tierLabel! : _titleCase(tier);

  bool canUseFilter(String name) => isPlatinum || allowedFilters.contains(name);

  static String _titleCase(String t) {
    if (t.isEmpty || t == 'free') return 'Seeker';
    return t[0].toUpperCase() + t.substring(1);
  }

  static List<String> _strings(dynamic v) => v is List ? v.map((e) => e.toString()).toList() : const [];

  factory MatchesResult.fromMap(Map<String, dynamic> map) {
    final rawMatches = map['matches'];
    return MatchesResult(
      tier: (map['tier'] ?? 'free').toString(),
      tierLabel: map['tier_label'] as String?,
      reveal: (map['reveal'] as num?)?.toInt(),
      allowedFilters: _strings(map['allowed_filters']),
      nextTier: map['next_tier'] as String?,
      profileReady: map['profile_ready'] as bool? ?? true,
      verifiedOnly: map['verified_only'] as bool? ?? false,
      widened: map['widened'] as bool? ?? false,
      total: (map['total'] as num?)?.toInt() ?? 0,
      revealed: (map['revealed'] as num?)?.toInt() ?? 0,
      summary: map['summary'] as String?,
      filtersApplied: _strings(map['filters_applied']),
      filtersLocked: _strings(map['filters_locked']),
      matches: rawMatches is List
          ? rawMatches.whereType<Map>().map((e) => MatchCard.fromMap(Map<String, dynamic>.from(e))).toList()
          : const [],
    );
  }
}
