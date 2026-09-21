import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../models/community_event.dart';
import '../../repositories/events_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';

/// Matches "events" list design: Upcoming / Live / Past tabs, a featured
/// hero card for the next event, then a compact list of the rest. Reached
/// from the Community hub's "Events" tile (/community/events). Tapping
/// any event pushes EventDetailScreen, which is where RSVP now happens —
/// so this screen no longer RSVPs inline.
class EventsScreen extends StatefulWidget {
  const EventsScreen({super.key});

  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  final _repository = EventsRepository();
  int _tab = 0;
  final _tabs = const ['Upcoming', 'Live', 'Past'];

  List<CommunityEvent> _upcoming = [];
  List<CommunityEvent> _past = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final upcoming = await _repository.upcomingEvents();
      if (mounted) setState(() => _upcoming = upcoming);
      if (_tab == 2) {
        final past = await _repository.pastEvents();
        if (mounted) setState(() => _past = past);
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _selectTab(int i) async {
    setState(() => _tab = i);
    if (i == 2 && _past.isEmpty) {
      try {
        final past = await _repository.pastEvents();
        if (mounted) setState(() => _past = past);
      } catch (error) {
        if (mounted) BackendError.showSnackBar(context, error);
      }
    }
  }

  List<CommunityEvent> get _visible {
    if (_tab == 1) return _upcoming.where((e) => e.isLive).toList();
    if (_tab == 2) return _past;
    return _upcoming;
  }

  @override
  Widget build(BuildContext context) {
    final events = _visible;
    final featured = _tab == 0 && events.isNotEmpty ? events.first : null;
    final rest = featured == null ? events : events.skip(1).toList();

    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppDimens.space3),
              Row(
                children: [
                  IconButton(
                    onPressed: () => context.pop(),
                    icon: const Icon(Icons.chevron_left, color: AppColors.cream),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        Text('EVENTS', style: AppTextStyles.heading()),
                        Text('All times shown in WAT', style: AppTextStyles.secondary()),
                      ],
                    ),
                  ),
                  const SizedBox(width: 44),
                ],
              ),
              const SizedBox(height: AppDimens.space4),
              Row(
                children: List.generate(_tabs.length, (i) {
                  final active = i == _tab;
                  return Padding(
                    padding: const EdgeInsets.only(right: AppDimens.space2),
                    child: GestureDetector(
                      onTap: () => _selectTab(i),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3, vertical: AppDimens.space2),
                        decoration: BoxDecoration(
                          color: active ? AppColors.lime : AppColors.cardFillDark,
                          borderRadius: BorderRadius.circular(AppDimens.radiusPill),
                          border: active ? null : Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                        ),
                        child: Text(
                          _tabs[i],
                          style: AppTextStyles.label(color: active ? AppColors.ink : AppColors.cream),
                        ),
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: AppDimens.space4),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
                    : events.isEmpty
                        ? Center(child: Text('No events to show yet.', style: AppTextStyles.secondary()))
                        : RefreshIndicator(
                            onRefresh: _load,
                            color: AppColors.lime,
                            child: ListView(
                              children: [
                                if (featured != null) ...[
                                  _FeaturedEventCard(event: featured, onTap: () => context.push('/community/events/${featured.id}')),
                                  const SizedBox(height: AppDimens.space4),
                                ],
                                for (final event in rest) ...[
                                  _EventRow(event: event, onTap: () => context.push('/community/events/${event.id}')),
                                  const SizedBox(height: AppDimens.space3),
                                ],
                              ],
                            ),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeaturedEventCard extends StatelessWidget {
  const _FeaturedEventCard({required this.event, required this.onTap});
  final CommunityEvent event;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        child: Container(
          decoration: BoxDecoration(border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 150,
                width: double.infinity,
                color: AppColors.cardFillActive,
                alignment: Alignment.center,
                child: const Icon(Icons.calendar_today_outlined, color: AppColors.lime, size: 36),
              ),
              Container(
                width: double.infinity,
                color: AppColors.ink,
                padding: const EdgeInsets.all(AppDimens.space4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(event.title, style: AppTextStyles.displaySmall().copyWith(fontSize: 16)),
                    const SizedBox(height: AppDimens.space1),
                    Text(
                      [event.dateLabel, event.isOnline ? 'Online' : null].whereType<String>().join(' · '),
                      style: AppTextStyles.secondary(),
                    ),
                    if (event.attendingCount != null) ...[
                      const SizedBox(height: 2),
                      Text('${event.attendingCount} members attending', style: AppTextStyles.secondary(color: AppColors.lime)),
                    ],
                    const SizedBox(height: AppDimens.space3),
                    Align(
                      alignment: Alignment.centerRight,
                      child: SizedBox(
                        width: 130,
                        child: PrimaryButton(label: event.rsvped ? 'View' : 'RSVP', onPressed: onTap),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event, required this.onTap});
  final CommunityEvent event;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(AppDimens.space3),
        decoration: BoxDecoration(
          color: AppColors.cardFillDark,
          borderRadius: BorderRadius.circular(AppDimens.radiusCard),
          border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(event.title, style: AppTextStyles.bodyBold()),
                  const SizedBox(height: 2),
                  Text(event.dateLabel, style: AppTextStyles.secondary()),
                ],
              ),
            ),
            Text(
              event.rsvped ? 'RSVP\'d' : (event.spacesLeft != null ? '${event.spacesLeft} left' : 'RSVP'),
              style: AppTextStyles.label(color: AppColors.lime),
            ),
          ],
        ),
      ),
    );
  }
}
