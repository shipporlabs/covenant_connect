/// Mirrors the real `profiles` table per the v2 integration guide
/// (§13 "Member identity" → `profiles`). Field names below are the
/// **Dart-side** (camelCase) names used throughout the UI — `fromMap`
/// is what actually maps them onto the real column names, which differ
/// from the Dart names in several places (e.g. `full_name`, not `name`;
/// `core_values`, not `values`). Keeping the Dart-side names stable
/// means screens didn't need touching when the real schema turned out
/// to differ from the earlier guess — only this file's `fromMap`
/// changed.
///
/// `profile_details()` strips contact fields for tiers that haven't
/// unlocked them (§5 "Visibility": email/Instagram from Silver,
/// phone/WhatsApp from Gold; pastor fields are never shown to other
/// members) — most of this can legitimately come back null for someone
/// else's profile, which is why almost everything but `id`/`userId` is
/// nullable.
class Profile {
  Profile({
    required this.id,
    required this.userId,
    this.name,
    this.contactEmail,
    this.phone,
    this.whatsapp,
    this.instagram,
    this.age,
    this.gender,
    this.location,
    this.denomination,
    this.churchRole,
    this.profession,
    this.education,
    this.maritalStatus,
    this.goal,
    this.timeline,
    this.approach,
    this.loveLanguage,
    this.accountability,
    this.faithLevel,
    this.headline,
    this.quote,
    this.genotype,
    this.values = const [],
    this.interests = const [],
    this.traits = const [],
    this.practices = const [],
    this.lifestyle = const [],
    this.membershipTier,
    this.isVerified = false,
    this.isPremium = false,
    this.isStaff = false,
    this.photoUrl,
    this.preferredMinAge,
    this.preferredMaxAge,
    this.lastActive,
    this.createdAt,
    this.soundGenres = const [],
    this.soundArtists = const [],
    this.soundSignature,
    this.soundMood,
    this.sharedPhone,
    this.isTeam = false,
  });

  final String id;
  final String userId;

  /// Maps onto `profiles.full_name`.
  final String? name;
  final String? contactEmail;
  final String? phone;
  final String? whatsapp;
  final String? instagram;
  final int? age;
  final String? gender;
  final String? location;
  final String? denomination;
  final String? churchRole;
  final String? profession;
  final String? education;
  final String? maritalStatus;
  final String? goal;
  final String? timeline;
  final String? approach;
  final String? loveLanguage;
  final String? accountability;
  final String? faithLevel;
  final String? headline;
  final String? quote;

  /// `AA`, `AS`, `AC`, `SS`, `SC`, `CC` — never shown unless the member
  /// chose to state it; never inferred.
  final String? genotype;

  /// Maps onto `profiles.core_values`.
  final List<String> values;
  final List<String> interests;
  final List<String> traits;
  final List<String> practices;
  final List<String> lifestyle;

  /// One of: seeker, silver, gold, platinum (§9's `subscriptions.tier`
  /// values; `profiles.membership_tier` defaults to `'free'` until the
  /// first checkout completes — treat `'free'` the same as `seeker` for
  /// display).
  final String? membershipTier;
  final bool isVerified;
  final bool isPremium;
  final bool isStaff;

  /// A full `https://…` URL already, **not** a bucket-relative storage
  /// path — confirmed by the v3 mobile API guide's example rows
  /// (`"photo_url":"https://…"`) and matches the v2 guide's own
  /// common-writes note that upload stores "the signed link" here
  /// directly. `MemberAvatar` detects this shape itself, so it's safe to
  /// pass this straight through as `storagePath` everywhere in the app.
  final String? photoUrl;

  /// Maps onto `profiles.match_age_min` / `match_age_max`.
  final int? preferredMinAge;
  final int? preferredMaxAge;

  /// Maps onto `profiles.last_seen_at`.
  final DateTime? lastActive;

  /// v3.6: "Member since" on the profile overview.
  final DateTime? createdAt;

  /// v3.6 "Their sound" (screen 10).
  final List<String> soundGenres;
  final List<String> soundArtists;
  final String? soundSignature;
  final String? soundMood;

  /// v3.6 §4.5: the other member's number once a Contact Exchange is
  /// accepted.
  final String? sharedPhone;

  /// v3.7: staff and advisors appear in Browse all with a "Team" badge.
  final bool isTeam;

  factory Profile.fromMap(Map<String, dynamic> map) {
    List<String> asStringList(dynamic value) {
      if (value == null) return const [];
      if (value is List) return value.map((e) => e.toString()).toList();
      return const [];
    }

    return Profile(
      id: map['id'].toString(),
      userId: (map['user_id'] ?? '').toString(),
      name: map['full_name'] as String?,
      contactEmail: map['contact_email'] as String?,
      phone: map['phone'] as String?,
      whatsapp: map['whatsapp'] as String?,
      instagram: map['instagram'] as String?,
      age: (map['age'] as num?)?.toInt(),
      gender: map['gender'] as String?,
      location: map['location'] as String?,
      denomination: map['denomination'] as String?,
      churchRole: map['church_role'] as String?,
      profession: map['profession'] as String?,
      education: map['education'] as String?,
      maritalStatus: map['marital_status'] as String?,
      goal: map['goal'] as String?,
      timeline: map['timeline'] as String?,
      approach: map['approach'] as String?,
      loveLanguage: map['love_language'] as String?,
      accountability: map['accountability'] as String?,
      faithLevel: map['faith_level'] as String?,
      headline: map['headline'] as String?,
      quote: map['quote'] as String?,
      genotype: map['genotype'] as String?,
      values: asStringList(map['core_values']),
      interests: asStringList(map['interests']),
      traits: asStringList(map['traits']),
      practices: asStringList(map['practices']),
      lifestyle: asStringList(map['lifestyle']),
      membershipTier: map['membership_tier'] as String?,
      isVerified: map['is_verified'] as bool? ?? false,
      isPremium: map['is_premium'] as bool? ?? false,
      isStaff: map['is_staff'] as bool? ?? false,
      photoUrl: map['photo_url'] as String?,
      preferredMinAge: map['match_age_min'] as int?,
      preferredMaxAge: map['match_age_max'] as int?,
      lastActive: map['last_seen_at'] != null ? DateTime.tryParse(map['last_seen_at'].toString()) : null,
      createdAt: map['created_at'] != null ? DateTime.tryParse(map['created_at'].toString()) : null,
      soundGenres: asStringList(map['sound_genres']),
      soundArtists: asStringList(map['sound_artists']),
      soundSignature: map['sound_signature'] as String?,
      soundMood: map['sound_mood'] as String?,
      sharedPhone: map['shared_phone'] is String ? map['shared_phone'] as String : null,
      isTeam: map['is_staff'] == true || map['is_advisor'] == true,
    );
  }

  String get displayTier {
    final tier = (membershipTier == null || membershipTier == 'free') ? 'seeker' : membershipTier!;
    return tier[0].toUpperCase() + tier.substring(1).toLowerCase();
  }
}
