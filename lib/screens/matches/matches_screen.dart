import 'dart:async';
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../config/app_config.dart';
import '../../data/profile_options.dart';
import '../../models/match_card.dart';
import '../../models/profile.dart';
import '../../repositories/spotlight_repository.dart';
import '../../services/backend_error.dart';
import '../../services/public_api_client.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/member_avatar.dart';
import '../browse/browse_screen.dart';

/// "Your Daily Matches" — dashboard screen 06 (mobile API v3.6 §3).
///
/// Pray & Connect meter (`connect_usage`), Filters (screen 07), the
/// member's own "ID-verified only" switch (Gold and Platinum; off by
/// default), "New set" (a fresh seed), then one large card per match:
/// photo, Verified badge, match %, name, place · denomination, quote,
/// up to three "Why you match" lines, Pray & Connect and View full
/// profile. Locked cards are blurred with "Upgrade to unlock".
class MatchesScreen extends StatefulWidget {
  const MatchesScreen({super.key});

  @override
  State<MatchesScreen> createState() => _MatchesScreenState();
}

class _MatchesScreenState extends State<MatchesScreen> {
  final _repository = SpotlightRepository();

  MatchFilters _filters = MatchFilters.empty;
  String? _ageLabel;
  MatchesResult? _result;
  ConnectUsage _usage = const ConnectUsage();
  bool _loading = true;
  bool _failed = false;
  bool _noProfile = false;
  bool _routeMissing = false;
  final Set<String> _sent = {};
  final Set<String> _busy = {};

  // Search (by name, across every member via GET /members?search=).
  bool _searching = false;
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  Timer? _searchDebounce;
  int _searchRequest = 0;
  bool _searchLoading = false;
  List<Profile> _searchResults = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _openSearch() {
    setState(() => _searching = true);
    WidgetsBinding.instance.addPostFrameCallback((_) => _searchFocus.requestFocus());
  }

  void _closeSearch() {
    _searchDebounce?.cancel();
    _searchRequest++;
    _searchController.clear();
    _searchFocus.unfocus();
    setState(() {
      _searching = false;
      _searchResults = const [];
      _searchLoading = false;
    });
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    final q = value.trim();
    if (q.length < 2) {
      _searchRequest++;
      setState(() {
        _searchResults = const [];
        _searchLoading = false;
      });
      return;
    }
    setState(() => _searchLoading = true);
    _searchDebounce = Timer(const Duration(milliseconds: 350), () => _runSearch(q));
  }

