/// Events — mobile API v4.3. The server decides each event's layer
/// (upcoming / live / past) and state; the app only reads them.

int? _int(Object? v) {
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v);
  return null;
}

String? _str(Object? v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}

DateTime? _date(Object? v) => _str(v) == null ? null : DateTime.tryParse(v.toString());

Map<String, dynamic> _map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

List<Map<String, dynamic>> _list(Object? v) =>
    v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [];

class EventSpeaker {
  const EventSpeaker({required this.name, this.role, this.bio, this.photoUrl});
  final String name;
  final String? role;
  final String? bio;
  final String? photoUrl;
}

/// §6 — whether this member's plan may sign up.
class EventAccess {
  const EventAccess({this.allowed = true, this.code, this.message, this.allowedLabel});
  final bool allowed;

  /// tier_locked / premium_only.
  final String? code;
  final String? message;

  /// "All members", "Gold & Platinum members".
  final String? allowedLabel;
}

class EventSeats {
  const EventSeats({this.limit, this.spotsLeft, this.full = false});
  final int? limit;
  final int? spotsLeft;
  final bool full;
}

class MyRsvp {
  const MyRsvp({required this.status, this.label, this.waitlistPosition, this.attended = false});

  /// going / maybe / not_going / waitlist.
  final String status;
  final String? label;
  final int? waitlistPosition;
  final bool attended;
}

/// §5 — which answer buttons to show.
class RsvpOptions {
  const RsvpOptions({
    this.open = false,
    this.closedReason,
    this.canGo = false,
    this.canMaybe = false,
    this.canJoinWaitlist = false,
    this.canClear = false,
  });
  final bool open;
  final String? closedReason;
  final bool canGo;
  final bool canMaybe;
  final bool canJoinWaitlist;
  final bool canClear;
}

/// §7 — never stored, only shown to members who are going.
class EventJoin {
  const EventJoin({this.url, this.openNow = false, this.hint});
  final String? url;
  final bool openNow;
  final String? hint;
}

class EventReplay {
  const EventReplay({required this.url, this.youtubeId, this.thumbnailUrl});
  final String url;
  final String? youtubeId;
  final String? thumbnailUrl;

  /// Opens the YouTube app when installed, the browser otherwise.
  String get watchUrl => youtubeId == null ? url : 'https://www.youtube.com/watch?v=$youtubeId';
}

class EventCalendar {
  const EventCalendar({this.title, this.googleUrl});
  final String? title;
  final String? googleUrl;
}

/// One event — a card from the lists, or the full event from `?id=`.
class AppEvent {
  const AppEvent({
    required this.id,
    required this.layer,
    required this.state,
    required this.title,
    this.stateLabel,
    this.type,
    this.summary,
    this.details,
    this.host,
    this.premium = false,
    this.format = 'virtual',
    this.formatLabel,
    this.online = true,
    this.coverImageUrl,
    this.startsAt,
    this.endsAt,
    this.dateLabel,
    this.timeLabel,
    this.whenLabel,
    this.startsInMinutes,
    this.location,
    this.whereLabel,
    this.speakers = const [],
    this.access = const EventAccess(),
    this.seats,
    this.goingCount,
    this.myRsvp,
    this.rsvp = const RsvpOptions(),
    this.join = const EventJoin(),
    this.replay,
    this.webUrl,
    this.waitlistCount,
    this.wrapUp,
    this.calendar,
  });

  final String id;

  /// upcoming / live / past.
  final String layer;

  /// scheduled / live / ended / completed / cancelled.
  final String state;
  final String? stateLabel;
  final String title;
  final String? type;
  final String? summary;
  final String? details;
  final String? host;
  final bool premium;

