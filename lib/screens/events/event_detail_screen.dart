import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/event.dart';
import '../../repositories/events_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/screen_kit.dart';
import 'event_widgets.dart';

/// One event — mobile API v4.3 §4–§8, screens 24–26 and 91–100.
///
/// Upcoming: details, speakers, seats, Going / Maybe / Not going (Going
/// opens "Confirm your place"), then "You're going" with the joining link
/// block, Add to calendar, Share and Cancel my RSVP. Live: "Happening now",
/// Join meeting for members who are going, register / waitlist / upgrade
/// otherwise, the in-person venue. Past: wrap-up, replay, Attended,
/// cancelled. Refreshes every 30 s while upcoming or live and after every
/// answer. The meeting link is never stored and only shown to members who
/// are going.
class EventDetailScreen extends StatefulWidget {
  const EventDetailScreen({super.key, required this.eventId});
  final String eventId;

  @override
  State<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends State<EventDetailScreen> {
  final _repository = EventsRepository();
  AppEvent? _event;
  String? _error;
  bool _gone = false;
  bool _busy = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final e = await _repository.event(widget.eventId);
      if (!mounted) return;
      setState(() {
        _event = e;
        _error = null;
      });
      _schedule();
    } on EventRsvpException catch (e) {
      if (mounted) {
        setState(() {
          _gone = e.code == 'not_found';
          _error = e.message;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = BackendError.messageFor(error));
    }
  }

  void _schedule() {
    _timer?.cancel();
    final e = _event;
    if (e != null && !e.isPast) _timer = Timer(const Duration(seconds: 30), _load);
  }

  void _say(String m, {SnackBarAction? action}) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m), action: action));

  // ── Answers ─────────────────────────────────────────────────────────

  Future<void> _answer(String status) async {
    final e = _event;
    if (e == null || _busy) return;
    setState(() => _busy = true);
    try {
      final r = await _repository.answer(e.id, status);
      if (!mounted) return;
      if (r.event != null) setState(() => _event = r.event);
      // A waitlist request can come back as going.
      if (status == 'waitlist' && r.saved == 'going') {
        _say("A place was free, so you're registered.");
      } else if (r.saved == 'waitlist') {
        final pos = r.event?.myRsvp?.waitlistPosition;
        _say(pos == null ? "You're on the waitlist." : "You're #$pos on the waitlist.");
      } else if (r.saved == 'cancelled') {
        _say('Your RSVP has been cleared.');
      }
      if (r.event == null) await _load();
      _schedule();
    } on EventRsvpException catch (err) {
      if (!mounted) return;
      if (err.event != null) setState(() => _event = err.event);
      switch (err.code) {
        case 'already_going':
          await _load();
        case 'not_found':
          setState(() {
            _gone = true;
            _error = err.message;
          });
        case 'tier_locked':
        case 'premium_only':
          _say(err.message, action: SnackBarAction(label: 'Upgrade', onPressed: _upgrade));
        case 'event_closed':
        case 'event_cancelled':
          _say(err.message);
          await _load();
        default:
          _say(err.message);
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Screen 25 — "Confirm your place" before Going on an upcoming event.
  Future<void> _confirmGoing() async {
    final e = _event;
    if (e == null) return;
    if (!e.isUpcoming) return _answer('going');
    final addToCalendar = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: const Color(0xFF0E100B),
      shape: const RoundedRectangleBorder(),
      builder: (_) => _ConfirmPlaceSheet(event: e),
    );
    if (addToCalendar == null || !mounted) return;
    await _answer('going');
    if (addToCalendar && mounted && (_event?.isGoing ?? false)) await _addToCalendar();
  }

  Future<void> _changeRsvp() async {
    final e = _event;
    if (e == null) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      backgroundColor: const Color(0xFF0E100B),
      shape: const RoundedRectangleBorder(),
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space5, AppDimens.pageMargin, AppDimens.space4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Change my RSVP', style: AppTextStyles.displayMedium()),
              const SizedBox(height: 6),
              Text(
                e.isGoing ? 'Leaving gives your place to the next person waiting, and hides the meeting link.' : 'Choose your answer.',
                style: AppTextStyles.secondary(),
              ),
              const SizedBox(height: AppDimens.space4),
              if (e.rsvp.canGo && !e.isGoing) ...[
                EventOutlineButton(label: 'Going', onPressed: () => Navigator.of(sheet).pop('going')),
                const SizedBox(height: 10),
              ],
              if (e.rsvp.canMaybe) ...[
                EventOutlineButton(label: 'Maybe', selected: e.myRsvp?.status == 'maybe', onPressed: () => Navigator.of(sheet).pop('maybe')),
                const SizedBox(height: 10),
              ],
              EventOutlineButton(label: 'Not going', selected: e.myRsvp?.status == 'not_going', onPressed: () => Navigator.of(sheet).pop('not_going')),
              if (e.rsvp.canClear) ...[
                const SizedBox(height: 10),
                Center(
                  child: TextButton(
                    onPressed: () => Navigator.of(sheet).pop('cancelled'),
                    child: Text('Clear my RSVP', style: AppTextStyles.secondary(color: AppColors.alert)),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (choice != null) await _answer(choice);
  }

  Future<void> _upgrade() async {
    await context.push('/profile/membership');
    if (mounted) _load();
  }

  Future<void> _open(String? url) async {
    if (url == null) return;
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!ok && mounted) _say("Couldn't open that link.");
  }

  /// §10 — the Google Calendar link carries the meeting link once going.
  Future<void> _addToCalendar() async {
    final url = _event?.calendar?.googleUrl;
    if (url == null) {
      _say('Calendar details will be available closer to the date.');
      return;
    }
    await _open(url);
  }

  void _share() {
    final e = _event;
    if (e == null) return;
    final when = e.whenLabel ?? '';
    Share.share([e.title, if (when.isNotEmpty) when, if (e.webUrl != null) e.webUrl!].join('\n'));
  }

  // ── Layout ──────────────────────────────────────────────────────────

  String _subtitle(AppEvent e) {
    if (e.isCancelled) return 'Cancelled event';
    if (e.isPast) return e.state == 'completed' ? 'This gathering has wrapped up' : 'Event ended';
    if (e.isLive) return 'Happening now';
    if (e.isGoing) return "You're confirmed";
    return 'All times in WAT';
  }

  @override
  Widget build(BuildContext context) {
    final e = _event;
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Column(
          children: [
            EventsHeader(title: 'Event', subtitle: e == null ? null : _subtitle(e), onBack: () => context.pop()),
            Expanded(
              child: e == null
                  ? Center(
                      child: _error == null
                          ? const CircularProgressIndicator(color: AppColors.lime)
                          : Padding(
                              padding: const EdgeInsets.all(AppDimens.pageMargin),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(_error!, style: AppTextStyles.body(color: AppColors.muted), textAlign: TextAlign.center),
                                  const SizedBox(height: AppDimens.space4),
                                  if (_gone)
                                    BigPrimaryButton(label: 'BACK TO EVENTS', onPressed: () => context.pop())
                                  else
                                    TextButton(onPressed: _load, child: Text('Try again', style: AppTextStyles.bodyBold(color: AppColors.lime))),
                                ],
                              ),
                            ),
                    )
                  : RefreshIndicator(color: AppColors.lime, onRefresh: _load, child: _body(e)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(AppEvent e) {
    final going = e.isGoing && !e.isPast;
    final kids = <Widget>[];

    // Top: "You're going" box for members going, otherwise the cover.
    if (going && e.isLive) {
      kids.add(EventStatusBox(
        title: "You're going · Live now",
        body: e.online ? 'Registered members can open the meeting.' : 'This is an in-person gathering, not an online call.',
      ));
    } else if (going) {
      final email = Supabase.instance.client.auth.currentUser?.email;
      kids.add(EventStatusBox(
        icon: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppColors.lime, width: 2)),
          child: const Icon(Icons.check, color: AppColors.lime),
        ),
        title: "You're going",
        body: email == null ? 'Your place is saved.' : 'Confirmation sent to $email',
      ));
    } else {
      kids.add(EventCover(imageUrl: e.coverImageUrl, badge: _badge(e), height: 170));
    }
    kids.add(const SizedBox(height: AppDimens.space5));
    kids.add(Text(e.title, style: AppTextStyles.displayLarge()));
    kids.add(const SizedBox(height: AppDimens.space4));

    // Facts.
    kids.add(EventKv('Date', e.startsAt == null ? (e.dateLabel ?? 'To be confirmed') : eventLongDate(e.startsAt!)));
    kids.add(EventKv('Time', eventTimeRange(e.startsAt, e.endsAt)));
    if (e.host != null) kids.add(EventKv('Host', e.host!));
    kids.add(EventKv('Format', e.online && e.isUpcoming && !going ? '${e.formatText} · link on RSVP' : e.formatText));
    if (e.premium) kids.add(const EventKv('Access', 'Premium · Gold & Platinum'));
    kids.add(const SizedBox(height: AppDimens.space5));

    if (e.isPast) {
      kids.addAll(_past(e));
    } else {
      final desc = e.details ?? e.summary;
      if (desc != null && !going) {
        kids.add(Text(desc, style: AppTextStyles.body(color: AppColors.cream.withOpacity(0.8)).copyWith(height: 1.55)));
        kids.add(const SizedBox(height: AppDimens.space5));
      }
      kids.addAll(going ? _goingBlock(e) : _signUpBlock(e));
    }

    if (e.speakers.isNotEmpty && !e.isPast) {
      kids.add(const SizedBox(height: AppDimens.space6));
      kids.add(SectionLabel(e.speakers.length == 1 ? 'Meet the speaker' : 'Speakers'));
      kids.add(const SizedBox(height: AppDimens.space3));
      for (final s in e.speakers) {
        kids.add(EventSpeakerCard(speaker: s));
        kids.add(const SizedBox(height: AppDimens.space3));
      }
    }

    if (!e.isPast && e.goingCount != null) {
      kids.add(const SizedBox(height: AppDimens.space2));
      kids.add(Text(
        e.isLive ? '${e.goingCount} registered · No guest identities shown' : '${e.goingCount} members attending',
        style: AppTextStyles.body(color: AppColors.lime),
      ));
    }

    if (going) {
      kids.add(const SizedBox(height: AppDimens.space6));
      kids.add(EventOutlineButton(label: e.isLive ? 'Change my RSVP' : 'Cancel my RSVP', onPressed: _busy ? null : _changeRsvp));
    }

    kids.add(const SizedBox(height: AppDimens.space8));
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space2, AppDimens.pageMargin, AppDimens.space4),
      children: kids,
    );
  }

  String? _badge(AppEvent e) {
    final kind = e.premium
        ? 'Premium'
        : (!e.online ? 'In person' : ((e.type ?? '').isEmpty ? 'Online' : e.type!));
    if (e.isLive) {
      if (e.seats?.full == true && !e.isGoing) return 'Live · Event full';
      return 'Live · $kind';
    }
    return kind;
  }

  /// Signed up already — the meeting link (online) or the venue.
  List<Widget> _goingBlock(AppEvent e) {
    final out = <Widget>[];
    if (!e.online) {
      out.add(EventInfoBox(
        label: 'Venue',
        lines: [e.location ?? e.whereLabel ?? 'Venue details will be shared by the host.', 'This is an in-person gathering, not an online call.'],
      ));
    } else if (e.join.url != null) {
      if (e.join.openNow) {
        out.add(EventInfoBox(
          label: 'Meeting link',
          lines: ['${e.formatText} · Your joining link is ready.', 'Opens the meeting provider, not a new chat.'],
        ));
        out.add(const SizedBox(height: AppDimens.space4));
        out.add(BigPrimaryButton(label: 'JOIN MEETING', onPressed: () => _open(e.join.url)));
      } else {
        out.add(const EventInfoBox(
          label: 'Joining link',
          lines: ['Unlocks 15 minutes before start', "We'll also email it and remind you an hour before."],
        ));
        out.add(const SizedBox(height: AppDimens.space3));
        out.add(EventOutlineButton(label: 'Open meeting link', onPressed: () => _open(e.join.url)));
      }
    } else {
      out.add(EventInfoBox(
        label: 'Meeting link not added yet',
        lines: [e.join.hint ?? 'The meeting link will appear here once the host adds it.'],
      ));
      out.add(const SizedBox(height: AppDimens.space4));
      out.add(EventOutlineButton(label: 'Check again', onPressed: _busy ? null : _load));
      out.add(const SizedBox(height: AppDimens.space3));
      out.add(Text("You don't need to register a second time.\nKeep your RSVP while waiting for the host.",
          style: AppTextStyles.secondary()));
    }
    out.add(const SizedBox(height: AppDimens.space5));
    out.add(Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        if (e.calendar?.googleUrl != null) _SmallButton(icon: Icons.event_available_outlined, label: 'Add to calendar', onTap: _addToCalendar),
        if (e.webUrl != null) _SmallButton(icon: Icons.north_east, label: 'Share', onTap: _share),
      ],
    ));
    return out;
  }

  /// Not going yet — register, waitlist, upgrade, or closed.
  List<Widget> _signUpBlock(AppEvent e) {
    final out = <Widget>[];
    final r = e.rsvp;

    if (!r.open) {
      out.add(EventInfoBox(label: 'Registration closed', lines: [r.closedReason ?? 'RSVPs are closed for this event.']));
      return out;
    }

    if (!e.access.allowed) {
      out.add(EventStatusBox(title: e.access.allowedLabel ?? 'Members only', body: 'This event is not included in your current plan.'));
      out.add(const SizedBox(height: AppDimens.space4));
      out.add(Text(e.access.message ?? 'Upgrade to an eligible membership to register.', style: AppTextStyles.body(color: AppColors.cream.withOpacity(0.85))));
      out.add(const SizedBox(height: AppDimens.space5));
      out.add(BigPrimaryButton(label: 'UPGRADE TO JOIN', onPressed: _upgrade));
      out.add(const SizedBox(height: AppDimens.space3));
      out.add(EventOutlineButton(label: 'Back to events', onPressed: () => context.pop()));
      return out;
    }

    if (e.onWaitlist) {
      final pos = e.myRsvp?.waitlistPosition;
      final total = e.waitlistCount;
      out.add(EventStatusBox(
        title: pos == null ? "You're on the waitlist" : "You're #$pos${total == null ? '' : ' of $total'} on the waitlist",
        body: "We'll register you automatically the moment a spot opens, and send you an alert.",
      ));
      out.add(const SizedBox(height: AppDimens.space4));
      out.add(EventOutlineButton(label: 'Leave the waitlist', onPressed: _busy ? null : () => _answer('cancelled')));
      return out;
    }

    final full = e.seats?.full == true;
    if (full && r.canJoinWaitlist) {
      out.add(EventStatusBox(
        title: e.seats?.limit == null ? 'All places are taken' : 'All ${e.seats!.limit} places are taken',
        body: 'Waitlisted members do not get the joining link.',
      ));
      out.add(const SizedBox(height: AppDimens.space4));
      out.add(Text(
        "This event is full. Join the waitlist and we'll register you automatically the moment a spot opens.",
        style: AppTextStyles.body(color: AppColors.cream.withOpacity(0.85)),
      ));
      out.add(const SizedBox(height: AppDimens.space5));
      out.add(BigPrimaryButton(label: 'JOIN THE WAITLIST', busy: _busy, onPressed: () => _answer('waitlist')));
    } else {
      final seats = e.seats;
      final countBits = [
        if (e.goingCount != null) '${e.goingCount} going',
        if (seats?.spotsLeft != null) '${seats!.spotsLeft} places left',
      ];
      out.add(EventInfoBox(
        label: e.online ? 'Register to join' : 'Register',
        lines: [
          e.join.hint ?? (e.online ? 'The meeting link is shown after you choose Going.' : 'Venue details are shown on the event.'),
          if (countBits.isNotEmpty) countBits.join(' · '),
        ],
      ));
      out.add(const SizedBox(height: AppDimens.space5));
      if (r.canGo) {
        out.add(BigPrimaryButton(
          label: e.isUpcoming ? 'RSVP — SAVE MY PLACE' : 'GOING — REGISTER',
          busy: _busy,
          onPressed: _confirmGoing,
        ));
        out.add(const SizedBox(height: AppDimens.space3));
      }
      out.add(Row(
        children: [
          if (r.canMaybe) ...[
            Expanded(
              child: EventOutlineButton(
                label: 'Maybe',
                selected: e.myRsvp?.status == 'maybe',
                onPressed: _busy ? null : () => _answer('maybe'),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: EventOutlineButton(
              label: 'Not going',
              selected: e.myRsvp?.status == 'not_going',
              onPressed: _busy ? null : () => _answer('not_going'),
            ),
          ),
        ],
      ));
    }
    if (r.canClear && e.myRsvp != null) {
      out.add(Center(
        child: TextButton(
          onPressed: _busy ? null : () => _answer('cancelled'),
          child: Text('Clear my RSVP', style: AppTextStyles.secondary()),
        ),
      ));
    }
    out.add(const SizedBox(height: AppDimens.space3));
    out.add(Text('Meeting access depends on your saved RSVP.', style: AppTextStyles.secondary()));
    return out;
  }

  List<Widget> _past(AppEvent e) {
    final out = <Widget>[];
    if (e.isCancelled) {
      out.add(const EventStatusBox(title: 'This event was cancelled', body: 'Registration and meeting access are closed.'));
      out.add(const SizedBox(height: AppDimens.space4));
      out.add(Text('There is no live meeting to join.\nExplore other community gatherings instead.',
          style: AppTextStyles.body(color: AppColors.cream.withOpacity(0.85))));
      out.add(const SizedBox(height: AppDimens.space6));
      out.add(BigPrimaryButton(label: 'BROWSE UPCOMING EVENTS', onPressed: _browseUpcoming));
      out.add(const SizedBox(height: AppDimens.space3));
      out.add(EventOutlineButton(label: 'Back to past events', onPressed: () => context.pop()));
      return out;
    }

    if (e.myRsvp?.attended == true) {
      out.add(const EventStatusBox(title: 'Attended', body: 'Thank you for being there.'));
      out.add(const SizedBox(height: AppDimens.space4));
    }
    out.add(Text(e.wrapUp != null ? 'From the gathering' : 'This gathering has wrapped up', style: AppTextStyles.displayMedium()));
    out.add(const SizedBox(height: AppDimens.space2));
    out.add(Text(
      e.wrapUp ??
          (e.replay != null
              ? 'Thank you for being part of the community.'
              : 'Thank you for being part of the community.\nThe host has not shared a recording.'),
      style: AppTextStyles.body(color: AppColors.cream.withOpacity(0.85)).copyWith(height: 1.5),
    ));
    out.add(const SizedBox(height: AppDimens.space5));
    if (e.replay != null) {
      out.add(const EventInfoBox(
        label: 'Recording',
        lines: ['The host shared a recording of this gathering.', 'Opens the published recording link.'],
      ));
      out.add(const SizedBox(height: AppDimens.space4));
      out.add(BigPrimaryButton(label: 'WATCH THE REPLAY', onPressed: () => _open(e.replay!.watchUrl)));
      out.add(const SizedBox(height: AppDimens.space3));
      out.add(Text(e.rsvp.closedReason ?? 'This event has ended. RSVPs are closed.', style: AppTextStyles.secondary()));
    } else {
      out.add(EventInfoBox(
        label: 'Registration closed',
        lines: [e.rsvp.closedReason ?? 'You can no longer change your RSVP.', 'Only staff can confirm event attendance.'],
      ));
      out.add(const SizedBox(height: AppDimens.space6));
      out.add(BigPrimaryButton(label: 'BROWSE UPCOMING EVENTS', onPressed: _browseUpcoming));
    }
    return out;
  }

  void _browseUpcoming() => context.pushReplacement('/community/events?tab=upcoming');
}

class _SmallButton extends StatelessWidget {
  const _SmallButton({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(color: kFieldFill, border: Border.all(color: AppColors.cream.withOpacity(0.18))),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: AppColors.lime),
            const SizedBox(width: 8),
            Text(label, style: AppTextStyles.body()),
          ],
        ),
      ),
    );
  }
}

