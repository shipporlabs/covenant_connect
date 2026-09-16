import 'package:flutter/material.dart';
import '../../config/app_config.dart';
import '../../models/community_event.dart';
import '../../repositories/events_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/member_avatar.dart';
import '../../widgets/screen_header.dart';

/// Matches image 9. In the source design this screen is what the "Home"
/// tab lands on, so it's wired to bottom-nav index 0 in the router.
class EventsScreen extends StatefulWidget {
  const EventsScreen({super.key});

  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  final _repository = EventsRepository();
  int _tab = 0;
  final _tabs = const ['Upcoming', 'My RSVPs', 'Past'];

  List<CommunityEvent> _events = [];
  bool _loading = true;
  final Set<String> _busyEventIds = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final events = await _repository.upcomingEvents();
      if (mounted) setState(() => _events = events);
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleRsvp(CommunityEvent event) async {
    setState(() => _busyEventIds.add(event.id));
    try {
      if (event.rsvped) {
        await _repository.cancelRsvp(event.id);
      } else {
        await _repository.rsvp(event.id);
      }
      await _load();
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _busyEventIds.remove(event.id));
    }
  }

  List<CommunityEvent> get _visible {
    if (_tab == 1) return _events.where((e) => e.rsvped).toList();
    return _events; // "Past" (_tab == 2) isn't covered by upcomingEvents() —
    // wire a separate past-events query when that's needed.
  }

  @override
  Widget build(BuildContext context) {
    final events = _visible;
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppDimens.space3),
              const ScreenHeader(title: 'Community events', subtitle: 'All times West African Time'),
              const SizedBox(height: AppDimens.space4),
              Row(
                children: List.generate(_tabs.length, (i) {
                  final active = i == _tab;
                  return Padding(
                    padding: const EdgeInsets.only(right: AppDimens.space2),
                    child: GestureDetector(
                      onTap: () => setState(() => _tab = i),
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
                            child: ListView.separated(
                              itemCount: events.length,
                              separatorBuilder: (_, __) => const SizedBox(height: AppDimens.space4),
                              itemBuilder: (context, i) => _EventCard(
                                event: events[i],
                                busy: _busyEventIds.contains(events[i].id),
                                onToggleRsvp: () => _toggleRsvp(events[i]),
                              ),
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

class _EventCard extends StatelessWidget {
  const _EventCard({required this.event, required this.busy, required this.onToggleRsvp});
  final CommunityEvent event;
  final bool busy;
  final VoidCallback onToggleRsvp;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
      child: Container(
        decoration: BoxDecoration(border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 120,
              width: double.infinity,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: MemberAvatar(storagePath: event.coverStoragePath, bucket: AppConfig.bucketEventMedia),
                  ),
                  if (event.rsvped || event.spacesLeft != null)
                    Positioned(
                      top: AppDimens.space2,
                      left: AppDimens.space2,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: AppDimens.space2, vertical: 3),
                        decoration: BoxDecoration(
                          color: event.rsvped ? AppColors.lime : AppColors.ink.withOpacity(0.85),
                          borderRadius: BorderRadius.circular(AppDimens.radiusPill),
                        ),
                        child: Text(
                          event.rsvped ? 'RSVP confirmed' : '${event.spacesLeft} spaces left',
                          style: AppTextStyles.label(color: event.rsvped ? AppColors.ink : AppColors.cream),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Container(
              width: double.infinity,
              color: AppColors.ink,
              padding: const EdgeInsets.all(AppDimens.space4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(event.title, style: AppTextStyles.bodyBold().copyWith(fontSize: 12)),
                  const SizedBox(height: AppDimens.space1),
                  Text(event.dateLabel, style: AppTextStyles.secondary(color: AppColors.lime)),
                  const SizedBox(height: 2),
                  Text(event.location, style: AppTextStyles.secondary()),
                  const SizedBox(height: AppDimens.space3),
                  Row(
                    children: [
                      Expanded(
                        child: event.rsvped
                            ? SecondaryButton(label: 'Add to calendar', onPressed: () {})
                            : PrimaryButton(
                                label: busy ? '...' : 'RSVP',
                                onPressed: busy ? null : onToggleRsvp,
                              ),
                      ),
                      const SizedBox(width: AppDimens.space3),
                      if (event.rsvped)
                        TextButton(
                          onPressed: busy ? null : onToggleRsvp,
                          child: Text(busy ? '...' : 'Cancel', style: AppTextStyles.bodyBold(color: AppColors.alert)),
                        )
                      else
                        TextButton(
                          onPressed: () {},
                          child: Text('Details', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
