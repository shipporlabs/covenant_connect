import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../config/app_config.dart';
import '../../data/profile_options.dart';
import '../../models/match_card.dart';
import '../../repositories/spotlight_repository.dart';
import '../../services/backend_error.dart';
import '../../services/public_api_client.dart';
import '../browse/browse_screen.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/member_avatar.dart';
import '../../widgets/screen_header.dart';

/// The bottom-nav "Matches" tab — design pack v5 screens 62–65 (one per
/// plan) and 66 (filter sheet), backed by `GET /matches` (mobile API
/// v3.4).
///
/// The server decides everything plan-related: how many cards are
/// revealed, which filters apply, and whether the pool is verified-only.
/// This screen just renders what comes back:
/// - `summary` as the line under the header;
/// - `widened` → "We widened your matches today";
/// - `filters_locked` → an upgrade prompt naming the filters ignored;
/// - locked cards blurred with initial + percent and an Upgrade button
///   (they can't be opened);
/// - `profile_ready: false` → "Complete your profile to see matches".
///
/// "Browse everyone" (`GET /members`) moved behind a link at the top
/// right, at `/matches/browse`.
class MatchesScreen extends StatefulWidget {
  const MatchesScreen({super.key});

  @override
  State<MatchesScreen> createState() => _MatchesScreenState();
}

class _MatchesScreenState extends State<MatchesScreen> {
  final _repository = SpotlightRepository();

  MatchFilters _filters = MatchFilters.empty;
  MatchesResult? _result;
  bool _loading = true;
  bool _failed = false;

  /// `/matches` 404'd with `no_profile`.
  bool _noProfile = false;