  Future<void> _runSearch(String q) async {
    final id = ++_searchRequest;
    try {
      final r = await _repository.fetchMembers(search: q, pageSize: 30);
      if (mounted && id == _searchRequest) setState(() => _searchResults = r.members);
    } catch (error) {
      if (mounted && id == _searchRequest) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted && id == _searchRequest) setState(() => _searchLoading = false);
    }
  }

  Future<void> _load({bool showSpinner = true}) async {
    if (showSpinner) {
      setState(() {
        _loading = true;
        _failed = false;
      });
    }
    try {
      final results = await Future.wait<Object?>([
        _repository.fetchMatches(filters: _filters).timeout(const Duration(seconds: 20)),
        _repository.fetchConnectUsage().catchError((_) => _usage),
      ]);
      if (!mounted) return;
      setState(() {
        _result = results[0] as MatchesResult;
        _usage = results[1] as ConnectUsage;
        _failed = false;
        _noProfile = false;
        _routeMissing = false;
      });
    } on PublicEndpointNotExposedException catch (error) {
      if (!mounted) return;
      setState(() {
        _noProfile = error.isNoProfile;
        _routeMissing = !error.isNoProfile && (error.serverError ?? '').isEmpty;
        if (!_noProfile && !_routeMissing) _failed = _result == null;
      });
      if (!_noProfile && !_routeMissing) BackendError.showSnackBar(context, error);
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

  bool _canUse(String filter) => _result?.canUseFilter(filter) ?? MatchFilters.requiredTier(filter) == 'free';

  Future<void> _lockedFilter(String filter) async {
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.ink,
        title: Text(MatchFilters.label(filter), style: AppTextStyles.bodyBold()),
        content: Text(
          '${MatchFilters.label(filter)} is on the ${tierDisplayName(MatchFilters.requiredTier(filter))} plan and above.',
          style: AppTextStyles.secondary(),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not now')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Upgrade', style: AppTextStyles.bodyBold(color: AppColors.lime))),
        ],
      ),
    );
    if (go == true && mounted) _upgrade();
  }

  Future<void> _openFilters() async {
    final result = await Navigator.of(context, rootNavigator: true).push<({MatchFilters filters, String? ageLabel})>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => MatchFiltersScreen(
          initial: _filters,
          initialAgeLabel: _ageLabel,
          canUse: _canUse,
          repository: _repository,
        ),
      ),
    );
    if (result != null) {
      setState(() {
        _filters = result.filters;
        _ageLabel = result.ageLabel;
      });
      _load();
    }
  }

  void _toggleVerified(bool on) {
    if (!_canUse('verified')) {
      _lockedFilter('verified');
      return;
    }
    setState(() => _filters = _withVerified(_filters, on));
    _load(showSpinner: false);
  }

  static MatchFilters _withVerified(MatchFilters f, bool on) => MatchFilters(
        gender: f.gender,
        goal: f.goal,
        ageMin: f.ageMin,
        ageMax: f.ageMax,
        denomination: f.denomination,
        location: f.location,
        timeline: f.timeline,
        values: f.values,
        faithLevel: f.faithLevel,
        verified: on,
      );

  void _newSet() {
    SpotlightRepository.newDailySeed();
    _load();
  }

  Future<void> _connect(MatchCard match) async {
    setState(() => _busy.add(match.id));
    try {
      await _repository.sendConnectionRequest(match.id);
      if (!mounted) return;
      setState(() => _sent.add(match.id));
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pray & Connect request sent.')));
      final usage = await _repository.fetchConnectUsage().catchError((_) => _usage);
      if (mounted) setState(() => _usage = usage);
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _busy.remove(match.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_routeMissing) return const BrowseScreen();
    final result = _result;
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: _loading && result == null
            ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
            : RefreshIndicator(
                color: AppColors.lime,
                onRefresh: () => _load(showSpinner: false),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space5, AppDimens.pageMargin, AppDimens.space8),
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text('Your Daily Matches', style: AppTextStyles.displayMedium().copyWith(fontSize: 32))),
                        IconButton(
                          tooltip: _searching ? 'Close search' : 'Search members',
                          onPressed: _searching ? _closeSearch : _openSearch,
                          icon: Icon(_searching ? Icons.close : Icons.search, color: AppColors.cream, size: 28),
                        ),
                      ],
                    ),
                    if (_searching) ...[
                      const SizedBox(height: AppDimens.space3),
                      _SearchField(
                        controller: _searchController,
                        focusNode: _searchFocus,
                        onChanged: _onSearchChanged,
                        onClear: () {
                          _searchController.clear();
                          _onSearchChanged('');
                        },
                      ),
                      const SizedBox(height: AppDimens.space4),
                      ..._searchBody(),
                    ] else ...[
                      const SizedBox(height: AppDimens.space2),
                      Text(
                        "Ranked by how closely each member's faith, values and season line up with yours.",
                        style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 13.5, height: 1.4),
                      ),
                      const SizedBox(height: AppDimens.space5),
                      ..._body(result),
                    ],
                  ],
                ),
              ),
      ),
    );
  }

  List<Widget> _searchBody() {
    final q = _searchController.text.trim();
    if (q.length < 2) {
      return [Text('Type at least 2 letters of a name.', style: AppTextStyles.secondary().copyWith(fontSize: 13))];
    }
    if (_searchLoading && _searchResults.isEmpty) {
      return const [
        Padding(
          padding: EdgeInsets.only(top: AppDimens.space6),
          child: Center(child: CircularProgressIndicator(color: AppColors.lime)),
        ),
      ];
    }
    if (_searchResults.isEmpty) {
      return [Text('No members found for "$q".', style: AppTextStyles.body(color: AppColors.muted))];
    }
    return [
      Text(
        '${_searchResults.length} member${_searchResults.length == 1 ? '' : 's'}',
        style: AppTextStyles.label(color: AppColors.muted),
      ),
      const SizedBox(height: AppDimens.space2),
      for (final m in _searchResults) _SearchResultRow(member: m, onTap: () => context.push('/matches/member/${m.id}')),
    ];
  }

  List<Widget> _body(MatchesResult? result) {
    if (_noProfile) {
      return [
        _Notice(text: "Finish setting up your profile to see matches.", action: 'Start', onTap: () => context.go('/questionnaire')),
      ];
    }
    if (result == null) {
      return [
        _Notice(text: _failed ? "Couldn't load your matches." : 'No matches yet.', action: 'Try again', onTap: _load),
      ];
    }
    final reveal = result.reveal;
    final limit = _usage.unlimited ? 0 : _usage.dailyLimit;
    return [
      // Pray & Connect meter.
      Container(
        padding: const EdgeInsets.all(AppDimens.space4),
        decoration: BoxDecoration(color: AppColors.cardFillDark, border: Border.all(color: AppColors.cardBorderDark)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text('PRAY & CONNECT TODAY', style: AppTextStyles.label(color: AppColors.muted))),
                Text(result.planName.toUpperCase(), style: AppTextStyles.label(color: AppColors.lime)),
              ],
            ),
            const SizedBox(height: AppDimens.space2),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: Text(_usage.label, style: AppTextStyles.bodyBold().copyWith(fontSize: 22))),
                Text(reveal == null ? 'Unlimited matches' : '$reveal matches a day', style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 13)),
              ],
            ),
            if (!_usage.unlimited && limit > 0) ...[
              const SizedBox(height: AppDimens.space3),
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: (_usage.left / limit).clamp(0.0, 1.0),
                  minHeight: 4,
                  backgroundColor: AppColors.cardBorderDark,
                  valueColor: const AlwaysStoppedAnimation(AppColors.lime),
                ),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: AppDimens.space3),
      // Filters · ID-verified only · New set
      SizedBox(
        height: 46,
        child: Row(
          children: [
            _BarButton(
              icon: Icons.tune,
              label: _filters.activeNames.where((n) => n != 'verified').isEmpty
                  ? 'Filters'
                  : 'Filters · ${_filters.activeNames.where((n) => n != 'verified').length}',
              onTap: _openFilters,
            ),
            const SizedBox(width: AppDimens.space2),
            Expanded(
              child: GestureDetector(
                onTap: () => _toggleVerified(!_filters.verified),
                child: Container(
                  padding: const EdgeInsets.only(left: AppDimens.space3),
                  decoration: BoxDecoration(border: Border.all(color: AppColors.cream.withOpacity(0.25))),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text('ID-verified only',
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTextStyles.body().copyWith(fontSize: 13.5)),
                      ),
                      if (!_canUse('verified')) const Icon(Icons.lock_outline, size: 14, color: AppColors.muted),
                      Transform.scale(
                        scale: 0.8,
                        child: Switch(
                          value: _filters.verified,
                          activeColor: AppColors.lime,
                          onChanged: _toggleVerified,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppDimens.space2),
            _BarButton(icon: Icons.shuffle, label: 'New set', onTap: _newSet, highlighted: true),
          ],
        ),
      ),
      const SizedBox(height: AppDimens.space3),
      Text(
        "Fresh faces first — today's list leads with members you haven't seen this week.",
        style: AppTextStyles.secondary().copyWith(fontSize: 12),
      ),
      const SizedBox(height: AppDimens.space4),
      if (result.widened)
        const _Notice(text: 'Few people fit, so we widened the compatibility bar to fill your set.'),
      if (result.filtersLocked.isNotEmpty)
        _Notice(
          text: '${result.filtersLocked.map(MatchFilters.label).join(', ')} '
              "${result.filtersLocked.length == 1 ? "isn't" : "aren't"} on your ${result.planName} plan, so "
              '${result.filtersLocked.length == 1 ? 'it was' : 'they were'} ignored.',
          action: result.nextTier != null ? 'Upgrade to ${tierDisplayName(result.nextTier)}' : 'See plans',
          onTap: _upgrade,
          locked: true,
        ),
      if (!result.profileReady)
        _Notice(text: 'Complete your profile to see matches.', action: 'Edit profile', onTap: () => context.push('/profile/settings/edit'))
      else if (result.matches.isEmpty)
        _Notice(
          text: _filters.isEmpty ? 'No matches yet today — check back soon.' : 'No matches for these filters.',
          action: _filters.isEmpty ? null : 'Clear filters',
          onTap: _filters.isEmpty
              ? null
              : () {
                  setState(() {
                    _filters = MatchFilters.empty;
                    _ageLabel = null;
                  });
                  _load();
                },
        )
      else
        for (final m in result.matches) ...[
          DailyMatchCard(
            match: m,
            sent: _sent.contains(m.id),
            busy: _busy.contains(m.id),
            limitReached: _usage.exhausted,
            onConnect: () => _connect(m),
            onOpen: () => m.locked ? _upgrade() : context.push('/matches/member/${m.id}', extra: m.percent),
          ),
          const SizedBox(height: AppDimens.space4),
        ],
      if ((result.summary ?? '').isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: AppDimens.space2),
          child: Text(result.summary!, textAlign: TextAlign.center, style: AppTextStyles.secondary().copyWith(fontSize: 11.5)),
        ),
      Center(
        child: TextButton(
          onPressed: () => context.push('/matches/browse'),
          child: Text('Browse everyone', style: AppTextStyles.bodyBold(color: AppColors.lime)),
        ),
      ),
    ];
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({required this.icon, required this.label, required this.onTap, this.highlighted = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final color = highlighted ? AppColors.lime : AppColors.cream;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3),
        decoration: BoxDecoration(
          color: highlighted ? const Color(0xFF15190A) : null,
          border: Border.all(color: highlighted ? AppColors.lime.withOpacity(0.45) : AppColors.cream.withOpacity(0.25)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: AppDimens.space2),
            Text(label, style: AppTextStyles.body(color: color).copyWith(fontSize: 13.5)),
          ],
        ),
      ),
    );
  }
}

