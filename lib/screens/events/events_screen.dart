import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/event.dart';
import '../../repositories/events_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/screen_kit.dart';
import 'event_widgets.dart';

/// Events — mobile API v4.3, screens 90, 97, 101 and 23. Upcoming / Live /
/// Past tabs from one `GET /events`; the server decides which tab each
/// event is in. Refreshes once a minute while anything is live or starts
/// within the hour, so cards move between tabs on time. Past pages with
/// `?layer=past&offset=`.
class EventsScreen extends StatefulWidget {
  const EventsScreen({super.key, this.initialTab});

  /// upcoming / live / past.
  final String? initialTab;

  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  final _repository = EventsRepository();
  EventsOverview? _data;
  List<AppEvent> _past = const [];
  bool _pastHasMore = false;
  bool _loadingMore = false;
  String? _tab;
  String? _error;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await _repository.overview();
      if (!mounted) return;
      setState(() {
        _data = d;
        _past = d.past;
        _pastHasMore = d.pastHasMore;
        _error = null;
        _tab ??= d.live.isNotEmpty ? 'live' : 'upcoming';
      });
      _timer?.cancel();
      if (d.needsMinuteRefresh) _timer = Timer(const Duration(minutes: 1), _load);
    } catch (error) {
      if (mounted) setState(() => _error = BackendError.messageFor(error));
    }
  }

  Future<void> _loadMorePast() async {
    if (_loadingMore || !_pastHasMore) return;
    setState(() => _loadingMore = true);
    try {
      final r = await _repository.layer('past', offset: _past.length);
      if (mounted) {
        setState(() {
          _past = [..._past, ...r.events.where((e) => !_past.any((p) => p.id == e.id))];
          _pastHasMore = r.hasMore;
        });
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _open(AppEvent e) async {
    await context.push('/community/events/${e.id}');
    if (mounted) _load();
  }

  Future<void> _openUrl(String? url) async {
    if (url == null) return;
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Column(
          children: [
            EventsHeader(title: 'Events', subtitle: 'All times shown in WAT', onBack: () => context.pop()),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space2, AppDimens.pageMargin, AppDimens.space3),
              child: Row(
                children: [
                  for (final t in const ['upcoming', 'live', 'past']) ...[
                    _Tab(
                      label: '${t[0].toUpperCase()}${t.substring(1)}',
                      selected: _tab == t,
                      onTap: () => setState(() => _tab = t),
                    ),
                    const SizedBox(width: 10),
                  ],
                ],
              ),
            ),
            Expanded(
              child: d == null
                  ? Center(
                      child: _error == null
                          ? const CircularProgressIndicator(color: AppColors.lime)
                          : TextButton(
                              onPressed: _load,
                              child: Text('$_error\nTap to retry.', textAlign: TextAlign.center, style: AppTextStyles.secondary(color: AppColors.lime)),
                            ),
                    )
                  : RefreshIndicator(color: AppColors.lime, onRefresh: _load, child: _body(d)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(EventsOverview d) {
    final tab = _tab ?? 'upcoming';
    final events = switch (tab) { 'live' => d.live, 'past' => _past, _ => d.upcoming };
    final nights = d.dateNights.where((n) => tab == 'live' ? n.live : (tab == 'upcoming' && !n.live)).toList();
    final children = <Widget>[];

    if (events.isEmpty && nights.isEmpty) {
      children.add(_Empty(
        tab: tab,
        onUpcoming: () => setState(() => _tab = 'upcoming'),
        onPast: () => setState(() => _tab = 'past'),
      ));
    } else {
      for (var i = 0; i < events.length; i++) {
        final e = events[i];
        children.add(i == 0 ? _FeaturedCard(event: e, onTap: () => _open(e), onJoin: () => _openUrl(e.join.url)) : _CompactCard(event: e, onTap: () => _open(e)));
        children.add(SizedBox(height: i == 0 ? AppDimens.space5 : AppDimens.space3));
      }
      for (final n in nights) {
        children.add(_DateNightTile(night: n, onTap: () => _openUrl(n.webUrl)));
        children.add(const SizedBox(height: AppDimens.space3));
      }
      if (tab == 'past' && _pastHasMore) {
        children.add(Center(
          child: TextButton(
            onPressed: _loadingMore ? null : _loadMorePast,
            child: Text(_loadingMore ? 'Loading…' : 'See more past events', style: AppTextStyles.bodyBold(color: AppColors.lime)),
          ),
        ));
      }
    }

    children.add(const SizedBox(height: AppDimens.space4));
    children.add(Text(
      switch (tab) {
        'live' => 'Join online through the event’s meeting link.\nFor in-person events, view the venue details.',
        'past' => 'Gatherings that have wrapped up.\nWatch again where a recording was shared.',
        _ => 'Reminders arrive 24 hours and 1 hour before.',
      },
      style: AppTextStyles.secondary(),
    ));

    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (tab == 'past' && n.metrics.extentAfter < 300) _loadMorePast();
        return false;
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space2, AppDimens.pageMargin, AppDimens.space8),
        children: children,
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 96,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.lime : kFieldFill,
          border: Border.all(color: selected ? AppColors.lime : AppColors.cream.withOpacity(0.15)),
        ),
        child: Text(label, style: AppTextStyles.bodyBold(color: selected ? AppColors.ink : AppColors.muted)),
      ),
    );
  }
}

/// The text lines and button wording shared by both card sizes.
class _CardText {
  _CardText(this.e);
  final AppEvent e;

  String get badge {
    if (e.isLive) return 'Happening now';
    if (e.isCancelled) return 'Cancelled';
    if (e.isPast) return e.replay != null ? 'Replay available' : 'Past event';
    return e.premium ? 'Premium' : (e.type ?? '');
  }

  String get when {
    if (e.isPast) return [if (e.startsAt != null) eventShortDate(e.startsAt!), e.online ? 'Online' : 'In person'].join(' · ');
    final day = eventDayLabel(e);
    final time = e.isLive ? eventTimeRange(e.startsAt, e.endsAt) : (e.timeLabel ?? eventTimeRange(e.startsAt, null));
    return [day, time, e.whereLabel ?? e.formatText].join(' · ');
  }

  String? get limeLine {
    if (e.isCancelled) return 'Cancelled';
    if (e.isPast) {
      if (e.myRsvp?.attended == true) return 'Attended';
      return e.replay != null ? 'Replay available' : 'Ended · No recording';
    }
    if (e.isGoing) return "You're going";
    if (e.onWaitlist) return 'On the waitlist';
    if (!e.access.allowed) return e.access.allowedLabel ?? 'Members only';
    if (e.startsInMinutes != null && e.startsInMinutes! <= 60) return 'Starts in ${e.startsInMinutes} min';
    if (!e.online) return 'Venue details available';
    final count = e.goingCount;
    return count == null ? null : '$count members attending';
  }

  /// §2.2 card button wording.
  String get button {
    if (e.isLive) return e.join.url != null ? 'Join now' : 'Join event';
    if (e.isPast) return e.replay != null ? 'Watch the replay' : 'View event';
    if (e.isGoing) return "You're going — view details";
    return 'Join event';
  }

  /// Right-hand word on compact cards.
  String get corner {
    if (e.isPast || e.isLive) return 'View event';
    if (e.isGoing) return 'Going';
    final left = e.seats?.spotsLeft;
    if (e.seats?.full == true) return 'Full';
    if (left != null && left <= 20) return '$left left';
    return 'RSVP';
  }
}

class _FeaturedCard extends StatelessWidget {
  const _FeaturedCard({required this.event, required this.onTap, required this.onJoin});
  final AppEvent event;
  final VoidCallback onTap;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) {
    final t = _CardText(event);
    final e = event;
    final host = e.host;
    final countLine = e.isPast || e.isLive
        ? [if (e.goingCount != null) '${e.goingCount} registered', if (host != null) 'Hosted by $host'].join(' · ')
        : null;
    final directJoin = e.isLive && e.join.url != null;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(color: kFieldFill, border: Border.all(color: AppColors.cream.withOpacity(0.15))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            EventCover(imageUrl: e.coverImageUrl, badge: t.badge.isEmpty ? null : t.badge, height: 130),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(e.title, style: AppTextStyles.heading().copyWith(fontSize: 18)),
                  const SizedBox(height: 6),
                  Text(t.when, style: AppTextStyles.secondary()),
                  if ((countLine ?? t.limeLine)?.isNotEmpty == true) ...[
                    const SizedBox(height: 6),
                    Text((countLine?.isNotEmpty == true ? countLine : t.limeLine)!,
                        style: AppTextStyles.secondary(color: e.isCancelled ? AppColors.alert : AppColors.lime)),
                  ],
                  const SizedBox(height: AppDimens.space4),
                  BigPrimaryButton(label: t.button.toUpperCase(), onPressed: directJoin ? onJoin : onTap),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompactCard extends StatelessWidget {
  const _CompactCard({required this.event, required this.onTap});
  final AppEvent event;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = _CardText(event);
    final e = event;
    final lime = t.limeLine;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: kFieldFill, border: Border.all(color: AppColors.cream.withOpacity(0.15))),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 56,
              height: 56,
              child: e.coverImageUrl == null
                  ? Container(color: kTintFill, child: const Icon(Icons.calendar_today_outlined, color: AppColors.lime))
                  : Image.network(e.coverImageUrl!, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(color: kTintFill, child: const Icon(Icons.calendar_today_outlined, color: AppColors.lime))),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(e.title, style: AppTextStyles.bodyBold()),
                  const SizedBox(height: 4),
                  Text(t.when, style: AppTextStyles.secondary()),
                  if (lime != null) ...[
                    const SizedBox(height: 4),
                    Text(lime, style: AppTextStyles.secondary(color: e.isCancelled ? AppColors.alert : AppColors.lime)),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(t.corner, style: AppTextStyles.secondary(color: AppColors.lime).copyWith(fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _DateNightTile extends StatelessWidget {
  const _DateNightTile({required this.night, required this.onTap});
  final DateNightCard night;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final n = night;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: kTintFill, border: Border.all(color: kTintBorder)),
        child: Row(
          children: [
            const Icon(Icons.favorite_border, color: AppColors.lime),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(n.title, style: AppTextStyles.bodyBold()),
                  if (n.whenLabel != null) Text(n.whenLabel!, style: AppTextStyles.secondary()),
                  if (n.statusLabel != null) Text(n.statusLabel!, style: AppTextStyles.secondary(color: AppColors.lime)),
                ],
              ),
            ),
            const Icon(Icons.open_in_new, color: AppColors.lime, size: 18),
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.tab, required this.onUpcoming, required this.onPast});
  final String tab;
  final VoidCallback onUpcoming;
  final VoidCallback onPast;

  @override
  Widget build(BuildContext context) {
    final title = switch (tab) {
      'live' => 'No events are live right now',
      'past' => 'No past events yet',
      _ => 'No upcoming events yet',
    };
    final body = switch (tab) {
      'live' => 'Your next gathering is waiting.\nCheck upcoming events or watch a replay.',
      'past' => 'Gatherings appear here once they wrap up.',
      _ => 'New gatherings are announced in your notices.\nWatch a replay in the meantime.',
    };
    return Column(
      children: [
        const SizedBox(height: AppDimens.space4),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 32, 16, 24),
          decoration: BoxDecoration(color: kFieldFill, border: Border.all(color: AppColors.cream.withOpacity(0.15))),
          child: Column(
            children: [
              const Icon(Icons.calendar_today_outlined, color: AppColors.lime, size: 30),
              const SizedBox(height: AppDimens.space4),
              Text(title, style: AppTextStyles.displayMedium(), textAlign: TextAlign.center),
              const SizedBox(height: AppDimens.space3),
              Text(body, style: AppTextStyles.secondary(), textAlign: TextAlign.center),
              const SizedBox(height: AppDimens.space5),
              if (tab != 'upcoming')
                BigPrimaryButton(label: 'VIEW UPCOMING EVENTS', onPressed: onUpcoming)
              else
                BigPrimaryButton(label: 'EXPLORE PAST EVENTS', onPressed: onPast),
            ],
          ),
        ),
        if (tab == 'live') ...[
          const SizedBox(height: AppDimens.space5),
          EventOutlineButton(label: 'Explore past events', onPressed: onPast),
        ],
      ],
    );
  }
}