  /// `/matches` 404'd with no error body — the route isn't deployed on
  /// this backend yet, so the tab shows Browse (`/members`) as before.
  bool _routeMissing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool showSpinner = true}) async {
    if (showSpinner) {
      setState(() {
        _loading = true;
        _failed = false;
      });
    }
    try {
      final result = await _repository.fetchMatches(filters: _filters).timeout(const Duration(seconds: 20));
      if (mounted) {
        setState(() {
          _result = result;
          _failed = false;
          _noProfile = false;
          _routeMissing = false;
        });
      }
    } on PublicEndpointNotExposedException catch (error) {
      if (mounted) {
        setState(() {
          _noProfile = error.isNoProfile;
          _routeMissing = !error.isNoProfile && (error.serverError ?? '').isEmpty;
          if (!_noProfile && !_routeMissing) _failed = _result == null;
        });
        if (!_noProfile && !_routeMissing) BackendError.showSnackBar(context, error);
      }
    } catch (error) {
      if (mounted) {
        if (_result == null) setState(() => _failed = true);
        BackendError.showSnackBar(context, error);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _upgrade() => context.push('/profile/membership');

  void _open(MatchCard match) {
    if (match.locked) return _upgrade();
    context.push('/matches/member/${match.id}', extra: match.percent);
  }

  void _removeFilter(String name) {
    setState(() => _filters = _filters.without(name));
    _load();
  }

  Future<void> _openFilters() async {
    final result = _result;
    final applied = await showModalBottomSheet<MatchFilters>(
      context: context,
      backgroundColor: AppColors.ink,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppDimens.radiusCard * 2)),
      ),
      builder: (_) => MatchFilterSheet(
        initial: _filters,
        canUse: (name) => result?.canUseFilter(name) ?? MatchFilters.requiredTier(name) == 'free',
        onUpgrade: () {
          Navigator.of(context).pop();
          _upgrade();
        },
      ),
    );
    if (applied != null) {
      setState(() => _filters = applied);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_routeMissing) return const BrowseScreen();
    final result = _result;
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppDimens.space3),
              ScreenHeader(
                title: 'Matches',
                subtitle: result == null ? (_loading ? 'Loading...' : 'Today’s matches') : '${result.planName} plan',
                trailing: TextButton(
                  onPressed: () => context.push('/matches/browse'),
                  child: Text('Browse everyone', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                ),
              ),
              const SizedBox(height: AppDimens.space4),
              _FilterBar(
                filters: _filters,
                lockedNames: result?.filtersLocked ?? const [],
                onOpen: _openFilters,
                onRemove: _removeFilter,
              ),
              const SizedBox(height: AppDimens.space3),
              Expanded(child: _buildBody(result)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(MatchesResult? result) {
    if (_noProfile) {
      return _EmptyState(
        title: 'Finish setting up your profile',
        body: 'Answer the Spotlight questions and we can start finding your matches.',
        actionLabel: 'Start',
        onAction: () => context.go('/questionnaire'),
      );
    }
    if (_loading && result == null) {
      return const Center(child: CircularProgressIndicator(color: AppColors.lime));
    }
    if (result == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_failed ? "Couldn't load your matches." : 'No matches yet.', style: AppTextStyles.body()),
            const SizedBox(height: AppDimens.space3),
            TextButton(onPressed: _load, child: Text('Try again', style: AppTextStyles.bodyBold(color: AppColors.lime))),
          ],
        ),
      );
    }
    if (!result.profileReady) {
      return _EmptyState(
        title: 'Complete your profile to see matches',
        body: 'A few more answers and we can start praying through matches for you.',
        actionLabel: 'Complete my profile',
        onAction: () async {
          await context.push('/profile/settings/edit');
          if (mounted) _load();
        },
      );
    }

    final notices = <Widget>[
      if ((result.summary ?? '').isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: AppDimens.space3),
          child: Text(result.summary!, style: AppTextStyles.secondary().copyWith(fontSize: 11)),
        ),
      if (result.widened)
        const _Notice(icon: Icons.auto_awesome_outlined, text: 'We widened your matches today'),
      if (result.verifiedOnly)
        const _Notice(icon: Icons.verified_outlined, text: 'Showing verified members only'),
      if (result.filtersLocked.isNotEmpty)
        _UpgradeNotice(
          text: '${_joinLabels(result.filtersLocked)} '
              '${result.filtersLocked.length == 1 ? "isn't" : "aren't"} on your ${result.planName} plan, '
              'so ${result.filtersLocked.length == 1 ? 'it was' : 'they were'} ignored.',
          actionLabel: result.nextTier != null ? 'Upgrade to ${tierDisplayName(result.nextTier)}' : 'See plans',
          onAction: _upgrade,
        ),
    ];

    return RefreshIndicator(
      color: AppColors.lime,
      onRefresh: () => _load(showSpinner: false),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverList(delegate: SliverChildListDelegate(notices)),
          if (result.matches.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _EmptyState(
                title: _filters.isEmpty ? 'No matches yet today' : 'No matches for these filters',
                body: _filters.isEmpty ? 'Check back soon — new matches arrive daily.' : 'Try clearing a filter or two.',
                actionLabel: _filters.isEmpty ? null : 'Clear filters',
                onAction: _filters.isEmpty
                    ? null
                    : () {
                        setState(() => _filters = MatchFilters.empty);
                        _load();
                      },
              ),
            )
          else
            SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: AppDimens.space3,
                crossAxisSpacing: AppDimens.space3,
                childAspectRatio: 0.66,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, i) {
                  final match = result.matches[i];
                  return MatchGridCard(
                    match: match,
                    upgradeLabel: result.nextTier != null ? 'Upgrade to ${tierDisplayName(result.nextTier)}' : 'Upgrade',
                    onTap: () => _open(match),
                  );
                },
                childCount: result.matches.length,
              ),
            ),
          if (result.matches.isNotEmpty && !result.isPlatinum && result.total > result.revealed)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: AppDimens.space4),
                child: _UpgradeNotice(
                  text: '${result.total - result.revealed} more '
                      '${result.total - result.revealed == 1 ? 'match is' : 'matches are'} waiting behind your plan.',
                  actionLabel: result.nextTier != null ? 'Upgrade to ${tierDisplayName(result.nextTier)}' : 'See plans',
                  onAction: _upgrade,
                ),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: AppDimens.space6)),
        ],
      ),
    );
  }

  static String _joinLabels(List<String> names) {
    final labels = names.map(MatchFilters.label).toList();
    if (labels.length <= 1) return labels.join();
    return '${labels.sublist(0, labels.length - 1).join(', ')} and ${labels.last}';
  }
}

