import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/community_event.dart';

/// Community & content (§2, §4: `event_rsvp_board`).
///
/// Column names assumed for `community_events`: `id`, `title`,
/// `starts_at` (timestamptz), `location`, `cover_path`, `capacity`, plus
/// `host_name`, `format_label` (e.g. "Online · link on RSVP"),
/// `description`, `is_online`, `speakers` (jsonb array) — the last five
/// were added for the event-detail/RSVP-confirmation designs and are not
/// in the original guide's description of this table. Verify against
/// `src/integrations/supabase/types.ts` and adjust `_formatDate`/the map
/// lookups below if they differ — nothing outside this file needs to
/// change since screens consume `CommunityEvent`.
class EventsRepository {
  SupabaseClient get _client => Supabase.instance.client;

  Future<List<CommunityEvent>> upcomingEvents() async {
    final userId = _client.auth.currentUser?.id;

    final events = await _client
        .from('community_events')
        .select()
        .gte('starts_at', DateTime.now().toUtc().subtract(const Duration(hours: 3)).toIso8601String())
        .order('starts_at');

    final myRsvps = userId == null
        ? <String>{}
        : {
            for (final row in await _client.from('event_rsvps').select('event_id').eq('user_id', userId))
              row['event_id'].toString(),
          };

    final result = <CommunityEvent>[];
    for (final row in (events as List).cast<Map<String, dynamic>>()) {
      result.add(await _mapRow(row, myRsvps));
    }
    return result;
  }

  /// The "Past" tab — events that already started, most recent first.
  /// Same shape as `upcomingEvents`, just the inverse date filter.
  Future<List<CommunityEvent>> pastEvents() async {
    final userId = _client.auth.currentUser?.id;
    final events = await _client
        .from('community_events')
        .select()
        .lt('starts_at', DateTime.now().toUtc().subtract(const Duration(hours: 3)).toIso8601String())
        .order('starts_at', ascending: false)
        .limit(30);

    final myRsvps = userId == null
        ? <String>{}
        : {
            for (final row in await _client.from('event_rsvps').select('event_id').eq('user_id', userId))
              row['event_id'].toString(),
          };

    final result = <CommunityEvent>[];
    for (final row in (events as List).cast<Map<String, dynamic>>()) {
      result.add(await _mapRow(row, myRsvps));
    }
    return result;
  }

  Future<CommunityEvent> eventDetails(String eventId) async {
    final userId = _client.auth.currentUser?.id;
    final row = await _client.from('community_events').select().eq('id', eventId).single();
    final rsvped = userId == null
        ? false
        : (await _client.from('event_rsvps').select('event_id').eq('event_id', eventId).eq('user_id', userId))
            .isNotEmpty;
    return _mapRow(Map<String, dynamic>.from(row), rsvped ? {eventId} : {});
  }

  Future<CommunityEvent> _mapRow(Map<String, dynamic> row, Set<String> myRsvps) async {
    final eventId = row['id'].toString();
    int? spacesLeft;
    int? attendingCount;
    try {
      final board = await _client.rpc('event_rsvp_board', params: {'event_id': eventId});
      final boardMap = Map<String, dynamic>.from(board as Map);
      spacesLeft = boardMap['spaces_left'] as int?;
      attendingCount = boardMap['attending_count'] as int? ?? boardMap['rsvp_count'] as int?;
    } catch (_) {
      // Uncapped event, or the function isn't reachable for this row —
      // fall back to no badge/count rather than blocking the screen.
    }

    final startsAt = DateTime.tryParse(row['starts_at']?.toString() ?? '');
    final speakersRaw = row['speakers'];
    final speakers = speakersRaw is List
        ? speakersRaw.map((s) => EventSpeaker.fromMap(Map<String, dynamic>.from(s as Map))).toList()
        : <EventSpeaker>[];

    return CommunityEvent(
      id: eventId,
      title: row['title'] as String? ?? 'Untitled event',
      dateLabel: _formatDate(row['starts_at']),
      location: row['location'] as String? ?? '',
      rsvped: myRsvps.contains(eventId),
      spacesLeft: spacesLeft,
      coverStoragePath: row['cover_path'] as String?,
      hostName: row['host_name'] as String?,
      formatLabel: row['format_label'] as String?,
      description: row['description'] as String?,
      isOnline: row['is_online'] as bool? ?? false,
      isLive: startsAt != null &&
          DateTime.now().toUtc().isAfter(startsAt.toUtc()) &&
          DateTime.now().toUtc().isBefore(startsAt.toUtc().add(const Duration(hours: 2))),
      speakers: speakers,
      attendingCount: attendingCount,
      startsAt: startsAt,
    );
  }

  Future<void> rsvp(String eventId) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw StateError('No signed-in user.');
    await _client.from('event_rsvps').insert({'event_id': eventId, 'user_id': userId});
  }

  Future<void> cancelRsvp(String eventId) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw StateError('No signed-in user.');
    await _client.from('event_rsvps').delete().eq('event_id', eventId).eq('user_id', userId);
  }

  /// Attendee avatars strip on the RSVP-confirmed screen — assumes
  /// `event_rsvps` rows are directly readable (at least a limited set)
  /// for members who've RSVPed themselves. Falls back to an empty list
  /// on any RLS/error rather than blocking the confirmation screen.
  Future<List<String>> attendeeUserIds(String eventId, {int limit = 6}) async {
    try {
      final rows = await _client.from('event_rsvps').select('user_id').eq('event_id', eventId).limit(limit);
      return (rows as List).map((r) => r['user_id'].toString()).toList();
    } catch (_) {
      return const [];
    }
  }

  static String _formatDate(dynamic value) {
    final date = DateTime.tryParse(value.toString());
    if (date == null) return '';
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final local = date.toLocal();
    final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final ampm = local.hour < 12 ? 'AM' : 'PM';
    return '${days[local.weekday - 1]} ${local.day} ${months[local.month - 1]} · $hour12:$minute $ampm';
  }
}
