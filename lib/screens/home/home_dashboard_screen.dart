import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../config/app_config.dart';
import '../../data/profile_options.dart';
import '../../models/match_card.dart';
import '../../models/profile.dart';
import '../../models/sound.dart';
import '../../repositories/daily_spark_repository.dart';
import '../../repositories/home_repository.dart';
import '../../repositories/sound_repository.dart';
import '../../repositories/spotlight_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/daily_spark_card.dart';
import '../../widgets/member_avatar.dart';

/// Home — dashboard screens 01–05 (mobile API v3.6 §2).
///
/// Greeting + bell, the Daily Spark, three tiles (Pray & Connect from
/// `connect_usage`, Membership and Covenant Points from `GET /home`),
/// "Today's matches" (first unlocked item from `GET /matches`, same seed
/// as the Matches tab) and The Covenant Sound.
class HomeDashboardScreen extends StatefulWidget {
  const HomeDashboardScreen({super.key});

  @override
  State<HomeDashboardScreen> createState() => _HomeDashboardScreenState();
}

class _HomeDashboardScreenState extends State<HomeDashboardScreen> {
  final _homeRepository = HomeRepository();
  final _spotlightRepository = SpotlightRepository();
  final _soundRepository = SoundRepository();
  final _sparkRepository = DailySparkRepository();

  HomeData? _home;
  DailySpark? _spark;
  ConnectUsage _usage = const ConnectUsage();
  List<MatchCard> _matches = [];
  bool _profileReady = true;
  bool _noProfile = false;
  /// v4.5 §11: `popular` from GET /sound — the "Listen. Reflect. Connect." strip.
  List<Sound> _popular = const [];
  bool _loading = true;
  final Set<String> _sent = {};
  final Set<String> _saved = {};
  final Set<String> _busy = {};
  Timer? _autoRefreshTimer;

  @override
  void initState() {
    super.initState();
    _load();
    _autoRefreshTimer = Timer.periodic(const Duration(seconds: 60), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && _home == null) setState(() => _loading = true);
    try {
      final results = await Future.wait<Object?>([
        _homeRepository.fetchHome(),
        _sparkRepository.today().catchError((_) => null),
        _spotlightRepository.fetchConnectUsage().catchError((_) => _usage),
        _spotlightRepository
            .fetchMatches()
            .then<MatchesResult?>((m) => m)
            .catchError((_) => null),
        _soundRepository.home().then<List<Sound>?>((h) => h.popular).catchError((_) => null),
      ]);
      if (!mounted) return;
      final matches = results[3] as MatchesResult?;
      final sounds = results[4] as List<Sound>?;
      setState(() {
        _home = results[0] as HomeData;
        _noProfile = false;
        _spark = results[1] as DailySpark?;
        _usage = results[2] as ConnectUsage;
        if (matches != null) {
          _matches = matches.matches.where((m) => !m.locked).take(2).toList();
          _profileReady = matches.profileReady;
        }
        if (sounds != null) _popular = sounds;
      });
      // Show SAVED on matches already saved (v3.7 §2.3).
      final keys = await _spotlightRepository.savedKeys().catchError((_) => <String>{});
      if (mounted) {
        setState(() {
          for (final m in _matches) {
            if (keys.contains(SpotlightRepository.candidateKey(m.id))) _saved.add(m.id);
          }
        });
      }
    } on HomeNoProfileException {
      if (mounted) setState(() => _noProfile = true);
    } catch (error) {
      if (mounted && !silent) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning,';
    if (h < 17) return 'Good afternoon,';
    return 'Good evening,';
  }

  Future<void> _prayAndConnect(MatchCard match) async {
    setState(() => _busy.add(match.id));
    try {
      await _spotlightRepository.sendConnectionRequest(match.id);
      if (!mounted) return;
      setState(() => _sent.add(match.id));
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pray & Connect request sent.')));
      final usage = await _spotlightRepository.fetchConnectUsage().catchError((_) => _usage);
      if (mounted) setState(() => _usage = usage);
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _busy.remove(match.id));
    }
  }