/// One match on screen 06.
class DailyMatchCard extends StatelessWidget {
  const DailyMatchCard({
    super.key,
    required this.match,
    required this.onOpen,
    required this.onConnect,
    this.sent = false,
    this.busy = false,
    this.limitReached = false,
  });

  final MatchCard match;
  final VoidCallback onOpen;
  final VoidCallback onConnect;
  final bool sent;
  final bool busy;
  final bool limitReached;

  static const _heroFill = Color(0xFF242A10);
  static const _letter = Color(0xFF6E735C);

  @override
  Widget build(BuildContext context) {
    final hasPhoto = (match.photoUrl ?? '').isNotEmpty;
    final firstName = (match.fullName ?? 'Member').trim().split(' ').first;
    final initialTile = Container(
      color: _heroFill,
      alignment: Alignment.center,
      child: Text(match.displayInitial, style: AppTextStyles.displayLarge(color: _letter).copyWith(fontSize: 130, height: 1)),
    );

    Widget hero = hasPhoto ? MemberAvatar(storagePath: match.photoUrl, bucket: AppConfig.bucketProfilePhotos) : initialTile;
    if (match.locked && hasPhoto) {
      hero = ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: 16, sigmaY: 16), child: hero);
    }

    return GestureDetector(
      onTap: onOpen,
      child: Container(
        decoration: BoxDecoration(color: AppColors.cardFillDark, border: Border.all(color: AppColors.cardBorderDark)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: match.locked ? 280 : 330,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  hero,
                  if (!match.locked)
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Colors.transparent, Color(0xCC111407)],
                          stops: [0, 0.55, 1],
                        ),
                      ),
                    ),
                  if (match.isVerified && !match.locked)
                    Positioned(
                      top: AppDimens.space3,
                      left: AppDimens.space3,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3, vertical: 6),
                        color: Colors.black.withOpacity(0.85),
                        child: Row(
                          children: [
                            const Icon(Icons.check, size: 14, color: AppColors.lime),
                            const SizedBox(width: 6),
                            Text('VERIFIED', style: AppTextStyles.label(color: AppColors.lime)),
                          ],
                        ),
                      ),
                    ),
                  if (match.percent != null)
                    Positioned(
                      top: AppDimens.space3,
                      right: AppDimens.space3,
                      child: _PercentBox(percent: match.percent!),
                    ),
                  if (match.locked)
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.lock_outline, color: AppColors.cream, size: 22),
                          if (hasPhoto) ...[
                            const SizedBox(height: AppDimens.space2),
                            Text(match.displayInitial, style: AppTextStyles.displayLarge().copyWith(fontSize: 56)),
                          ],
                        ],
                      ),
                    )
                  else
                    Positioned(
                      left: AppDimens.space4,
                      right: AppDimens.space4,
                      bottom: AppDimens.space4,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('$firstName${match.age != null ? ', ${match.age}' : ''}',
                              style: AppTextStyles.displayMedium().copyWith(fontSize: 30)),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(Icons.location_on_outlined, size: 17, color: AppColors.lime),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  [match.location, match.denomination].whereType<String>().where((e) => e.trim().isNotEmpty).join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.body().copyWith(fontSize: 14),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppDimens.space4),
              child: match.locked
                  ? PrimaryButton(label: 'UPGRADE TO UNLOCK', onPressed: onOpen)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if ((match.quote ?? '').isNotEmpty) ...[
                          IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Container(width: 2, color: AppColors.lime.withOpacity(0.5)),
                                const SizedBox(width: AppDimens.space3),
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 2),
                                    child: Text(match.quote!, style: AppTextStyles.body().copyWith(fontSize: 14, height: 1.45)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppDimens.space4),
                        ],
                        if (match.reasons.isNotEmpty) ...[
                          Text('WHY YOU MATCH', style: AppTextStyles.label(color: AppColors.lime)),
                          const SizedBox(height: AppDimens.space2),
                          for (final r in match.reasons.take(3))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Padding(
                                    padding: EdgeInsets.only(top: 2),
                                    child: Icon(Icons.check, size: 15, color: AppColors.lime),
                                  ),
                                  const SizedBox(width: AppDimens.space3),
                                  Expanded(child: Text(r, style: AppTextStyles.body().copyWith(fontSize: 14))),
                                ],
                              ),
                            ),
                          const SizedBox(height: AppDimens.space2),
                        ],
                        PrimaryButton(
                          label: sent
                              ? 'REQUEST SENT'
                              : limitReached
                                  ? 'DAILY LIMIT REACHED'
                                  : busy
                                      ? 'SENDING…'
                                      : 'PRAY & CONNECT',
                          onPressed: sent || limitReached || busy ? null : onConnect,
                        ),
                        const SizedBox(height: AppDimens.space2),
                        SecondaryButton(label: 'VIEW FULL PROFILE', onPressed: onOpen),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PercentBox extends StatelessWidget {
  const _PercentBox({required this.percent});
  final int percent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3, vertical: AppDimens.space2),
      decoration: BoxDecoration(color: Colors.black.withOpacity(0.85), border: Border.all(color: AppColors.cream.withOpacity(0.2))),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$percent%', style: AppTextStyles.displaySmall(color: AppColors.lime).copyWith(fontSize: 22)),
          Text('MATCH', style: AppTextStyles.label(color: AppColors.cream).copyWith(fontSize: 9)),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text, this.action, this.onTap, this.locked = false});
  final String text;
  final String? action;
  final VoidCallback? onTap;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: AppDimens.space3),
      padding: const EdgeInsets.all(AppDimens.space3),
      decoration: BoxDecoration(color: AppColors.cardFillDark, border: Border.all(color: AppColors.cardBorderDark)),
      child: Row(
        children: [
          if (locked) ...[
            const Icon(Icons.lock_outline, size: 16, color: AppColors.muted),
            const SizedBox(width: AppDimens.space2),
          ],
          Expanded(child: Text(text, style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 13))),
          if (action != null && onTap != null)
            TextButton(onPressed: onTap, child: Text(action!, style: AppTextStyles.bodyBold(color: AppColors.lime))),
        ],
      ),
    );
  }
}