/// "Filters" button plus one removable chip per active filter. A chip
/// for a filter the server ignored shows a lock.
class _FilterBar extends StatelessWidget {
  const _FilterBar({required this.filters, required this.lockedNames, required this.onOpen, required this.onRemove});

  final MatchFilters filters;
  final List<String> lockedNames;
  final VoidCallback onOpen;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) {
    final active = filters.activeNames;
    return SizedBox(
      height: 34,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          InkWell(
            onTap: onOpen,
            borderRadius: BorderRadius.circular(AppDimens.radiusPill),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3),
              decoration: BoxDecoration(
                color: active.isEmpty ? AppColors.cardFillDark : AppColors.cardFillActive,
                borderRadius: BorderRadius.circular(AppDimens.radiusPill),
                border: Border.all(color: active.isEmpty ? AppColors.cardBorderDark : AppColors.lime),
              ),
              child: Row(
                children: [
                  const Icon(Icons.tune, size: 15, color: AppColors.lime),
                  const SizedBox(width: AppDimens.space1),
                  Text(
                    active.isEmpty ? 'Filters' : 'Filters · ${active.length}',
                    style: AppTextStyles.bodyBold(color: AppColors.lime),
                  ),
                ],
              ),
            ),
          ),
          for (final name in active) ...[
            const SizedBox(width: AppDimens.space2),
            Container(
              padding: const EdgeInsets.only(left: AppDimens.space3, right: AppDimens.space1),
              decoration: BoxDecoration(
                color: AppColors.cardFillDark,
                borderRadius: BorderRadius.circular(AppDimens.radiusPill),
                border: Border.all(color: AppColors.cardBorderDark),
              ),
              child: Row(
                children: [
                  if (lockedNames.contains(name)) ...[
                    const Icon(Icons.lock_outline, size: 12, color: AppColors.muted),
                    const SizedBox(width: 4),
                  ],
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 160),
                    child: Text(
                      filters.describe(name),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.body(color: lockedNames.contains(name) ? AppColors.muted : AppColors.cream),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    onPressed: () => onRemove(name),
                    icon: const Icon(Icons.close, size: 14, color: AppColors.muted),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One card in the deck. Unlocked: photo, percent badge, name/age,
/// location, verified tick, first "reason". Locked: blurred photo,
/// initial and percent only, and an Upgrade button — never opens the
/// profile.
class MatchGridCard extends StatelessWidget {
  const MatchGridCard({super.key, required this.match, required this.onTap, this.upgradeLabel = 'Upgrade'});

  final MatchCard match;
  final VoidCallback onTap;
  final String upgradeLabel;

  static const _tileFill = Color(0xFF262D0F);
  static const _tileLetter = Color(0xFF7A8159);

  @override
  Widget build(BuildContext context) {
    final hasPhoto = (match.photoUrl ?? '').isNotEmpty;
    final initialTile = Container(
      color: _tileFill,
      alignment: Alignment.center,
      child: Text(match.displayInitial, style: AppTextStyles.displayLarge(color: _tileLetter).copyWith(fontSize: 56)),
    );

    final Widget photo;
    if (match.locked) {
      photo = Stack(
        fit: StackFit.expand,
        children: [
          if (hasPhoto)
            ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: MemberAvatar(storagePath: match.photoUrl, bucket: AppConfig.bucketProfilePhotos),
            )
          else
            initialTile,
          Container(
            color: Colors.black.withOpacity(0.4),
            alignment: Alignment.center,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, color: AppColors.cream, size: 18),
                const SizedBox(height: AppDimens.space1),
                Text(match.displayInitial, style: AppTextStyles.displayLarge().copyWith(fontSize: 40)),
              ],
            ),
          ),
        ],
      );
    } else {
      photo = hasPhoto ? MemberAvatar(storagePath: match.photoUrl, bucket: AppConfig.bucketProfilePhotos) : initialTile;
    }

    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.ink,
            border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
            borderRadius: BorderRadius.circular(AppDimens.radiusCard),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    photo,
                    if (match.percent != null)
                      Positioned(
                        top: AppDimens.space2,
                        left: AppDimens.space2,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.lime,
                            borderRadius: BorderRadius.circular(AppDimens.radiusPill),
                          ),
                          child: Text('${match.percent}%', style: AppTextStyles.label(color: AppColors.ink)),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(AppDimens.space2, AppDimens.space2, AppDimens.space2, AppDimens.space2),
                child: match.locked
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${match.percent ?? '?'}% match', style: AppTextStyles.bodyBold()),
                          const SizedBox(height: AppDimens.space1),
                          SizedBox(
                            width: double.infinity,
                            height: 30,
                            child: ElevatedButton(
                              onPressed: onTap,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.lime,
                                foregroundColor: AppColors.ink,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(horizontal: AppDimens.space2),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppDimens.radiusCard)),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(upgradeLabel, style: AppTextStyles.bodyBold(color: AppColors.ink)),
                              ),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  '${match.fullName ?? 'Member'}${match.age != null ? ', ${match.age}' : ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.bodyBold(),
                                ),
                              ),
                              if (match.isVerified) ...[
                                const SizedBox(width: 4),
                                const Icon(Icons.verified, size: 13, color: AppColors.lime),
                              ],
                            ],
                          ),
                          Text(
                            [match.location, match.denomination]
                                .whereType<String>()
                                .where((e) => e.trim().isNotEmpty)
                                .join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.secondary(),
                          ),
                          if (match.reasons.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              match.reasons.first,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.secondary(color: AppColors.lime),
                            ),
                          ],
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

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: AppDimens.space3),
      padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3, vertical: AppDimens.space2),
      decoration: BoxDecoration(
        color: AppColors.cardFillActive,
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        border: Border.all(color: AppColors.lime.withOpacity(0.4)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: AppColors.lime),
          const SizedBox(width: AppDimens.space2),
          Expanded(child: Text(text, style: AppTextStyles.body(color: AppColors.lime))),
        ],
      ),
    );
  }
}