/// Screen 25 — pops true/false (add to calendar) to confirm, null for
/// "Not now".
class _ConfirmPlaceSheet extends StatefulWidget {
  const _ConfirmPlaceSheet({required this.event});
  final AppEvent event;

  @override
  State<_ConfirmPlaceSheet> createState() => _ConfirmPlaceSheetState();
}

class _ConfirmPlaceSheetState extends State<_ConfirmPlaceSheet> {
  bool _calendar = false;

  @override
  Widget build(BuildContext context) {
    final e = widget.event;
    final when = [
      if (e.startsAt != null) eventDayLabel(e),
      eventTimeRange(e.startsAt, e.endsAt),
      e.online ? 'Online' : (e.whereLabel ?? 'In person'),
    ].join(' · ');
    final planLine = e.premium
        ? 'Premium · included in your plan'
        : (e.access.allowedLabel == null || e.access.allowedLabel == 'All members'
            ? 'Open to all members'
            : '${e.access.allowedLabel} · included in your plan');
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space3, AppDimens.pageMargin, AppDimens.space4),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 60,
                  height: 4,
                  decoration: BoxDecoration(color: AppColors.cream.withOpacity(0.3), borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: AppDimens.space5),
              Text('Confirm your place', style: AppTextStyles.displayLarge()),
              const SizedBox(height: 6),
              Text(when, style: AppTextStyles.body(color: AppColors.muted)),
              const SizedBox(height: AppDimens.space5),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(color: kTintFill, border: Border.all(color: AppColors.lime)),
                child: Row(
                  children: [
                    const Icon(Icons.star, color: AppColors.lime, size: 18),
                    const SizedBox(width: 10),
                    Expanded(child: Text(planLine, style: AppTextStyles.body())),
                  ],
                ),
              ),
              const SizedBox(height: AppDimens.space4),
              const _InfoRow(title: 'Reminder 24 hours before', subtitle: 'Email and in-app'),
              const SizedBox(height: 10),
              const _InfoRow(title: 'Reminder about 1 hour before', subtitle: 'Email and in-app'),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.fromLTRB(18, 10, 10, 10),
                decoration: BoxDecoration(color: kFieldFill, border: Border.all(color: AppColors.cream.withOpacity(0.15))),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Add to my calendar', style: AppTextStyles.heading()),
                          Text('Opens Google Calendar with the event filled in', style: AppTextStyles.secondary()),
                        ],
                      ),
                    ),
                    Switch(
                      value: _calendar,
                      onChanged: (v) => setState(() => _calendar = v),
                      activeColor: AppColors.ink,
                      activeTrackColor: AppColors.lime,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppDimens.space4),
              Text(
                e.online ? 'A joining link appears here and in your email once you RSVP.' : 'Venue details appear on the event once you RSVP.',
                style: AppTextStyles.secondary(),
              ),
              const SizedBox(height: AppDimens.space4),
              BigPrimaryButton(label: 'CONFIRM MY PLACE', onPressed: () => Navigator.of(context).pop(_calendar)),
              Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text('Not now', style: AppTextStyles.body(color: AppColors.muted)),
                ),
              ),
              Text('Turn event emails off any time in Settings → Notifications.', style: AppTextStyles.secondary(), textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      decoration: BoxDecoration(color: kFieldFill, border: Border.all(color: AppColors.cream.withOpacity(0.15))),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTextStyles.heading()),
                Text(subtitle, style: AppTextStyles.secondary()),
              ],
            ),
          ),
          const Icon(Icons.check_circle, color: AppColors.lime),
        ],
      ),
    );
  }
}