/// "Filter matches" — screen 07 (v3.6 §3.2). Chip rows for age,
/// denomination, marriage timeline, what they're looking for and walk
/// with God, plus the ID-verified switch. Filters the plan doesn't
/// include show a lock and the plan that unlocks them. "Show N matches"
/// is the number of matches those filters return, fetched live.
class MatchFiltersScreen extends StatefulWidget {
  const MatchFiltersScreen({
    super.key,
    required this.initial,
    required this.initialAgeLabel,
    required this.canUse,
    required this.repository,
  });

  final MatchFilters initial;
  final String? initialAgeLabel;
  final bool Function(String filter) canUse;
  final SpotlightRepository repository;

  @override
  State<MatchFiltersScreen> createState() => _MatchFiltersScreenState();
}

class _MatchFiltersScreenState extends State<MatchFiltersScreen> {
  static const _ages = {'21–27': (21, 27), '28–34': (28, 34), '35–44': (35, 44), '45+': (45, null)};
  static const _denominations = ['Pentecostal', 'Baptist', 'Anglican', 'Methodist', 'Catholic'];
  static const _timelines = ['Within a year', '1–2 years', '2–3 years', 'When the time is right'];
  static const _goals = ['Marriage-focused', 'Courtship', 'Friendship first'];
  static const _walks = ['New believer', 'Growing', 'Spiritually mature'];

