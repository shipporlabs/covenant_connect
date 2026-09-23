/// A Covenant Sound library section, from the real `sound_categories`
/// table (v2 guide §13 "The Covenant Sound"). Real columns: `id`,
/// `name`, `slug`, `blurb`, `icon` (an emoji in every example row),
/// `sort_order`, `active`. This replaces an earlier guess at a
/// `sound_packs` table (member-curated track bundles) that doesn't
/// exist — the real "Packs" concept is just the fixed set of library
/// sections tracks are filed under.
class SoundCategory {
  const SoundCategory({
    required this.id,
    required this.name,
    this.slug,
    this.blurb,
    this.icon,
  });

  final String id;
  final String name;
  final String? slug;
  final String? blurb;
  final String? icon;

  factory SoundCategory.fromMap(Map<String, dynamic> map) => SoundCategory(
        id: map['id'].toString(),
        name: (map['name'] ?? 'Untitled').toString(),
        slug: map['slug'] as String?,
        blurb: map['blurb'] as String?,
        icon: map['icon'] as String?,
      );
}

/// A listening challenge, from the real `sound_challenges` table.
/// Real columns: `id`, `title`, `blurb`, `points_per_day` (default 10),
/// `status` (default `'draft'`), `sort_order`. There is **no**
/// `participant_count` column and **no** `sound_challenge_participants`
/// table — progress is tracked per day in `sound_challenge_progress`
/// (`challenge_id`, `profile_id`, `day_number`, `completed_at`) against
/// the days listed in `sound_challenge_days`. `joined` here means "has
/// at least one completed day", not a separate join/leave state.
class SoundChallenge {
  const SoundChallenge({
    required this.id,
    required this.title,
    this.blurb,
    this.pointsPerDay = 10,
    this.daysCompleted = 0,
    this.joined = false,
  });

  final String id;
  final String title;
  final String? blurb;
  final int pointsPerDay;
  final int daysCompleted;
  final bool joined;

  factory SoundChallenge.fromMap(Map<String, dynamic> map, {int daysCompleted = 0}) => SoundChallenge(
        id: map['id'].toString(),
        title: (map['title'] ?? 'Untitled challenge').toString(),
        blurb: map['blurb'] as String?,
        pointsPerDay: map['points_per_day'] as int? ?? 10,
        daysCompleted: daysCompleted,
        joined: daysCompleted > 0,
      );
}

/// A single reflection left under a sound-teaching detail page, from the
/// real `sound_reflections` table. Real columns: `id`, `content_id`,
/// `profile_id`, `body`, `hidden`, `admin_note`, `created_at`,
/// `updated_at`. `author_name` isn't a column on this table — it has to
/// be resolved separately via `profile_details(profile_id)` if a display
/// name is wanted, which this app doesn't currently do (shows "A
/// member" instead) to avoid an extra round trip per reflection.
class SoundReflection {
  const SoundReflection({
    required this.id,
    required this.body,
    this.hidden = false,
    this.createdAt,
  });

  final String id;
  final String body;
  final bool hidden;
  final DateTime? createdAt;

  factory SoundReflection.fromMap(Map<String, dynamic> map) => SoundReflection(
        id: map['id'].toString(),
        body: (map['body'] ?? '').toString(),
        hidden: map['hidden'] as bool? ?? false,
        createdAt: DateTime.tryParse(map['created_at']?.toString() ?? ''),
      );
}