class _UpgradeNotice extends StatelessWidget {
  const _UpgradeNotice({required this.text, required this.actionLabel, required this.onAction});
  final String text;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: AppDimens.space3),
      padding: const EdgeInsets.all(AppDimens.space3),
      decoration: BoxDecoration(
        color: AppColors.cardFillDark,
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        border: Border.all(color: AppColors.cardBorderDark),
      ),
      child: Row(
        children: [
          const Icon(Icons.lock_outline, size: 16, color: AppColors.muted),
          const SizedBox(width: AppDimens.space2),
          Expanded(child: Text(text, style: AppTextStyles.secondary(color: AppColors.cream))),
          const SizedBox(width: AppDimens.space2),
          TextButton(
            onPressed: onAction,
            child: Text(actionLabel, style: AppTextStyles.bodyBold(color: AppColors.lime)),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.title, required this.body, this.actionLabel, this.onAction});
  final String title;
  final String body;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppDimens.space4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, textAlign: TextAlign.center, style: AppTextStyles.displaySmall()),
            const SizedBox(height: AppDimens.space2),
            Text(body, textAlign: TextAlign.center, style: AppTextStyles.secondary()),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: AppDimens.space4),
              PrimaryButton(label: actionLabel!, onPressed: onAction, fullWidth: false),
            ],
          ],
        ),
      ),
    );
  }
}

/// Screen 66 — the filter sheet. Every filter is shown; the ones the
/// member's plan doesn't include carry a lock and the plan that unlocks
/// them, and tapping one offers the upgrade instead of silently doing
/// nothing. Returns the new [MatchFilters] via `Navigator.pop`.
class MatchFilterSheet extends StatefulWidget {
  const MatchFilterSheet({super.key, required this.initial, required this.canUse, required this.onUpgrade});