  late String? _age = widget.initialAgeLabel;
  late String? _denomination = widget.initial.denomination;
  late String? _timeline = widget.initial.timeline;
  late String? _goal = widget.initial.goal;
  late String? _walk = widget.initial.faithLevel;
  late bool _verified = widget.initial.verified;

  int? _count;
  bool _counting = false;
  Timer? _debounce;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _recount();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  MatchFilters _build() {
    final range = _age == null ? null : _ages[_age];
    return MatchFilters(
      gender: widget.initial.gender,
      location: widget.initial.location,
      values: widget.initial.values,
      ageMin: range?.$1,
      ageMax: range?.$2,
      denomination: _denomination,
      timeline: _timeline,
      goal: _goal,
      faithLevel: _walk,
      verified: _verified,
    );
  }

  void _changed(VoidCallback update) {
    setState(update);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _recount);
  }

  Future<void> _recount() async {
    final id = ++_request;
    setState(() => _counting = true);
    try {
      final r = await widget.repository.fetchMatches(filters: _build());
      if (mounted && id == _request) setState(() => _count = r.matches.length);
    } catch (_) {
      if (mounted && id == _request) setState(() => _count = null);
    } finally {
      if (mounted && id == _request) setState(() => _counting = false);
    }
  }

  void _reset() => _changed(() {
        _age = null;
        _denomination = null;
        _timeline = null;
        _goal = null;
        _walk = null;
        _verified = false;
      });

  Future<void> _locked(String filter) async {
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.ink,
        title: Text(MatchFilters.label(filter), style: AppTextStyles.bodyBold()),
        content: Text(
          'This filter is on the ${tierDisplayName(MatchFilters.requiredTier(filter))} plan and above.',
          style: AppTextStyles.secondary(),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not now')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Upgrade', style: AppTextStyles.bodyBold(color: AppColors.lime))),
        ],
      ),
    );
    if (go == true && mounted) {
      final router = GoRouter.of(context);
      Navigator.of(context).pop();
      router.push('/profile/membership');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space5, AppDimens.space2, 0),
              child: Row(
                children: [
                  Expanded(child: Text('Filter matches', style: AppTextStyles.displayMedium().copyWith(fontSize: 32))),
                  IconButton(onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close, color: AppColors.cream, size: 30)),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space2, AppDimens.pageMargin, AppDimens.space6),
                children: [
                  _group('AGE', 'age', 'Any age', _ages.keys.toList(), _age, (v) => _age = v),
                  _group('DENOMINATION', 'denomination', 'Any denomination', _denominations, _denomination, (v) => _denomination = v),
                  _group('MARRIAGE TIMELINE', 'timeline', 'Any timeline', _timelines, _timeline, (v) => _timeline = v),
                  _group("WHAT THEY'RE LOOKING FOR", 'goal', 'Any intention', _goals, _goal, (v) => _goal = v),
                  _group('WALK WITH GOD', 'faith_level', 'Any walk', _walks, _walk, (v) => _walk = v),
                  const SizedBox(height: AppDimens.space5),
                  GestureDetector(
                    onTap: widget.canUse('verified') ? null : () => _locked('verified'),
                    child: Container(
                      padding: const EdgeInsets.all(AppDimens.space4),
                      decoration: BoxDecoration(color: AppColors.cardFillDark, border: Border.all(color: AppColors.cardBorderDark)),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text('ID-verified members only', style: AppTextStyles.body().copyWith(fontSize: 16)),
                                    if (!widget.canUse('verified')) ...[
                                      const SizedBox(width: 6),
                                      const Icon(Icons.lock_outline, size: 14, color: AppColors.muted),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  widget.canUse('verified')
                                      ? 'Off unless you turn it on. Your list draws from every compatible member.'
                                      : 'Available on Gold and Platinum.',
                                  style: AppTextStyles.secondary().copyWith(fontSize: 12.5),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: _verified,
                            activeColor: AppColors.lime,
                            onChanged: widget.canUse('verified') ? (v) => _changed(() => _verified = v) : null,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppDimens.space4),
                  Text('Filters search every compatible member, not just today’s set.', style: AppTextStyles.secondary().copyWith(fontSize: 12.5)),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space3, AppDimens.pageMargin, AppDimens.space3),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: AppColors.cardBorderDark))),
              child: Row(
                children: [
                  Expanded(flex: 2, child: SecondaryButton(label: 'RESET', onPressed: _reset)),
                  const SizedBox(width: AppDimens.space3),
                  Expanded(
                    flex: 5,
                    child: PrimaryButton(
                      label: _counting
                          ? 'COUNTING…'
                          : _count == null
                              ? 'SHOW MATCHES'
                              : 'SHOW $_count ${_count == 1 ? 'MATCH' : 'MATCHES'}',
                      onPressed: () => Navigator.of(context).pop((filters: _build(), ageLabel: _age)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _group(String title, String filter, String anyLabel, List<String> options, String? selected, void Function(String?) set) {
    final usable = widget.canUse(filter);
    Widget chip(String label, bool on, VoidCallback onTap) => GestureDetector(
          onTap: usable ? onTap : () => _locked(filter),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: AppDimens.space4, vertical: AppDimens.space3),
            decoration: BoxDecoration(
              color: on ? const Color(0xFF1E2208) : null,
              border: Border.all(color: on ? AppColors.lime : AppColors.cream.withOpacity(0.25), width: on ? 1.5 : 1),
            ),
            child: Text(label, style: AppTextStyles.body(color: on ? AppColors.lime : AppColors.cream).copyWith(fontSize: 14.5)),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(top: AppDimens.space6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(title, style: AppTextStyles.label(color: AppColors.muted)),
              if (!usable) ...[
                const SizedBox(width: 6),
                const Icon(Icons.lock_outline, size: 12, color: AppColors.muted),
                const SizedBox(width: 4),
                Text('${tierDisplayName(MatchFilters.requiredTier(filter))}+', style: AppTextStyles.label(color: AppColors.lime)),
              ],
            ],
          ),
          const SizedBox(height: AppDimens.space3),
          Opacity(
            opacity: usable ? 1 : 0.45,
            child: Wrap(
              spacing: AppDimens.space2,
              runSpacing: AppDimens.space2,
              children: [
                chip(anyLabel, selected == null, () => _changed(() => set(null))),
                for (final o in options) chip(o, selected?.toLowerCase() == o.toLowerCase(), () => _changed(() => set(o))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.focusNode, required this.onChanged, required this.onClear});
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      style: AppTextStyles.body().copyWith(fontSize: 15),
      cursorColor: AppColors.lime,
      decoration: InputDecoration(
        hintText: 'Search members by name',
        hintStyle: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 15),
        prefixIcon: const Icon(Icons.search, color: AppColors.muted),
        suffixIcon: ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, v, _) => v.text.isEmpty
              ? const SizedBox.shrink()
              : IconButton(onPressed: onClear, icon: const Icon(Icons.cancel, color: AppColors.muted, size: 20)),
        ),
        filled: true,
        fillColor: AppColors.cardFillDark,
        contentPadding: const EdgeInsets.symmetric(vertical: AppDimens.space4),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: AppColors.cardBorderDark)),
        focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: AppColors.lime)),
      ),
    );
  }
}

