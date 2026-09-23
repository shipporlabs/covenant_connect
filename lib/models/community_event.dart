/// UI-facing event shape used by EventsScreen/EventDetailScreen.
/// `EventsRepository` adapts the real `community_events` row (v2 guide
/// §13 "Community" → `community_events`) into this. Real columns:
/// `id`, `type`, `premium`, `title`, `body`, `date_label`, `time_label`,
/// `host`, `sort_order`, `format` (`'virtual'`/`'in_person'`, default
/// `'virtual'`), `starts_at`, `ends_at`, `location`, `join_url`,
/// `details`, `capacity`, `allowed_tiers`, `cover_image_url`,
/// `cover_image_path`, `speakers` (jsonb array), `status`
/// (`scheduled`/`completed`/`cancelled`), plus wrap-up/recording fields
/// once an event has happened. This replaces an earlier, incorrect
/// guess at `host_name`/`format_label`/`is_online`/`description` columns
/// that don't exist on the real table.
class CommunityEvent {
  const CommunityEvent({
    required this.id,
    required this.title,
    required this.dateLabel,
    required this.location,
    this.rsvped = false,
    this.spacesLeft,
    this.avatarSeed = 0,
    this.coverStoragePath,
    this.coverUrl,
    this.hostName,
    this.formatLabel,
    this.description,
    this.isOnline = false,
    this.isLive = false,
    this.speakers = const [],
    this.attendingCount,
    this.startsAt,
    this.status = 'scheduled',
    this.joinUrl,
  });

  final String id;
  final String title;

  /// `community_events.date_label` — pre-formatted by the backend
  /// (e.g. "Sat, Jan 25"), not derived from `starts_at` client-side.
  final String dateLabel;
  final String location;
  final bool rsvped;
  final int? spacesLeft;
  final int avatarSeed;

  /// Path inside the `event-media` bucket (`cover_image_path`), if set.
  final String? coverStoragePath;

  /// `cover_image_url` — a direct URL fallback when no storage path is
  /// set (both columns exist on the real table).
  final String? coverUrl;

  /// `community_events.host` (a free-text name, not a profile link).
  final String? hostName;

  /// Composed client-side from `type` + `time_label` for display — there
  /// is no single `format_label` column on the real table.
  final String? formatLabel;

  /// `details` if present, else `body` (both are free text; `details`
  /// reads as the longer/optional description in the example rows).
  final String? description;

  /// Derived from `format == 'virtual'` — there is no `is_online`
  /// boolean column.
  final bool isOnline;
  final bool isLive;
  final List<EventSpeaker> speakers;
  final int? attendingCount;
  final DateTime? startsAt;

  /// `scheduled`, `completed` or `cancelled`.
  final String status;
  final String? joinUrl;
}

class EventSpeaker {
  const EventSpeaker({required this.name, this.role, this.bio, this.avatarStoragePath});

  final String name;
  final String? role;
  final String? bio;
  final String? avatarStoragePath;

  /// The v2 guide confirms `speakers` is a jsonb array on
  /// `community_events` but doesn't document each entry's shape (every
  /// example row so far has `speakers: []`). Keeping the same
  /// `name`/`role`/`bio`/`avatar_path` guess as before — adjust here if
  /// a populated row shows a different shape.
  factory EventSpeaker.fromMap(Map<String, dynamic> map) => EventSpeaker(
        name: (map['name'] ?? 'Speaker').toString(),
        role: map['role'] as String?,
        bio: map['bio'] as String?,
        avatarStoragePath: map['avatar_path'] as String?,
      );
}
