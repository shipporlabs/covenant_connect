import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../config/app_config.dart';
import '../../data/mock_data.dart';
import '../../models/profile.dart';
import '../../models/sound_item.dart';
import '../../models/spotlight_candidate.dart';
import '../../repositories/notifications_repository.dart';
import '../../repositories/profile_repository.dart';
import '../../repositories/sound_repository.dart';
import '../../repositories/spotlight_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/member_avatar.dart';

/// The real Home tab, matching "15-dashboard": greeting + bell, a daily
/// prayer prompt, two quota/tier stat cards, a "Today's matches" preview
/// with inline Pray & Connect / Save actions, and a Covenant Sound
/// teaser. This replaces EventsScreen as bottom-nav index 0 — Events now
/// lives under the Community tab, matching the new 5-tab structure
/// (Home / Matches / Chats / Community / Profile) shown in these designs.
class HomeDashboardScreen extends StatefulWidget {
  const HomeDashboardScreen({super.key});

  @override
  State<HomeDashboardScreen> createState() => _HomeDashboardScreenState();
}

class _HomeDashboardScreenState extends State<HomeDashboardScreen> {
  final _profileRepository = ProfileRepository();
  final _spotlightRepository = SpotlightRepository();
  final _soundRepository = SoundRepository();
  final _notificationsRepository = NotificationsRepository();

