/// Mirrors the `profiles` table as described in §2 of the integration
/// guide. The guide points at `src/integrations/supabase/types.ts` in the
/// web repo as the authoritative column list — treat this class as a
/// best-effort model built from the guide's prose description, and
/// regenerate/adjust it once you have read access to that file.
///
/// Every field is nullable except the ones the guide calls out as always
/// present (`id`, `userId`) — `profile_details()` strips contact fields
/// for tiers that haven't unlocked them, so most of this can legitimately
/// come back null for someone else's profile.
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
    this.maritalStatus,
    this.goal,
    this.timeline,
    this.approach,
    this.values = const [],
    this.interests = const [],
    this.traits = const [],
    this.membershipTier,
    this.isVerified = false,
    this.photoUrl,
    this.preferredMinAge,
    this.preferredMaxAge,
    this.lastActive,
  });

  final String id;
  final String userId;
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
  final String? maritalStatus;
  final String? goal;
  final String? timeline;
  final String? approach;
  final List<String> values;
  final List<String> interests;
  final List<String> traits;

  /// One of: seeker, silver, gold, platinum (read the exact strings from
  /// `platform_settings`/the backend rather than hard-coding a mapping).
  final String? membershipTier;
  final bool isVerified;

  /// Storage path inside `profile-photos`, not a URL — always resolve
  /// through SignedUrlCache before rendering.
  final String? photoUrl;
  final int? preferredMinAge;
  final int? preferredMaxAge;
  final DateTime? lastActive;

  factory Profile.fromMap(Map<String, dynamic> map) {
    List<String> asStringList(dynamic value) {
      if (value == null) return const [];
      if (value is List) return value.map((e) => e.toString()).toList();
      return const [];
    }

    return Profile(
      id: map['id'].toString(),
      userId: map['user_id'].toString(),
      name: map['name'] as String?,
      contactEmail: map['contact_email'] as String?,
      phone: map['phone'] as String?,
      whatsapp: map['whatsapp'] as String?,
      instagram: map['instagram'] as String?,
      age: map['age'] as int?,
      gender: map['gender'] as String?,
      location: map['location'] as String?,
      denomination: map['denomination'] as String?,
      churchRole: map['church_role'] as String?,
      profession: map['profession'] as String?,
      maritalStatus: map['marital_status'] as String?,
      goal: map['goal'] as String?,
      timeline: map['timeline'] as String?,
      approach: map['approach'] as String?,
      values: asStringList(map['values']),
      interests: asStringList(map['interests']),
      traits: asStringList(map['traits']),
      membershipTier: map['membership_tier'] as String?,
      isVerified: map['is_verified'] as bool? ?? false,
      photoUrl: map['photo_url'] as String?,
      preferredMinAge: map['preferred_min_age'] as int?,
      preferredMaxAge: map['preferred_max_age'] as int?,
      lastActive: map['last_active'] != null ? DateTime.tryParse(map['last_active'].toString()) : null,
    );
  }

  String get displayTier => membershipTier == null
      ? 'Seeker'
      : membershipTier![0].toUpperCase() + membershipTier!.substring(1).toLowerCase();
}