  Future<void> _toggleSave(MatchCard match) async {
    final saved = _saved.contains(match.id);
    setState(() => saved ? _saved.remove(match.id) : _saved.add(match.id));
    try {
      if (saved) {
        await _spotlightRepository.unsaveMatch(match.id);
      } else {
        await _spotlightRepository.saveMatch(match.id);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => saved ? _saved.add(match.id) : _saved.remove(match.id));
      BackendError.showSnackBar(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = _home?.me;
    final firstName = (me?.name ?? '').trim().split(' ').first;
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
            : _noProfile
                ? _NoProfile(onStart: () => context.go('/questionnaire'), onRetry: _load)
                : RefreshIndicator(
                    onRefresh: _load,
                    color: AppColors.lime,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space5, AppDimens.pageMargin, AppDimens.space8),
                      children: [
                        _header(firstName.isEmpty ? 'Friend' : firstName),
                        const SizedBox(height: AppDimens.space6),
                        if (_spark != null) ...[
                          DailySparkCard(spark: _spark!, onAnswered: () => _load(silent: true)),
                          const SizedBox(height: AppDimens.space4),
                        ],
                        _tiles(me),
                        const SizedBox(height: AppDimens.space6),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(child: Text("Today's matches", style: AppTextStyles.displaySmall().copyWith(fontSize: 24))),
                            GestureDetector(
                              // "See all" opens Browse all (every member + search).
                              onTap: () => context.go('/matches?view=browse'),
                              child: Text('See all', style: AppTextStyles.bodyBold(color: AppColors.lime).copyWith(fontSize: 14)),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppDimens.space3),
                        if (!_profileReady)
                          _Note(text: 'Complete your profile to see matches.', action: 'Edit profile', onTap: () => context.push('/profile/settings/edit'))
                        else if (_matches.isEmpty)
                          const _Note(text: 'Your matches for today are on their way.')
                        else
                          // Two of today's matches; the Matches tab has the rest.
                          for (final m in _matches.take(2)) ...[
                            _MatchStrip(
                              match: m,
                              sent: _sent.contains(m.id),
                              saved: _saved.contains(m.id),
                              busy: _busy.contains(m.id),
                              limitReached: _usage.exhausted,
                              onOpen: () => context.push('/matches/member/${m.id}', extra: m.percent),
                              onConnect: () => _prayAndConnect(m),
                              onSave: () => _toggleSave(m),
                            ),
                            const SizedBox(height: AppDimens.space3),
                          ],
                        if (_popular.isNotEmpty) ...[
                          const SizedBox(height: AppDimens.space4),
                          _SoundStrip(
                            sounds: _popular,
                            onOpen: (s) => context.push('/community/sound/${s.id}'),
                            onAll: () => context.push('/community/sound'),
                          ),
                        ],
                      ],
                    ),
                  ),
      ),
    );
  }

  Widget _header(String name) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_greeting(), style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 15)),
              Text(name, style: AppTextStyles.displayMedium().copyWith(fontSize: 32)),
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
                child: Icon(Icons.notifications_none, color: AppColors.cream, size: 26),
              ),
              if ((_home?.unreadNotifications ?? 0) > 0)
                Positioned(
                  top: 4,
                  right: 4,
                  child: Container(width: 9, height: 9, decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.lime)),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _tiles(Profile? me) {
    Widget tile(String label, String value, {Color? valueColor, String? route}) => Expanded(
          child: GestureDetector(
          onTap: route == null ? null : () => context.push(route),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3, vertical: AppDimens.space4),
            decoration: BoxDecoration(color: AppColors.cardFillDark, border: Border.all(color: AppColors.cardBorderDark)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTextStyles.label(color: AppColors.muted).copyWith(fontSize: 9.5)),
                const SizedBox(height: AppDimens.space2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(value, style: AppTextStyles.bodyBold(color: valueColor ?? AppColors.cream).copyWith(fontSize: 17)),
                ),
              ],
            ),
          ),
          ),
        );
    return Row(
      children: [
        tile('PRAY & CONNECT', _usage.label),
        const SizedBox(width: AppDimens.space2),
        tile('MEMBERSHIP', tierDisplayName(me?.membershipTier), valueColor: AppColors.lime),
        const SizedBox(width: AppDimens.space2),
        tile('COVENANT POINTS', '${_home?.pointsBalance ?? 0}', route: '/profile/points'),
      ],
    );
  }
}

/// The "Today's matches" card on Home.
class _MatchStrip extends StatelessWidget {
  const _MatchStrip({
    required this.match,
    required this.sent,
    required this.saved,
    required this.busy,
    required this.limitReached,
    required this.onOpen,
    required this.onConnect,
    required this.onSave,
  });

  final MatchCard match;
  final bool sent;
  final bool saved;
  final bool busy;
  final bool limitReached;
  final VoidCallback onOpen;
  final VoidCallback onConnect;
  final VoidCallback onSave;

  static const _tileFill = Color(0xFF262D0F);
  static const _tileLetter = Color(0xFF6E735C);