  /// in_person / zoom / google_meet / virtual.
  final String format;
  final String? formatLabel;
  final bool online;
  final String? coverImageUrl;
  final DateTime? startsAt;
  final DateTime? endsAt;
  final String? dateLabel;
  final String? timeLabel;
  final String? whenLabel;
  final int? startsInMinutes;
  final String? location;
  final String? whereLabel;
  final List<EventSpeaker> speakers;
  final EventAccess access;
  final EventSeats? seats;
  final int? goingCount;
  final MyRsvp? myRsvp;
  final RsvpOptions rsvp;
  final EventJoin join;
  final EventReplay? replay;
  final String? webUrl;
  final int? waitlistCount;
  final String? wrapUp;
  final EventCalendar? calendar;

  bool get isLive => layer == 'live';
  bool get isUpcoming => layer == 'upcoming';
  bool get isPast => layer == 'past';
  bool get isCancelled => state == 'cancelled';
  bool get isGoing => myRsvp?.status == 'going';
  bool get onWaitlist => myRsvp?.status == 'waitlist';

  /// Shown as the format line: "Google Meet", "In person".
  String get formatText => formatLabel ?? (online ? 'Online' : 'In person');

  factory AppEvent.fromMap(Map<String, dynamic> m) {
    final access = _map(m['access']);
    final seats = m['seats'];
    final my = m['my_rsvp'];
    final rsvp = _map(m['rsvp']);
    final join = _map(m['join']);
    final replay = m['replay'];
    final calendar = m['calendar'];
    final counts = _map(m['counts']);
    return AppEvent(
      id: _str(m['id']) ?? '',
      layer: _str(m['layer']) ?? 'upcoming',
      state: _str(m['state']) ?? 'scheduled',
      stateLabel: _str(m['state_label']),
      title: _str(m['title']) ?? 'Event',
      type: _str(m['type']),
      summary: _str(m['summary']),
      details: _str(m['details']),
      host: _str(m['host']),
      premium: m['premium'] == true,
      format: _str(m['format']) ?? 'virtual',
      formatLabel: _str(m['format_label']),
      online: m['online'] != false,
      coverImageUrl: _str(m['cover_image_url']),
      startsAt: _date(m['starts_at']),
      endsAt: _date(m['ends_at']),
      dateLabel: _str(m['date_label']),
      timeLabel: _str(m['time_label']),
      whenLabel: _str(m['when_label']),
      startsInMinutes: _int(m['starts_in_minutes']),
      location: _str(m['location']),
      whereLabel: _str(m['where_label']),
      speakers: _list(m['speakers'])
          .map((s) => EventSpeaker(
                name: _str(s['name']) ?? '',
                role: _str(s['role']),
                bio: _str(s['bio']),
                photoUrl: _str(s['photo_url']),
              ))
          .toList(),
      access: EventAccess(
        allowed: access['allowed'] != false,
        code: _str(access['code']),
        message: _str(access['message']),
        allowedLabel: _str(access['allowed_label']),
      ),
      seats: seats is Map
          ? EventSeats(limit: _int(seats['limit']), spotsLeft: _int(seats['spots_left']), full: seats['full'] == true)
          : null,
      goingCount: _int(counts['going']) ?? _int(m['going_count']),
      myRsvp: my is Map && _str(my['status']) != null
          ? MyRsvp(
              status: _str(my['status'])!,
              label: _str(my['status_label']),
              waitlistPosition: _int(my['waitlist_position']),
              attended: my['attended'] == true,
            )
          : null,
      rsvp: RsvpOptions(
        open: rsvp['open'] == true,
        closedReason: _str(rsvp['closed_reason']),
        canGo: rsvp['can_go'] == true,
        canMaybe: rsvp['can_maybe'] == true,
        canJoinWaitlist: rsvp['can_join_waitlist'] == true,
        canClear: rsvp['can_clear'] == true,
      ),
      join: EventJoin(url: _str(join['url']), openNow: join['open_now'] == true, hint: _str(join['hint'])),
      replay: replay is Map && _str(replay['url']) != null
          ? EventReplay(url: _str(replay['url'])!, youtubeId: _str(replay['youtube_id']), thumbnailUrl: _str(replay['thumbnail_url']))
          : null,
      webUrl: _str(m['web_url']),
      waitlistCount: _int(counts['waitlist']),
      wrapUp: _str(m['wrap_up']),
      calendar: calendar is Map ? EventCalendar(title: _str(calendar['title']), googleUrl: _str(calendar['google_url'])) : null,
    );
  }
}

