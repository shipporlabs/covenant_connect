import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/community_event.dart';

/// Community & content (§2, §4: `event_rsvp_board`).
///
/// Column names assumed for `community_events`: `id`, `title`,
/// `starts_at` (timestamptz), `location`, `cover_path`, `capacity`.
/// Verify against `src/integrations/supabase/types.ts` and adjust
/// `_formatDate`/the map lookups below if they differ — nothing outside
/// this file needs to change since screens consume `CommunityEvent`.
class EventsRepository {
  SupabaseClient get _client => Supabase.instance.client;

  Future<List<CommunityEvent>> upcomingEvents() async {
    final userId = _client.auth.currentUser?.id;

    final events = await _client
        .from('community_events')
        .select()
        .gte('starts_at', DateTime.now().toUtc().toIso8601String())
        .order('starts_at');

    final myRsvps = userId == null
        ? <String>{}
        : {
            for (final row in await _client.from('event_rsvps').select('event_id').eq('user_id', userId))
              row['event_id'].toString(),
          };

    final result = <CommunityEvent>[];
    for (final row in (events as List).cast<Map<String, dynamic>>()) {
      final eventId = row['id'].toString();
      int? spacesLeft;
      try {
        final board = await _client.rpc('event_rsvp_board', params: {'event_id': eventId});
        final boardMap = Map<String, dynamic>.from(board as Map);
        spacesLeft = boardMap['spaces_left'] as int?;
      } catch (_) {
        // Uncapped event, or the function isn't reachable for this row —
        // fall back to no badge rather than blocking the list.
      }

      result.add(CommunityEvent(
        id: eventId,
        title: row['title'] as String? ?? 'Untitled event',
        dateLabel: _formatDate(row['starts_at']),
        location: row['location'] as String? ?? '',
        rsvped: myRsvps.contains(eventId),
        spacesLeft: spacesLeft,
        coverStoragePath: row['cover_path'] as String?,
      ));
    }
    return result;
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
