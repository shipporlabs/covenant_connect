import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../models/event.dart';
import '../../repositories/events_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/avatar_placeholder.dart';

class _Tile {
  const _Tile({required this.icon, required this.title, required this.subtitle, required this.route});
  final IconData icon;
  final String title;
  final String subtitle;
  final String route;
}

const _tiles = [
  _Tile(icon: Icons.favorite_border, title: 'Love Stories', subtitle: 'Couples who met here', route: '/community/love-stories'),
  _Tile(icon: Icons.calendar_today_outlined, title: 'Events', subtitle: 'Meet-ups and webinars', route: '/community/events'),
  _Tile(icon: Icons.help_outline, title: 'Ask & Learn', subtitle: 'Questions answered', route: '/community/ask-and-learn'),
  _Tile(icon: Icons.menu_book_outlined, title: 'Daily Wisdom', subtitle: 'A verse and a thought', route: '/community/daily-wisdom'),
  _Tile(icon: Icons.graphic_eq, title: 'Covenant Sound', subtitle: 'Listen. Reflect. Connect.', route: '/community/sound'),
  _Tile(icon: Icons.shopping_bag_outlined, title: 'Sparks', subtitle: 'Gifts and services', route: '/community/sparks'),
];

/// Matches "21-community-hub": a 2-column tile grid fronting the various
/// community surfaces, plus a "Happening now" card pulled from the same
/// `community_events` data EventsScreen uses.
class CommunityHubScreen extends StatefulWidget {
  const CommunityHubScreen({super.key});

  @override
  State<CommunityHubScreen> createState() => _CommunityHubScreenState();
}

class _CommunityHubScreenState extends State<CommunityHubScreen> {
  final _eventsRepository = EventsRepository();
  AppEvent? _happeningNow;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      // v4.3: the first live event, else the next upcoming one.
      final d = await _eventsRepository.overview();
      final next = d.live.isNotEmpty ? d.live.first : (d.upcoming.isNotEmpty ? d.upcoming.first : null);
      if (mounted) setState(() => _happeningNow = next);
    } catch (_) {
      // The hub still works without the event card.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppDimens.space3),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Community', style: AppTextStyles.heading().copyWith(fontSize: 18)),
                  TextButton(onPressed: () {}, child: Text('Search', style: AppTextStyles.bodyBold(color: AppColors.lime))),
                ],
              ),
              const SizedBox(height: AppDimens.space2),
              Text(
                'Everything the family is doing this week — stories, teaching, worship and services.',
                style: AppTextStyles.secondary(),
              ),
              const SizedBox(height: AppDimens.space6),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: AppDimens.space3,
                  crossAxisSpacing: AppDimens.space3,
                  childAspectRatio: 1.55,
                ),
                itemCount: _tiles.length,
                itemBuilder: (context, i) {
                  final tile = _tiles[i];
                  return InkWell(
                    onTap: () => context.push(tile.route),
                    child: Container(
                      padding: const EdgeInsets.all(AppDimens.space4),
                      decoration: BoxDecoration(
                        color: AppColors.cardFillDark,
                        border: const Border(top: BorderSide(color: AppColors.lime, width: 2)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(tile.icon, color: AppColors.lime, size: 22),
                          const Spacer(),
                          Text(tile.title, style: AppTextStyles.bodyBold()),
                          const SizedBox(height: 2),
                          Text(tile.subtitle, style: AppTextStyles.secondary()),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: AppDimens.space6),
              if (_loading)
                const Center(child: CircularProgressIndicator(color: AppColors.lime))
              else if (_happeningNow != null) ...[
                Text(_happeningNow!.isLive ? 'HAPPENING NOW' : 'NEXT EVENT', style: AppTextStyles.label(color: AppColors.muted)),
                const SizedBox(height: AppDimens.space3),
                InkWell(
                  onTap: () => context.push('/community/events/${_happeningNow!.id}'),
                  child: Container(
                    padding: const EdgeInsets.all(AppDimens.space3),
                    decoration: BoxDecoration(
                      color: AppColors.cardFillDark,
                      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                      border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                    ),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                          child: const SizedBox(width: 56, height: 56, child: AvatarPlaceholder()),
                        ),
                        const SizedBox(width: AppDimens.space3),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_happeningNow!.title, style: AppTextStyles.bodyBold()),
                              const SizedBox(height: 2),
                              Text(_happeningNow!.whenLabel ?? eventDayLabel(_happeningNow!), style: AppTextStyles.secondary()),
                            ],
                          ),
                        ),
                        Text(_happeningNow!.isLive ? 'JOIN' : (_happeningNow!.isGoing ? 'GOING' : 'RSVP'),
                            style: AppTextStyles.label(color: AppColors.lime)),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: AppDimens.space8),
            ],
          ),
        ),
      ),
    );
  }
}
