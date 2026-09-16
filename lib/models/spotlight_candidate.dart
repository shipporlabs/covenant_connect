/// A single entry from `spotlight_candidates()` — the day's curated match
/// deck. This is deliberately a different shape from `Profile`: the
/// guide describes a "progressive reveal" (`spotlight_candidate_details`,
/// `spotlight_resolve_candidate`), which strongly suggests the initial
/// deck entry is a teaser (name/age/city/tags) and fuller detail is
/// fetched per-candidate as the member engages with it.
///
/// `key` (not a raw profile id) is what you pass to
/// `spotlight_candidate_details` / `spotlight_resolve_candidate` — treat
/// it as an opaque token from the backend, not something to construct
/// yourself.
class SpotlightCandidate {
  SpotlightCandidate({
    required this.key,
    this.profileId,
    this.name,
    this.age,
    this.location,
    this.maritalStatus,
    this.isVerified = false,
    this.tags = const [],
    this.photoUrl,
  });

  final String key;
  final String? profileId;
  final String? name;
  final int? age;
  final String? location;
  final String? maritalStatus;
  final bool isVerified;
  final List<String> tags;
  final String? photoUrl;

  factory SpotlightCandidate.fromMap(Map<String, dynamic> map) => SpotlightCandidate(
        key: (map['key'] ?? map['candidate_key'] ?? map['id']).toString(),
        profileId: map['profile_id']?.toString(),
        name: map['name'] as String?,
        age: map['age'] as int?,
        location: map['location'] as String?,
        maritalStatus: map['marital_status'] as String?,
        isVerified: map['is_verified'] as bool? ?? false,
        tags: (map['tags'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        photoUrl: map['photo_url'] as String?,
      );
}