/// A Covenant Date Night card — opens on the website.
class DateNightCard {
  const DateNightCard({required this.id, required this.title, this.statusLabel, this.summary, this.whenLabel, this.webUrl, this.live = false});
  final String id;
  final String title;
  final String? statusLabel;
  final String? summary;
  final String? whenLabel;
  final String? webUrl;
  final bool live;
}

/// `GET /events`.
class EventsOverview {
  const EventsOverview({
    this.live = const [],
    this.upcoming = const [],
    this.past = const [],
    this.pastHasMore = false,
    this.dateNights = const [],
  });

  final List<AppEvent> live;
  final List<AppEvent> upcoming;
  final List<AppEvent> past;
  final bool pastHasMore;
  final List<DateNightCard> dateNights;

  /// Refresh once a minute while anything is live or starts within the hour.
  bool get needsMinuteRefresh =>
      live.isNotEmpty || upcoming.any((e) => e.startsInMinutes != null && e.startsInMinutes! <= 60);

  factory EventsOverview.fromMap(Map<String, dynamic> m) => EventsOverview(
        live: _list(m['live']).map(AppEvent.fromMap).toList(),
        upcoming: _list(m['upcoming']).map(AppEvent.fromMap).toList(),
        past: _list(m['past']).map(AppEvent.fromMap).toList(),
        pastHasMore: m['past_has_more'] == true,
        dateNights: _list(m['date_nights'])
            .map((d) => DateNightCard(
                  id: _str(d['id']) ?? '',
                  title: _str(d['title']) ?? 'Covenant Date Night',
                  statusLabel: _str(d['status_label']),
                  summary: _str(d['summary']),
                  whenLabel: _str(d['when_label']),
                  webUrl: _str(d['web_url']),
                  live: _str(d['layer']) == 'live',
                ))
            .toList(),
      );
}

// ── West Africa Time labels ───────────────────────────────────────────

const _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

DateTime _wat(DateTime d) => d.toUtc().add(const Duration(hours: 1));

/// "Saturday 12 December 2026".
String eventLongDate(DateTime d) {
  final w = _wat(d);
  return '${_days[w.weekday - 1]} ${w.day} ${_months[w.month - 1]} ${w.year}';
}

/// "28 Nov 2026".
String eventShortDate(DateTime d) {
  final w = _wat(d);
  return '${w.day} ${_months[w.month - 1].substring(0, 3)} ${w.year}';
}

String _clock(DateTime w, {bool withPeriod = true}) {
  final h = w.hour % 12 == 0 ? 12 : w.hour % 12;
  final m = w.minute.toString().padLeft(2, '0');
  return withPeriod ? '$h:$m ${w.hour < 12 ? 'AM' : 'PM'}' : '$h:$m';
}

/// "6:00 – 7:30 PM WAT" / "11:00 AM – 1:00 PM WAT" / "6:00 PM WAT".
String eventTimeRange(DateTime? start, DateTime? end) {
  if (start == null) return 'Time to be confirmed';
  final s = _wat(start);
  if (end == null) return '${_clock(s)} WAT';
  final e = _wat(end);
  final samePeriod = (s.hour < 12) == (e.hour < 12);
  return '${_clock(s, withPeriod: !samePeriod)} – ${_clock(e)} WAT';
}

/// "Today" when the event is today in WAT, otherwise the short label.
String eventDayLabel(AppEvent e) {
  final start = e.startsAt;
  if (start == null) return e.dateLabel ?? 'Date to be confirmed';
  final w = _wat(start);
  final now = _wat(DateTime.now());
  if (w.year == now.year && w.month == now.month && w.day == now.day) return 'Today';
  return e.dateLabel ?? eventShortDate(start);
}