class _SearchResultRow extends StatelessWidget {
  const _SearchResultRow({required this.member, required this.onTap});
  final Profile member;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = (member.name ?? 'Member').trim();
    final sub = [member.location, member.denomination].whereType<String>().where((e) => e.trim().isNotEmpty).join(' · ');
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: AppDimens.space3),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.cardBorderDark))),
        child: Row(
          children: [
            SizedBox(
              width: 52,
              height: 52,
              child: (member.photoUrl ?? '').isNotEmpty
                  ? MemberAvatar(storagePath: member.photoUrl, bucket: AppConfig.bucketProfilePhotos)
                  : Container(
                      color: const Color(0xFF242A10),
                      alignment: Alignment.center,
                      child: Text(name.isEmpty ? '?' : name[0].toUpperCase(),
                          style: AppTextStyles.displaySmall(color: const Color(0xFF6E735C)).copyWith(fontSize: 24)),
                    ),
            ),
            const SizedBox(width: AppDimens.space3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text('$name${member.age != null ? ', ${member.age}' : ''}',
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTextStyles.bodyBold().copyWith(fontSize: 15)),
                      ),
                      if (member.isVerified) ...[
                        const SizedBox(width: 6),
                        const Icon(Icons.check_circle_outline, size: 16, color: AppColors.lime),
                      ],
                    ],
                  ),
                  if (sub.isNotEmpty)
                    Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTextStyles.secondary().copyWith(fontSize: 12.5)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}