  Profile? _profile;
  List<SpotlightCandidate> _matches = [];
  SoundItem? _featuredSound;
  int _connectsUsed = 0;
  int _connectsLimit = 0;
  int _unreadNotifications = 0;
  bool _loading = true;
  final Set<String> _busyKeys = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        _profileRepository.myProfile(),
        _spotlightRepository.spotlightCandidates(),
        _spotlightRepository.connectUsage(),
        _soundRepository.fetchAll(),
        _notificationsRepository.fetchAll(),
      ]);

      final usage = results[2] as Map<String, dynamic>;

      if (mounted) {
        setState(() {
          _profile = results[0] as Profile;
          _matches = (results[1] as List<SpotlightCandidate>).take(2).toList();
          _connectsUsed = _extractInt(usage, ['connects_used', 'used', 'matches_used', 'count']);
          _connectsLimit = _extractInt(usage, ['connects_limit', 'limit', 'matches_limit', 'daily_limit']);
          final sounds = results[3] as List<SoundItem>;
          _featuredSound = sounds.isNotEmpty ? sounds.first : null;
          _unreadNotifications = (results[4] as List).where((n) => n.read == false).length;
        });
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// `connect_usage()`'s exact key names aren't given in the integration
  /// guide beyond "how many matches/connects/views are left today" — this
  /// tries a handful of likely names rather than assuming one, and falls
  /// back to 0 (shown as "0 of 0 left") rather than crashing the
  /// dashboard. Confirm the real shape against
  /// `src/integrations/supabase/types.ts` and simplify this once known.
  static int _extractInt(Map<String, dynamic> map, List<String> candidates) {
    for (final key in candidates) {
      final value = map[key];
      if (value is int) return value;
      if (value is num) return value.toInt();
    }
    return 0;
  }

  Future<void> _prayAndConnect(SpotlightCandidate candidate) async {
    final profileId = candidate.profileId;
    if (profileId == null) return;
    setState(() => _busyKeys.add(candidate.key));
    try {
      await _spotlightRepository.sendConnectionRequest(profileId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pray & Connect request sent.')));
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _busyKeys.remove(candidate.key));
    }
  }

  Future<void> _save(SpotlightCandidate candidate) async {
    final profileId = candidate.profileId;
    if (profileId == null) return;
    try {
      await _spotlightRepository.saveMatch(profileId);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved.')));
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final prompt = MockData.promptForToday();

    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
            : RefreshIndicator(
                onRefresh: _load,
                color: AppColors.lime,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: AppDimens.space3),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Good morning,', style: AppTextStyles.body(color: AppColors.muted)),
                                Text(_profile?.name ?? 'Friend', style: AppTextStyles.displaySmall()),
                              ],
                            ),
                          ),
                          GestureDetector(
                            onTap: () => context.push('/notifications'),
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                const Padding(
                                  padding: EdgeInsets.all(AppDimens.space2),
                                  child: Icon(Icons.notifications_none, color: AppColors.cream, size: 24),
                                ),
                                if (_unreadNotifications > 0)
                                  Positioned(
                                    top: 4,
                                    right: 4,
                                    child: Container(
                                      width: 8,
                                      height: 8,
                                      decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.lime),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppDimens.space4),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(AppDimens.space4),
                        decoration: BoxDecoration(
                          color: AppColors.cardFillDark,
                          borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                          border: Border.all(color: AppColors.lime, width: AppDimens.borderWidth),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text("TODAY'S PRAYER PROMPT", style: AppTextStyles.label(color: AppColors.lime)),
                            const SizedBox(height: AppDimens.space2),
                            Text(prompt['verse'] ?? '', style: AppTextStyles.body()),
                            const SizedBox(height: 2),
                            Text(prompt['reference'] ?? '', style: AppTextStyles.secondary()),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppDimens.space3),
                      Row(
                        children: [
                          Expanded(
                            child: AppCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('PRAY & CONNECT', style: AppTextStyles.label(color: AppColors.muted)),
                                  const SizedBox(height: AppDimens.space2),
                                  Text('${(_connectsLimit - _connectsUsed).clamp(0, 999)} of $_connectsLimit left',
                                      style: AppTextStyles.bodyBold()),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: AppDimens.space3),
                          Expanded(
                            child: AppCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('MEMBERSHIP', style: AppTextStyles.label(color: AppColors.muted)),
                                  const SizedBox(height: AppDimens.space2),
                                  Text(_profile?.displayTier ?? 'Seeker', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppDimens.space6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text("Today's matches", style: AppTextStyles.displaySmall().copyWith(fontSize: 16)),
                          TextButton(
                            onPressed: () => context.go('/matches'),
                            child: Text('See all', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppDimens.space3),
                      if (_matches.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: AppDimens.space4),
                          child: Text("No matches yet today — check back soon.", style: AppTextStyles.secondary()),
                        )
                      else
                        for (final match in _matches) ...[
                          _MatchPreviewCard(
                            candidate: match,
                            busy: _busyKeys.contains(match.key),
                            onPrayAndConnect: () => _prayAndConnect(match),
                            onSave: () => _save(match),
                            onTap: () => context.push('/matches/member/${match.key}'),
                          ),
                          const SizedBox(height: AppDimens.space3),
                        ],
                      const SizedBox(height: AppDimens.space3),
                      if (_featuredSound != null)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(AppDimens.space4),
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
                                    Text('THE COVENANT SOUND', style: AppTextStyles.label(color: AppColors.lime)),
                                    const SizedBox(height: AppDimens.space2),
                                    Text(_featuredSound!.title, style: AppTextStyles.displaySmall().copyWith(fontSize: 15)),
                                    const SizedBox(height: 2),
                                    Text(_featuredSound!.duration, style: AppTextStyles.secondary()),
                                  ],
                                ),
                              ),
                              GestureDetector(
                                onTap: () => context.push('/community/sound'),
                                child: Container(
                                  width: 40,
                                  height: 40,
                                  decoration: const BoxDecoration(shape: BoxShape.circle, border: Border.fromBorderSide(BorderSide(color: AppColors.lime))),
                                  child: const Icon(Icons.play_arrow, color: AppColors.lime),
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: AppDimens.space8),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

class _MatchPreviewCard extends StatelessWidget {
  const _MatchPreviewCard({
    required this.candidate,
    required this.busy,
    required this.onPrayAndConnect,
    required this.onSave,
    required this.onTap,
  });

  final SpotlightCandidate candidate;
  final bool busy;
  final VoidCallback onPrayAndConnect;
  final VoidCallback onSave;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
      child: Container(
        decoration: BoxDecoration(border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth)),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 96,
                child: GestureDetector(
                  onTap: onTap,
                  child: MemberAvatar(storagePath: candidate.photoUrl, bucket: AppConfig.bucketProfilePhotos),
                ),
              ),
              Expanded(
                child: Container(
                  color: AppColors.ink,
                  padding: const EdgeInsets.all(AppDimens.space4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GestureDetector(
                        onTap: onTap,
                        child: Text(
                          '${candidate.name ?? 'Member'}${candidate.age != null ? ', ${candidate.age}' : ''}',
                          style: AppTextStyles.displaySmall().copyWith(fontSize: 15),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [candidate.location, candidate.isVerified ? 'Verified' : null].whereType<String>().join(' · '),
                        style: AppTextStyles.secondary(),
                      ),
                      if (candidate.tags.isNotEmpty) ...[
                        const SizedBox(height: AppDimens.space2),
                        Text('"${candidate.tags.first}"', style: AppTextStyles.body().copyWith(fontStyle: FontStyle.italic)),
                      ],
                      const SizedBox(height: AppDimens.space3),
                      Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 32,
                              child: PrimaryButton(
                                label: busy ? '...' : 'Pray & Connect',
                                onPressed: busy ? null : onPrayAndConnect,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppDimens.space2),
                          SizedBox(
                            height: 32,
                            child: SecondaryButton(label: 'Save', onPressed: onSave, fullWidth: false),
                          ),
                        ],
                      ),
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