  @override
  Widget build(BuildContext context) {
    final hasPhoto = (match.photoUrl ?? '').isNotEmpty;
    final firstName = (match.fullName ?? 'Member').trim().split(' ').first;
    final sub = [
      if ((match.location ?? '').isNotEmpty) match.location!,
      if (match.percent != null) '${match.percent}% match',
    ].join(' · ');
    final String connectLabel = sent
        ? 'REQUEST SENT'
        : limitReached
            ? 'DAILY LIMIT REACHED'
            : busy
                ? 'SENDING…'
                : 'PRAY & CONNECT';
    return GestureDetector(
      onTap: onOpen,
      child: Container(
        height: 200,
        decoration: BoxDecoration(color: AppColors.cardFillDark, border: Border.all(color: AppColors.cardBorderDark)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 120,
              child: hasPhoto
                  ? MemberAvatar(storagePath: match.photoUrl, bucket: AppConfig.bucketProfilePhotos)
                  : Container(
                      color: _tileFill,
                      alignment: Alignment.center,
                      child: Text(match.displayInitial, style: AppTextStyles.displayLarge(color: _tileLetter).copyWith(fontSize: 64)),
                    ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(AppDimens.space4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$firstName${match.age != null ? ', ${match.age}' : ''}',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTextStyles.displaySmall().copyWith(fontSize: 22)),
                    const SizedBox(height: 4),
                    Text(sub, style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 13)),
                    if ((match.quote ?? '').isNotEmpty) ...[
                      const SizedBox(height: AppDimens.space2),
                      Text('“${match.quote}”',
                          maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTextStyles.body().copyWith(fontSize: 13)),
                    ],
                    const Spacer(),
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: SizedBox(
                            height: 40,
                            child: ElevatedButton(
                              onPressed: sent || limitReached || busy ? null : onConnect,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.lime,
                                foregroundColor: AppColors.lightForeground,
                                disabledBackgroundColor: AppColors.lime.withOpacity(0.35),
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(horizontal: 6),
                                shape: const RoundedRectangleBorder(),
                              ),
                              child: FittedBox(child: Text(connectLabel, style: AppTextStyles.bodyBold(color: AppColors.lightForeground).copyWith(fontSize: 12))),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppDimens.space2),
                        Expanded(
                          flex: 2,
                          child: SizedBox(
                            height: 40,
                            child: OutlinedButton(
                              onPressed: onSave,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.cream,
                                side: BorderSide(color: AppColors.cream.withOpacity(0.3)),
                                padding: const EdgeInsets.symmetric(horizontal: 6),
                                shape: const RoundedRectangleBorder(),
                              ),
                              child: FittedBox(child: Text(saved ? 'SAVED' : 'SAVE', style: AppTextStyles.bodyBold().copyWith(fontSize: 12))),
                            ),
                          ),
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
    );
  }
}

class _SoundStrip extends StatelessWidget {
  const _SoundStrip({required this.sounds, required this.onOpen, required this.onAll});
  final List<Sound> sounds;
  final ValueChanged<Sound> onOpen;
  final VoidCallback onAll;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text('THE COVENANT SOUND', style: AppTextStyles.label(color: AppColors.lime))),
            GestureDetector(onTap: onAll, child: Text('See all', style: AppTextStyles.secondary(color: AppColors.lime))),
          ],
        ),
        const SizedBox(height: 4),
        Text('Listen. Reflect. Connect.', style: AppTextStyles.displaySmall().copyWith(fontSize: 20)),
        const SizedBox(height: AppDimens.space3),
        SizedBox(
          height: 150,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: sounds.length,
            separatorBuilder: (_, __) => const SizedBox(width: AppDimens.space3),
            itemBuilder: (_, i) {
              final s = sounds[i];
              return GestureDetector(
                onTap: () => onOpen(s),
                child: SizedBox(
                  width: 170,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AspectRatio(
                        aspectRatio: 16 / 9,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Container(
                              color: const Color(0xFF15190A),
                              child: s.thumbnailUrl == null
                                  ? const Icon(Icons.graphic_eq, color: AppColors.muted)
                                  : Image.network(s.thumbnailUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.graphic_eq, color: AppColors.muted)),
                            ),
                            const Center(child: Icon(Icons.play_circle_fill, color: Colors.white70, size: 30)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(s.title, style: AppTextStyles.bodyBold(), maxLines: 2, overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.text, this.action, this.onTap});
  final String text;
  final String? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppDimens.space4),
      decoration: BoxDecoration(color: AppColors.cardFillDark, border: Border.all(color: AppColors.cardBorderDark)),
      child: Row(
        children: [
          Expanded(child: Text(text, style: AppTextStyles.body(color: AppColors.muted))),
          if (action != null && onTap != null)
            TextButton(onPressed: onTap, child: Text(action!, style: AppTextStyles.bodyBold(color: AppColors.lime))),
        ],
      ),
    );
  }
}

class _NoProfile extends StatelessWidget {
  const _NoProfile({required this.onStart, required this.onRetry});
  final VoidCallback onStart;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppDimens.pageMargin),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text("Your profile isn't set up yet", style: AppTextStyles.displaySmall(), textAlign: TextAlign.center),
            const SizedBox(height: AppDimens.space2),
            Text('Answer the Spotlight questions to get started.', style: AppTextStyles.secondary(), textAlign: TextAlign.center),
            const SizedBox(height: AppDimens.space5),
            PrimaryButton(label: 'START', onPressed: onStart, fullWidth: false),
            TextButton(onPressed: onRetry, child: Text('Try again', style: AppTextStyles.body(color: AppColors.muted))),
          ],
        ),
      ),
    );
  }
}
