/// UI-facing event shape used by EventsScreen/EventDetailScreen.
/// `EventsRepository` adapts the real `community_events` row (+ RSVP
/// status + `event_rsvp_board()` counts) into this — treat the raw
/// column names there as the part to verify against
/// `src/integrations/supabase/types.ts`.
///
/// `hostName`, `formatLabel`, `description`, `isOnline`, `isLive`,
/// `speakers`, and `attendingCount` are new fields added for the
/// "6-events" / "event detail" / "rsvp-confirmed" designs, which show
/// far more detail than the original list-only screen. None of these
/// were in the original integration guide's description of
/// `community_events` — they're assumed additional columns
/// (`host_name`, `format_label`, `description`, `is_online`, `speakers`
/// jsonb) plus a `attending_count` derived from `event_rsvp_board()`.
/// See BACKEND_INTEGRATION.md.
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
    this.hostName,
    this.formatLabel,
    this.description,
    this.isOnline = false,
    this.isLive = false,
    this.speakers = const [],
    this.attendingCount,
    this.startsAt,
  });

  final String id;
  final String title;
  final String dateLabel;
  final String location;
  final bool rsvped;
  final int? spacesLeft;
  final int avatarSeed;

  /// Path inside the `event-media` bucket, if the event has a cover
  /// image — resolve through SignedUrlCache, fall back to
  /// AvatarPlaceholder when null.
  final String? coverStoragePath;

  final String? hostName;
  final String? formatLabel;
  final String? description;
  final bool isOnline;
  final bool isLive;
  final List<EventSpeaker> speakers;
  final int? attendingCount;
  final DateTime? startsAt;
}

class EventSpeaker {
  const EventSpeaker({required this.name, this.role, this.bio, this.avatarStoragePath});

  final String name;
  final String? role;
  final String? bio;
  final String? avatarStoragePath;

  factory EventSpeaker.fromMap(Map<String, dynamic> map) => EventSpeaker(
        name: (map['name'] ?? 'Speaker').toString(),
        role: map['role'] as String?,
        bio: map['bio'] as String?,
        avatarStoragePath: map['avatar_path'] as String?,
      );
}
