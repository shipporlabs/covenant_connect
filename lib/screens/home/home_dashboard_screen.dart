import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../config/app_config.dart';
import '../../data/mock_data.dart';
import '../../models/match_card.dart';
import '../../models/profile.dart';
import '../../models/sound_item.dart';
import '../../repositories/home_repository.dart';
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
  final _homeRepository = HomeRepository();
  final _spotlightRepository = SpotlightRepository();
  final _soundRepository = SoundRepository();

  Profile? _profile;
  List<MatchCard> _matches = [];
  bool _profileReady = true;
  SoundItem? _featuredSound;
  int _connectsUsed = 0;
  int _connectsLimit = 0;
  int _unreadNotifications = 0;
  bool _loading = true;
  final Set<String> _busyKeys = {};
  Timer? _autoRefreshTimer;

  @override
  void initState() {
    super.initState();
    _load();
    // "Let refresh auto" — keep the dashboard's numbers (quota, matches,
    // unread count) current in the background without the member having
    // to pull down manually. Silent on failure so a transient network
    // blip doesn't pop a snackbar over whatever they're doing.
    _autoRefreshTimer = Timer.periodic(const Duration(seconds: 30), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final results = await Future.wait([
        // v3.3: one call for the profile row, unread/pending counts and
        // Points. Replaces `my_profile()` + the notifications list.
        _homeRepository.fetchHome(),
        _spotlightRepository.fetchMatches().catchError(
              (_) => const MatchesResult(tier: 'free', profileReady: false, verifiedOnly: false, widened: false, total: 0),
            ),
        _spotlightRepository.connectUsage(),
        _soundRepository.fetchAll(),
      ]);

      final home = results[0] as HomeData;

      final matchesResult = results[1] as MatchesResult;
      final usage = results[2] as Map<String, dynamic>;

      if (mounted) {
        setState(() {
          _profile = home.me;
          _matches = matchesResult.matches.take(2).toList();
          _profileReady = matchesResult.profileReady;
          _connectsUsed = _extractInt(usage, ['connects_used', 'used', 'matches_used', 'count']);
          _connectsLimit = _extractInt(usage, ['connects_limit', 'limit', 'matches_limit', 'daily_limit']);
          final sounds = results[3] as List<SoundItem>;
          _featuredSound = sounds.isNotEmpty ? sounds.first : null;
          _unreadNotifications = home.unreadNotifications;
        });
      }
    } catch (error) {
      if (mounted && !silent) BackendError.showSnackBar(context, error);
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

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning,';
    if (h < 17) return 'Good afternoon,';
    return 'Good evening,';
  }

  Future<void> _prayAndConnect(MatchCard match) async {
    if (match.locked) return;
    setState(() => _busyKeys.add(match.id));
    try {
      await _spotlightRepository.sendConnectionRequest(match.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pray & Connect request sent.')));
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _busyKeys.remove(match.id));
    }
  }

  Future<void> _save(MatchCard match) async {
    if (match.locked) return;
    try {
      await _spotlightRepository.saveMatch(match.id);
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
                                Text(_greeting(), style: AppTextStyles.body(color: AppColors.muted)),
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
                          color: AppColors.cardFillActive,
                          borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                          border: Border.all(color: AppColors.lime.withOpacity(0.55), width: AppDimens.borderWidth),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text("TODAY'S PRAYER PROMPT", style: AppTextStyles.label(color: AppColors.lime)),
                            const SizedBox(height: AppDimens.space2),
                            Text('\u201C${prompt['verse'] ?? ''}\u201D', style: AppTextStyles.body().copyWith(height: 1.35)),
                            if ((prompt['reference'] ?? '').isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(prompt['reference']!, style: AppTextStyles.secondary()),
                            ],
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
                      if (!_profileReady)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: AppDimens.space4),
                          child: Text(
                            "Finish a few more profile answers to start getting matches.",
                            style: AppTextStyles.secondary(),
                          ),
                        )
                      else if (_matches.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: AppDimens.space4),
                          child: Text("No matches yet today — check back soon.", style: AppTextStyles.secondary()),
                        )
                      else
                        for (final match in _matches) ...[
                          _MatchPreviewCard(
                            match: match,
                            busy: _busyKeys.contains(match.id),
                            onPrayAndConnect: () => _prayAndConnect(match),
                            onSave: () => _save(match),
                            onTap: match.locked ? () => context.push('/profile/membership') : () => context.push('/matches/member/${match.id}', extra: match.percent),
                          ),
                          const SizedBox(height: AppDimens.space3),
                        ],
                      const SizedBox(height: AppDimens.space3),
                      if (_featuredSound != null)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(AppDimens.space4),
                          decoration: BoxDecoration(
                            color: AppColors.cardFillActive,
                            borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                            border: Border.all(color: AppColors.lime.withOpacity(0.55), width: AppDimens.borderWidth),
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
                                    Text(
                                      (_featuredSound!.description ?? '').isNotEmpty
                                          ? _featuredSound!.description!
                                          : _featuredSound!.duration,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTextStyles.secondary(),
                                    ),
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

/// A single match card, matching the "15-dashboard" design: a square
/// tile on the left (the photo, or a large serif initial when there is
/// none), name + age, location, a one-line quote, and two square actions.
///
/// **Locked cards** (v3 guide, explicit instruction): "blur the photo,
/// show only the initial and add an Upgrade button. Don't allow
/// connecting." — so a locked card shows a blurred tile with
/// [MatchCard.initial], no Pray & Connect / Save, and taps through to
/// Membership instead of the profile.
class _MatchPreviewCard extends StatelessWidget {
  const _MatchPreviewCard({
    required this.match,
    required this.busy,
    required this.onPrayAndConnect,
    required this.onSave,
    required this.onTap,
  });

  final MatchCard match;
  final bool busy;
  final VoidCallback onPrayAndConnect;
  final VoidCallback onSave;
  final VoidCallback onTap;

  static const _tileFill = Color(0xFF262D0F);
  static const _tileLetter = Color(0xFF7A8159);

  String get _initial {
    if ((match.initial ?? '').isNotEmpty) return match.initial!;
    final n = (match.fullName ?? '').trim();
    return n.isEmpty ? '?' : n[0].toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final hasPhoto = (match.photoUrl ?? '').isNotEmpty;
    final initialTile = Container(
      color: _tileFill,
      alignment: Alignment.center,
      child: Text(_initial, style: AppTextStyles.displayLarge(color: _tileLetter).copyWith(fontSize: 44)),
    );

    Widget tile;
    if (match.locked) {
      tile = Stack(
        fit: StackFit.expand,
        children: [
          if (hasPhoto)
            ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: MemberAvatar(storagePath: match.photoUrl, bucket: AppConfig.bucketProfilePhotos),
            )
          else
            initialTile,
          Container(
            color: Colors.black.withOpacity(0.35),
            alignment: Alignment.center,
            child: Text(_initial, style: AppTextStyles.displaySmall().copyWith(fontSize: 30)),
          ),
        ],
      );
    } else {
      tile = hasPhoto ? MemberAvatar(storagePath: match.photoUrl, bucket: AppConfig.bucketProfilePhotos) : initialTile;
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.cardFillDark,
          border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
          borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: 108, child: GestureDetector(onTap: onTap, child: tile)),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(AppDimens.space3),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GestureDetector(
                        onTap: onTap,
                        behavior: HitTestBehavior.opaque,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              match.locked
                                  ? '${match.percent ?? '?'}% match'
                                  : '${match.fullName ?? 'Member'}${match.age != null ? ', ${match.age}' : ''}',
                              style: AppTextStyles.displaySmall().copyWith(fontSize: 17),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              match.locked ? 'Upgrade to see who this is' : (match.location ?? ''),
                              style: AppTextStyles.secondary().copyWith(fontSize: 11.5),
                            ),
                            if (!match.locked && match.reasons.isNotEmpty) ...[
                              const SizedBox(height: AppDimens.space2),
                              Text(
                                '\u201C${match.reasons.first}\u201D',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.body().copyWith(fontSize: 12.5, fontStyle: FontStyle.italic, height: 1.3),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: AppDimens.space3),
                      if (match.locked)
                        _ActionButton(label: 'UPGRADE', filled: true, onPressed: onTap)
                      else
                        Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: _ActionButton(
                                label: busy ? '...' : 'PRAY & CONNECT',
                                filled: true,
                                onPressed: busy ? null : onPrayAndConnect,
                              ),
                            ),
                            const SizedBox(width: AppDimens.space2),
                            Expanded(flex: 2, child: _ActionButton(label: 'SAVE', onPressed: onSave)),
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

/// Compact square button used on the match cards: lime fill, or a
/// hairline outline, in small tracked caps.
class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.label, required this.onPressed, this.filled = false});

  final String label;
  final VoidCallback? onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final fg = filled ? AppColors.ink : AppColors.cream;
    return SizedBox(
      height: 32,
      child: Material(
        color: filled ? (onPressed == null ? AppColors.lime.withOpacity(0.4) : AppColors.lime) : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusCard),
          side: filled ? BorderSide.none : BorderSide(color: AppColors.secondaryButtonBorder),
        ),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(AppDimens.radiusCard),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, style: AppTextStyles.bodyBold(color: fg).copyWith(fontSize: 10.5, letterSpacing: 0.6)),
            ),
          ),
        ),
      ),
    );
  }
}