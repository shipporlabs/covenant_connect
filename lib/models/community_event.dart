/// UI-facing event shape used by EventsScreen. `fromBackend` adapts the
/// real `community_events` row (+ RSVP status + `event_rsvp_board()`
/// counts) into this — see EventsRepository for the mapping, and treat
/// the raw column names there as the part to verify against
/// `src/integrations/supabase/types.ts`.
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
}