  final MatchFilters initial;
  final bool Function(String filterName) canUse;
  final VoidCallback onUpgrade;

  @override
  State<MatchFilterSheet> createState() => _MatchFilterSheetState();
}

class _MatchFilterSheetState extends State<MatchFilterSheet> {
  late String? _gender = widget.initial.gender;
  late String? _goal = widget.initial.goal;
  late RangeValues _age = RangeValues(
    (widget.initial.ageMin ?? _ageFloor).toDouble(),
    (widget.initial.ageMax ?? _ageCeiling).toDouble(),
  );
  late String? _denomination = widget.initial.denomination;
  late final TextEditingController _location = TextEditingController(text: widget.initial.location ?? '');
  late String? _timeline = widget.initial.timeline;
  late Set<String> _values = {...widget.initial.values};
  late String? _faithLevel = widget.initial.faithLevel;
  late bool _verified = widget.initial.verified;

  static const _ageFloor = 18;
  static const _ageCeiling = 70;

  @override
  void dispose() {
    _location.dispose();
    super.dispose();
  }

  Future<void> _lockedTap(String name) async {
    final upgrade = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.ink,
        title: Text(MatchFilters.label(name), style: AppTextStyles.bodyBold()),
        content: Text(
          'This filter is on the ${tierDisplayName(MatchFilters.requiredTier(name))} plan and above.',
          style: AppTextStyles.secondary(),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not now')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Upgrade', style: AppTextStyles.bodyBold(color: AppColors.lime)),
          ),
        ],
      ),
    );
    if (upgrade == true && mounted) widget.onUpgrade();
  }

  MatchFilters _build() {
    final ageMin = _age.start.round();
    final ageMax = _age.end.round();
    return MatchFilters(
      gender: _gender,
      goal: _goal,
      ageMin: ageMin > _ageFloor ? ageMin : null,
      ageMax: ageMax < _ageCeiling ? ageMax : null,
      denomination: _denomination,
      location: _location.text.trim().isEmpty ? null : _location.text.trim(),
      timeline: _timeline,
      values: _values.toList(),
      faithLevel: _faithLevel,
      verified: _verified,
    );
  }

  void _reset() {
    setState(() {
      _gender = null;
      _goal = null;
      _age = const RangeValues(_ageFloor * 1.0, _ageCeiling * 1.0);
      _denomination = null;
      _location.clear();
      _timeline = null;
      _values = {};
      _faithLevel = null;
      _verified = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.88),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: AppDimens.space2),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: AppColors.muted.withOpacity(0.5), borderRadius: BorderRadius.circular(2)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space3, AppDimens.space2, 0),
                child: Row(
                  children: [
                    Expanded(child: Text('Filter matches', style: AppTextStyles.displaySmall())),
                    TextButton(onPressed: _reset, child: Text('Reset', style: AppTextStyles.bodyBold(color: AppColors.muted))),
                  ],
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space2, AppDimens.pageMargin, AppDimens.space4),
                  children: [
                    _section('gender', _choices(ProfileOptions.genders, _gender, (v) => setState(() => _gender = v), 'gender')),
                    _section('goal', _choices(ProfileOptions.goals, _goal, (v) => setState(() => _goal = v), 'goal')),
                    _section(
                      'age',
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_age.start.round()} – ${_age.end.round() >= _ageCeiling ? '$_ageCeiling+' : _age.end.round()}',
                            style: AppTextStyles.body(),
                          ),
                          RangeSlider(
                            values: _age,
                            min: _ageFloor.toDouble(),
                            max: _ageCeiling.toDouble(),
                            divisions: _ageCeiling - _ageFloor,
                            activeColor: AppColors.lime,
                            inactiveColor: AppColors.cardBorderDark,
                            onChanged: widget.canUse('age') ? (v) => setState(() => _age = v) : null,
                          ),
                        ],
                      ),
                    ),
                    _section('denomination',
                        _choices(ProfileOptions.denominations, _denomination, (v) => setState(() => _denomination = v), 'denomination')),
                    _section(
                      'location',
                      TextField(
                        controller: _location,
                        enabled: widget.canUse('location'),
                        style: AppTextStyles.body(),
                        decoration: InputDecoration(
                          hintText: 'e.g. Lagos',
                          hintStyle: AppTextStyles.secondary(),
                          isDense: true,
                          filled: true,
                          fillColor: AppColors.cardFillDark,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                            borderSide: BorderSide(color: AppColors.cardBorderDark),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                            borderSide: BorderSide(color: AppColors.cardBorderDark),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                            borderSide: const BorderSide(color: AppColors.lime),
                          ),
                        ),
                      ),
                    ),
                    _section('timeline', _choices(ProfileOptions.timelines, _timeline, (v) => setState(() => _timeline = v), 'timeline')),
                    _section(
                      'values',
                      Wrap(
                        spacing: AppDimens.space2,
                        runSpacing: AppDimens.space2,
                        children: [
                          for (final v in ProfileOptions.withCurrent(ProfileOptions.coreValues, _values))
                            _chip(
                              v,
                              selected: _values.contains(v),
                              name: 'values',
                              onTap: () => setState(() => _values.contains(v) ? _values.remove(v) : _values.add(v)),
                            ),
                        ],
                      ),
                    ),
                    _section('faith_level',
                        _choices(ProfileOptions.faithLevels, _faithLevel, (v) => setState(() => _faithLevel = v), 'faith_level')),
                    _section(
                      'verified',
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        activeColor: AppColors.lime,
                        value: _verified,
                        onChanged: widget.canUse('verified') ? (v) => setState(() => _verified = v) : null,
                        title: Text('Only show verified members', style: AppTextStyles.body()),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, 0, AppDimens.pageMargin, AppDimens.space3),
                child: PrimaryButton(label: 'Show matches', onPressed: () => Navigator.of(context).pop(_build())),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// A labelled block. When the plan doesn't include [name], the label
  /// shows a lock and the plan that unlocks it, the control is dimmed,
  /// and a tap anywhere on it explains the upgrade.
  Widget _section(String name, Widget control) {
    final usable = widget.canUse(name);
    return Padding(
      padding: const EdgeInsets.only(top: AppDimens.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(MatchFilters.label(name).toUpperCase(), style: AppTextStyles.label(color: AppColors.muted)),
              if (!usable) ...[
                const SizedBox(width: AppDimens.space1),
                const Icon(Icons.lock_outline, size: 12, color: AppColors.muted),
                const SizedBox(width: 4),
                Text(
                  '${tierDisplayName(MatchFilters.requiredTier(name))}+',
                  style: AppTextStyles.label(color: AppColors.lime),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppDimens.space2),
          if (usable)
            control
          else
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _lockedTap(name),
              child: Opacity(opacity: 0.4, child: IgnorePointer(child: control)),
            ),
        ],
      ),
    );
  }

  Widget _choices(List<String> options, String? selected, ValueChanged<String?> onSelect, String name) {
    final all = ProfileOptions.withCurrent(options, [if (selected != null) selected]);
    return Wrap(
      spacing: AppDimens.space2,
      runSpacing: AppDimens.space2,
      children: [
        for (final o in all)
          _chip(o, selected: selected == o, name: name, onTap: () => onSelect(selected == o ? null : o)),
      ],
    );
  }

  Widget _chip(String label, {required bool selected, required String name, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3, vertical: AppDimens.space2),
        decoration: BoxDecoration(
          color: selected ? AppColors.cardFillActive : AppColors.cardFillDark,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? AppColors.lime : AppColors.cardBorderDark),
        ),
        child: Text(label, style: AppTextStyles.body(color: selected ? AppColors.lime : AppColors.cream)),
      ),
    );
  }
}
