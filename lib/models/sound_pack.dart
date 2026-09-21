/// A themed bundle of worship tracks/teachings, from an assumed
/// `sound_packs` table — not in the original guide's description of
/// Covenant Sound (§2 only mentions `sound_content`, `sound_likes`,
/// `sound_saves`, `sound_reflections`). Verify against
/// `src/integrations/supabase/types.ts`.
class SoundPack {
  const SoundPack({
    required this.id,
    required this.title,
    this.subtitle,
    this.trackCount,
    this.coverStoragePath,
  });

  final String id;
  final String title;
  final String? subtitle;
  final int? trackCount;
  final String? coverStoragePath;

  factory SoundPack.fromMap(Map<String, dynamic> map) => SoundPack(
        id: map['id'].toString(),
        title: (map['title'] ?? 'Untitled pack').toString(),
        subtitle: map['subtitle'] as String?,
        trackCount: map['track_count'] as int?,
        coverStoragePath: map['cover_path'] as String?,
      );
}

/// A community listening/reading challenge, from an assumed
/// `sound_challenges` table — same "not in the original guide" caveat.
/// `joined` is derived client-side from an assumed `sound_challenge_participants`
/// table.
class SoundChallenge {
  const SoundChallenge({
    required this.id,
    required this.title,
    this.description,
    this.participantCount,
    this.joined = false,
  });

  final String id;
  final String title;
  final String? description;
  final int? participantCount;
  final bool joined;

  factory SoundChallenge.fromMap(Map<String, dynamic> map, {bool joined = false}) => SoundChallenge(
        id: map['id'].toString(),
        title: (map['title'] ?? 'Untitled challenge').toString(),
        description: map['description'] as String?,
        participantCount: map['participant_count'] as int?,
        joined: joined,
      );
}

/// A single reflection left under a sound-teaching detail page, from
/// `sound_reflections` (already written to by SoundRepository.addReflection;
/// this is the read side, added for the detail-page reflections thread).
class SoundReflection {
  const SoundReflection({
    required this.id,
    required this.body,
    this.authorName,
    this.createdAt,
  });

  final String id;
  final String body;
  final String? authorName;
  final DateTime? createdAt;

  factory SoundReflection.fromMap(Map<String, dynamic> map) => SoundReflection(
        id: map['id'].toString(),
        body: (map['body'] ?? '').toString(),
        authorName: map['author_name'] as String?,
        createdAt: DateTime.tryParse(map['created_at']?.toString() ?? ''),
      );
}
