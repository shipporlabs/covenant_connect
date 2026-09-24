/// One entry from `GET /api/public/mobile/matches` (v3 mobile API
/// guide). This replaces the earlier `SpotlightCandidate` shape entirely
/// — the v3 guide confirms `id` is a direct `profiles.id` (no opaque
/// "candidate key" indirection, and no `spotlight_candidate_details()`/
/// `spotlight_resolve_candidate()` resolution step needed before opening
/// a profile). A locked card is deliberately thin — only `id`, `locked`,
/// `percent`, `initial` and `photo_url` are guaranteed — everything else
/// is only present when [locked] is false.
class MatchCard {
  const MatchCard({
    required this.id,
    required this.locked,
    this.fullName,
    this.age,
    this.location,
    this.photoUrl,
    this.percent,
    this.reasons = const [],
    this.initial,
    this.membershipTier,
  });

  final String id;
  final bool locked;
  final String? fullName;
  final int? age;
  final String? location;

  /// A full `https://…` URL already — **not** a bucket-relative storage
  /// path (confirmed by the guide's own example rows). Render with
  /// `MemberAvatar`, which now detects this shape itself.
  final String? photoUrl;
  final int? percent;
  final List<String> reasons;

  /// Only present on a locked card — a single initial to show instead of
  /// the (blurred) photo.
  final String? initial;

  /// Only present on a locked card — the tier that would unlock it, used
  /// for the "Upgrade" prompt copy.
  final String? membershipTier;

  factory MatchCard.fromMap(Map<String, dynamic> map) => MatchCard(
        id: map['id'].toString(),
        locked: map['locked'] as bool? ?? false,
        fullName: map['full_name'] as String?,
        age: map['age'] as int?,
        location: map['location'] as String?,
        photoUrl: map['photo_url'] as String?,
        percent: map['percent'] as int?,
        reasons: (map['reasons'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        initial: map['initial'] as String?,
        membershipTier: map['membership_tier'] as String?,
      );
}

/// The full response of `GET /api/public/mobile/matches` — `matches`
/// plus the meter/state fields that decide how to present them.
class MatchesResult {
  const MatchesResult({
    required this.tier,
    this.tierLabel,
    this.reveal,
    required this.profileReady,
    required this.verifiedOnly,
    required this.widened,
    required this.total,
    this.matches = const [],
  });

  final String tier;
  final String? tierLabel;

  /// How many matches are unlocked today — `null` means Platinum, i.e.
  /// every match in [matches] is unlocked regardless of `locked`.
  final int? reveal;

  /// `false` means the member needs to finish their profile before any
  /// matches are computed — show that prompt instead of an empty deck.
  final bool profileReady;
  final bool verifiedOnly;
  final bool widened;
  final int total;
  final List<MatchCard> matches;

  factory MatchesResult.fromMap(Map<String, dynamic> map) => MatchesResult(
        tier: (map['tier'] ?? 'seeker').toString(),
        tierLabel: map['tier_label'] as String?,
        reveal: map['reveal'] as int?,
        profileReady: map['profile_ready'] as bool? ?? true,
        verifiedOnly: map['verified_only'] as bool? ?? false,
        widened: map['widened'] as bool? ?? false,
        total: map['total'] as int? ?? 0,
        matches: (map['matches'] as List?)?.map((e) => MatchCard.fromMap(Map<String, dynamic>.from(e as Map))).toList() ?? const [],
      );
}
