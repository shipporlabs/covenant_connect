import '../models/event.dart';
import '../services/public_api_client.dart';

/// Events — mobile API v4.3.
class EventsRepository {
  EventsRepository({PublicApiClient? apiClient}) : _api = apiClient ?? PublicApiClient();

  final PublicApiClient _api;

  /// §2 — live, upcoming and the 20 newest past events in one call.
  Future<EventsOverview> overview({bool mine = false}) async {
    final r = await _api.get('/api/public/mobile/events', query: {if (mine) 'mine': '1'});
    return EventsOverview.fromMap(r);
  }

  /// §3 — one layer, paged. Returns the events and whether more exist.
  Future<({List<AppEvent> events, bool hasMore})> layer(String layer, {int offset = 0, int limit = 20, bool mine = false}) async {
    final r = await _api.get('/api/public/mobile/events', query: {
      'layer': layer,
      'offset': '$offset',
      'limit': '$limit',
      if (mine) 'mine': '1',
    });
    final events = (r['events'] is List ? r['events'] as List : const [])
        .whereType<Map>()
        .map((e) => AppEvent.fromMap(Map<String, dynamic>.from(e)))
        .toList();
    return (events: events, hasMore: r['has_more'] == true);
  }

  /// §4 — 404 `not_found` when the event was removed.
  Future<AppEvent> event(String id) async {
    final Map<String, dynamic> r;
    try {
      r = await _api.get('/api/public/mobile/events', query: {'id': id});
    } on PublicEndpointNotExposedException catch (e) {
      // A JSON 404 (code not_found) means the event was removed; a bare 404
      // means the website hasn't been published with v4.3 yet.
      if (e.serverError != null) throw EventRsvpException('not_found', 'This event is no longer available.');
      rethrow;
    }
    final e = r['event'];
    if (e is! Map) throw EventRsvpException('not_found', 'This event is no longer available.');
    return AppEvent.fromMap(Map<String, dynamic>.from(e));
  }

  /// §5 — going / maybe / not_going / waitlist / cancelled. Returns what was
  /// actually saved (a waitlist request can come back as going) and the
  /// refreshed event. Refusals throw [EventRsvpException], which carries
  /// the current event when the server sent it.
  Future<({String saved, AppEvent? event})> answer(String eventId, String status) async {
    try {
      final r = await _api.post('/api/public/mobile/events', {'event_id': eventId, 'status': status});
      final e = r['event'];
      return (
        saved: (r['saved'] ?? status).toString(),
        event: e is Map ? AppEvent.fromMap(Map<String, dynamic>.from(e)) : null,
      );
    } on PublicEndpointNotExposedException {
      throw EventRsvpException('not_found', 'This event is no longer available.');
    } on PublicApiException catch (e) {
      final ev = e.data?['event'];
      final code = e.code ?? (e.statusCode == 404 ? 'not_found' : (e.errorCode ?? 'rejected'));
      throw EventRsvpException(
        code,
        code == 'not_found' ? 'This event is no longer available.' : (e.message ?? 'That answer could not be saved.'),
        event: ev is Map ? AppEvent.fromMap(Map<String, dynamic>.from(ev)) : null,
      );
    }
  }
}

/// §5 refusals: tier_locked, premium_only, suspended, not_found,
/// event_full, event_closed, event_cancelled, already_going, rejected.
class EventRsvpException implements Exception {
  EventRsvpException(this.code, this.message, {this.event});
  final String code;
  final String message;
  final AppEvent? event;

  bool get needsUpgrade => code == 'tier_locked' || code == 'premium_only';

  @override
  String toString() => message;
}
