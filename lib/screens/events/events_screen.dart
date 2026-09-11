import 'package:flutter/material.dart';
import '../../data/mock_data.dart';
import '../../models/community_event.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/avatar_placeholder.dart';
import '../../widgets/screen_header.dart';

/// Matches image 9. In the source design this screen is what the "Home"
/// tab lands on, so it's wired to bottom-nav index 0 in the router.
class EventsScreen extends StatefulWidget {
  const EventsScreen({super.key});

  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  int _tab = 0;
  final _tabs = const ['Upcoming', 'My RSVPs', 'Past'];

  @override
  Widget build(BuildContext context) {
    final events = MockData.events;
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
                child: ListView.separated(
                  itemCount: events.length,
                  separatorBuilder: (_, __) => const SizedBox(height: AppDimens.space4),
                  itemBuilder: (context, i) => _EventCard(event: events[i]),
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
  const _EventCard({required this.event});
  final CommunityEvent event;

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
                  Positioned.fill(child: AvatarPlaceholder(seed: event.avatarSeed)),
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
                            : PrimaryButton(label: 'RSVP', onPressed: () {}),
                      ),
                      const SizedBox(width: AppDimens.space4),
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
