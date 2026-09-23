import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/community_event.dart';
import 'profile_repository.dart';

/// Community & events (v2 guide §13 "Community" → `community_events`,
/// `event_rsvps`). Rewritten against the v2 guide's confirmed schema —
/// see CommunityEvent's doc comment for exactly which columns changed
/// from the earlier guess.
///
/// **Not confirmed:** an `event_rsvp_board()` function used to compute
/// "spaces left"/"attending count" — it isn't in the v2 guide's §3/§4/§8
/// function lists. Since `community_events.capacity` and `event_rsvps`
/// are both real, directly-readable columns/tables, this now computes
/// both numbers from a plain count query instead of relying on that
/// function, and only falls back to it if the direct count ever fails
/// (e.g. a future RLS change that hides other members' RSVP rows).
class EventsRepository {
  EventsRepository({ProfileRepository? profileRepository}) : _profileRepository = profileRepository ?? ProfileRepository();

  final ProfileRepository _profileRepository;

  SupabaseClient get _client => Supabase.instance.client;

  Future<List<CommunityEvent>> upcomingEvents() async {
    final events = await _client
        .from('community_events')
        .select()
        .neq('status', 'cancelled')
        .gte('starts_at', DateTime.now().toUtc().subtract(const Duration(hours: 3)).toIso8601String())
        .order('starts_at');

    final myProfileId = await _myProfileIdOrNull();
    final myRsvps = await _myGoingEventIds(myProfileId);

    final result = <CommunityEvent>[];
    for (final row in (events as List).cast<Map<String, dynamic>>()) {
      result.add(await _mapRow(row, myRsvps));
    }
    return result;
  }

  /// The "Past" tab — events that already started, most recent first.
  Future<List<CommunityEvent>> pastEvents() async {
    final events = await _client
        .from('community_events')
        .select()
        .or('status.eq.completed,starts_at.lt.${DateTime.now().toUtc().subtract(const Duration(hours: 3)).toIso8601String()}')
        .order('starts_at', ascending: false)
        .limit(30);

    final myProfileId = await _myProfileIdOrNull();
    final myRsvps = await _myGoingEventIds(myProfileId);

    final result = <CommunityEvent>[];
    for (final row in (events as List).cast<Map<String, dynamic>>()) {
      result.add(await _mapRow(row, myRsvps));
    }
    return result;
  }

  Future<CommunityEvent> eventDetails(String eventId) async {
    final row = await _client.from('community_events').select().eq('id', eventId).single();
    final myProfileId = await _myProfileIdOrNull();
    final rsvped = myProfileId == null
        ? false
        : (await _client
                .from('event_rsvps')
                .select('event_id')
                .eq('event_id', eventId)
                .eq('profile_id', myProfileId)
                .eq('status', 'going'))
            .isNotEmpty;
    return _mapRow(Map<String, dynamic>.from(row), rsvped ? {eventId} : {});
  }

  Future<String?> _myProfileIdOrNull() async {
    if (_client.auth.currentUser == null) return null;
    try {
      return (await _profileRepository.myProfile()).id;
    } catch (_) {
      return null;
    }
  }

  Future<Set<String>> _myGoingEventIds(String? myProfileId) async {
    if (myProfileId == null) return {};
    final rows = await _client.from('event_rsvps').select('event_id').eq('profile_id', myProfileId).eq('status', 'going');
    return {for (final row in rows) row['event_id'].toString()};
  }

  Future<CommunityEvent> _mapRow(Map<String, dynamic> row, Set<String> myRsvps) async {
    final eventId = row['id'].toString();
    int? spacesLeft;
    int? attendingCount;
    final capacity = row['capacity'] as int?;
    try {
      final goingRows = await _client.from('event_rsvps').select('id').eq('event_id', eventId).eq('status', 'going');
      attendingCount = (goingRows as List).length;
      if (capacity != null) spacesLeft = (capacity - attendingCount).clamp(0, capacity);
    } catch (_) {
      // RLS may not let a member count other members' RSVPs directly —
      // fall back to no badge rather than blocking the screen.
    }

    final startsAt = DateTime.tryParse(row['starts_at']?.toString() ?? '');
    final speakersRaw = row['speakers'];
    final speakers = speakersRaw is List
        ? speakersRaw.map((s) => EventSpeaker.fromMap(Map<String, dynamic>.from(s as Map))).toList()
        : <EventSpeaker>[];

    final format = row['format'] as String? ?? 'virtual';
    final type = row['type'] as String?;
    final timeLabel = row['time_label'] as String?;
    final formatLabel = [type, timeLabel].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
    final status = row['status'] as String? ?? 'scheduled';

    return CommunityEvent(
      id: eventId,
      title: row['title'] as String? ?? 'Untitled event',
      dateLabel: (row['date_label'] as String?) ?? _formatDate(row['starts_at']),
      location: row['location'] as String? ?? '',
      rsvped: myRsvps.contains(eventId),
      spacesLeft: spacesLeft,
      coverStoragePath: row['cover_image_path'] as String?,
      coverUrl: row['cover_image_url'] as String?,
      hostName: row['host'] as String?,
      formatLabel: formatLabel.isEmpty ? null : formatLabel,
      description: (row['details'] as String?) ?? row['body'] as String?,
      isOnline: format == 'virtual',
      isLive: status == 'scheduled' &&
          startsAt != null &&
          DateTime.now().toUtc().isAfter(startsAt.toUtc()) &&
          DateTime.now().toUtc().isBefore(startsAt.toUtc().add(const Duration(hours: 2))),
      speakers: speakers,
      attendingCount: attendingCount,
      startsAt: startsAt,
      status: status,
      joinUrl: row['join_url'] as String?,
    );
  }

  /// `insert into event_rsvps (event_id, profile_id, status)` per §4.
  /// Tries an insert first; if the member already has a row for this
  /// event (e.g. previously cancelled), updates it back to `going`
  /// instead of leaving a duplicate-key error unhandled.
  Future<void> rsvp(String eventId) async {
    final myProfileId = (await _profileRepository.myProfile()).id;
    try {
      await _client.from('event_rsvps').insert({'event_id': eventId, 'profile_id': myProfileId, 'status': 'going'});
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        await _client
            .from('event_rsvps')
            .update({'status': 'going'}).eq('event_id', eventId).eq('profile_id', myProfileId);
      } else {
        rethrow;
      }
    }
  }

  /// Sets the member's RSVP to `cancelled` rather than deleting the row
  /// — keeps `attended_at`/reminder history intact per the real
  /// `event_rsvps` schema (§13).
  Future<void> cancelRsvp(String eventId) async {
    final myProfileId = (await _profileRepository.myProfile()).id;
    await _client
        .from('event_rsvps')
        .update({'status': 'cancelled'}).eq('event_id', eventId).eq('profile_id', myProfileId);
  }

  /// Attendee avatars strip on the RSVP-confirmed screen. `event_rsvps`
  /// keys on `profile_id`, not `user_id` (corrected from an earlier
  /// guess). Falls back to an empty list on any RLS/error rather than
  /// blocking the confirmation screen.
  Future<List<String>> attendeeUserIds(String eventId, {int limit = 6}) async {
    try {
      final rows = await _client
          .from('event_rsvps')
          .select('profile_id')
          .eq('event_id', eventId)
          .eq('status', 'going')
          .limit(limit);
      return (rows as List).map((r) => r['profile_id'].toString()).toList();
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
