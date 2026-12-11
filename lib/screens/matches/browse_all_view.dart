import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../config/app_config.dart';
import '../../models/match_card.dart';
import '../../models/members_result.dart';
import '../../models/profile.dart';
import '../../repositories/home_repository.dart';
import '../../repositories/spotlight_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/member_avatar.dart';

/// "Browse all" — screen 14 (mobile API v3.7 §2.2), the second side of
/// the Matches switch. Everyone, newest first, paged on scroll, not
/// limited by plan (only the filters are).
///
/// Search by name, city or church: one query sends `search`, `location`
/// and `denomination` in parallel and merges the results. Quick chips:
/// All · Verified · the member's own city · their own timeline. By
/// default the list asks for the opposite gender to the member's own.
class BrowseAllView extends StatefulWidget {
  const BrowseAllView({super.key});

  @override
  State<BrowseAllView> createState() => _BrowseAllViewState();
}

enum _Chip { all, verified, city, timeline }

class _BrowseAllViewState extends State<BrowseAllView> with AutomaticKeepAliveClientMixin {
  final _repository = SpotlightRepository();
  final _scroll = ScrollController();
  final _search = TextEditingController();
  Timer? _debounce;

  Profile? _me;
  _Chip _chip = _Chip.all;
  final List<Profile> _members = [];
  int _page = 0;
  int _total = 0;
  bool _hasMore = true;
  bool _loading = false;
  bool _initial = true;
  List<String> _ignored = const [];
  Set<String> _savedKeys = {};
  int _request = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 600) _loadMore();
    });
    _start();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      _me = (await HomeRepository().me()).me;
    } catch (_) {}
    try {
      _savedKeys = await _repository.savedKeys();
    } catch (_) {}
    await _reload();
  }

  String? get _oppositeGender {
    final g = (_me?.gender ?? '').toLowerCase();
    if (g == 'female' || g == 'woman') return 'Male';
    if (g == 'male' || g == 'man') return 'Female';
    return null;
  }

  String? get _myCity {
    final l = (_me?.location ?? '').trim();
    if (l.isEmpty) return null;
    final parts = l.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return null;
    // "Lekki, Lagos" → Lagos; "Lagos, Nigeria" → Lagos.
    if (parts.length > 1 && parts.last.toLowerCase() == 'nigeria') return parts[parts.length - 2];
    return parts.last;
  }

  String? get _myTimeline => (_me?.timeline ?? '').trim().isEmpty ? null : _me!.timeline!.trim();

  Future<MembersResult> _fetch(int page, {String? search, String? location, String? denomination}) {
    return _repository.fetchMembers(
      page: page,
      pageSize: 20,
      search: search,
      gender: _oppositeGender,
      verified: _chip == _Chip.verified ? true : null,
      location: location ?? (_chip == _Chip.city ? _myCity : null),
      timeline: _chip == _Chip.timeline ? _myTimeline : null,
      denomination: denomination,
    );
  }

  Future<void> _reload() async {
    final id = ++_request;
    setState(() {
      _loading = true;
      _members.clear();
      _page = 0;
      _hasMore = true;
    });
    final q = _search.text.trim();
    try {
      if (q.isEmpty) {
        final r = await _fetch(1);
        if (!mounted || id != _request) return;
        setState(() {
          _members.addAll(r.members);
          _page = 1;
          _total = r.total;
          _hasMore = r.hasNextPage;
          _ignored = r.ignoredFilters;
        });
      } else {
        // Name, city or church — merged, name matches first.
        final results = await Future.wait([
          _fetch(1, search: q),
          _fetch(1, location: q).catchError((_) => const MembersResult(tier: '', page: 1, pageSize: 20, total: 0)),
          _fetch(1, denomination: q).catchError((_) => const MembersResult(tier: '', page: 1, pageSize: 20, total: 0)),
        ]);
        if (!mounted || id != _request) return;
        final seen = <String>{};
        final merged = <Profile>[];
        for (final r in results) {
          for (final m in r.members) {
            if (seen.add(m.id)) merged.add(m);
          }
        }
        setState(() {
          _members.addAll(merged);
          _page = 1;
          _total = merged.length;
          _hasMore = false;
          _ignored = results.first.ignoredFilters;
        });
      }
    } catch (error) {
      if (mounted && id == _request) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted && id == _request) {
        setState(() {
          _loading = false;
          _initial = false;
        });
      }
    }
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore || _search.text.trim().isNotEmpty) return;
    final id = _request;
    setState(() => _loading = true);
    try {
      final r = await _fetch(_page + 1);
      if (!mounted || id != _request) return;
      final have = _members.map((m) => m.id).toSet();
      setState(() {
        _members.addAll(r.members.where((m) => !have.contains(m.id)));
        _page = r.page;
        _total = r.total;
        _hasMore = r.hasNextPage;
      });
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted && id == _request) setState(() => _loading = false);
    }
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _reload);
  }

  void _pickChip(_Chip c) {
    if (_chip == c) return;
    setState(() => _chip = c);
    _reload();
  }

  Future<void> _toggleSave(Profile m) async {
    final key = SpotlightRepository.candidateKey(m.id);
    final was = _savedKeys.contains(key);
    setState(() => was ? _savedKeys.remove(key) : _savedKeys.add(key));
    try {
      if (was) {
        await _repository.unsaveMatch(m.id);
      } else {
        await _repository.saveMatch(m.id);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => was ? _savedKeys.add(key) : _savedKeys.remove(key));
      BackendError.showSnackBar(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final city = _myCity;
    final timeline = _myTimeline;
    final lockedNames = _ignored.map(MatchFilters.label).join(', ');
    return RefreshIndicator(
      color: AppColors.lime,
      onRefresh: _reload,
      child: CustomScrollView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space3, AppDimens.pageMargin, 0),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                Text(
                  _total > 0 && _search.text.trim().isEmpty ? 'Every member, newest first · ${_fmt(_total)} members' : 'Every member, newest first.',
                  style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 13.5),
                ),
                const SizedBox(height: AppDimens.space3),
                TextField(
                  controller: _search,
                  onChanged: _onSearch,
                  textInputAction: TextInputAction.search,
                  maxLength: 80,
                  style: AppTextStyles.body().copyWith(fontSize: 15),
                  cursorColor: AppColors.lime,
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: 'Search by name, city or church',
                    hintStyle: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 15),
                    prefixIcon: const Icon(Icons.search, color: AppColors.cream),
                    suffixIcon: ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _search,
                      builder: (context, v, _) => v.text.isEmpty
                          ? const SizedBox.shrink()
                          : IconButton(
                              onPressed: () {
                                _search.clear();
                                _reload();
                              },
                              icon: const Icon(Icons.cancel, color: AppColors.muted, size: 20),
                            ),
                    ),
                    contentPadding: const EdgeInsets.symmetric(vertical: AppDimens.space4),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: AppColors.cream.withOpacity(0.25))),
                    focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: AppColors.lime)),
                  ),
                ),
                const SizedBox(height: AppDimens.space3),
                SizedBox(
                  height: 40,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      _chipButton('All', _Chip.all),
                      _chipButton('Verified', _Chip.verified, filter: 'verified'),
                      if (city != null) _chipButton(city, _Chip.city, filter: 'location'),
                      if (timeline != null) _chipButton(timeline, _Chip.timeline, filter: 'timeline'),
                    ],
                  ),
                ),
                if (_ignored.isNotEmpty) ...[
                  const SizedBox(height: AppDimens.space3),
                  Row(
                    children: [
                      const Icon(Icons.lock_outline, size: 14, color: AppColors.muted),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text('$lockedNames ${_ignored.length == 1 ? "isn't" : "aren't"} on your plan, so ${_ignored.length == 1 ? 'it was' : 'they were'} ignored.',
                            style: AppTextStyles.secondary().copyWith(fontSize: 12)),
                      ),
                      TextButton(
                        onPressed: () => context.push('/profile/membership'),
                        child: Text('Upgrade', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: AppDimens.space4),
              ]),
            ),
          ),
          if (_initial && _loading)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator(color: AppColors.lime)),
            )
          else if (_members.isEmpty && !_loading)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.only(top: AppDimens.space8),
                child: Text(
                  _search.text.trim().isEmpty ? 'No members to show yet.' : 'No members found for "${_search.text.trim()}".',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.body(color: AppColors.muted),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: AppDimens.space3,
                  crossAxisSpacing: AppDimens.space3,
                  childAspectRatio: 0.82,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, i) {
                    final m = _members[i];
                    return _MemberTile(
                      member: m,
                      saved: _savedKeys.contains(SpotlightRepository.candidateKey(m.id)),
                      onOpen: () => context.push('/matches/member/${m.id}'),
                      onSave: () => _toggleSave(m),
                    );
                  },
                  childCount: _members.length,
                ),
              ),
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppDimens.space6),
              child: Center(
                child: _loading && !_initial
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.lime))
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _fmt(int n) {
    final s = n.toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
      b.write(s[i]);
    }
    return b.toString();
  }

  Widget _chipButton(String label, _Chip value, {String? filter}) {
    final on = _chip == value;
    final locked = filter != null && _ignored.contains(filter) && on;
    return Padding(
      padding: const EdgeInsets.only(right: AppDimens.space2),
      child: GestureDetector(
        onTap: () => _pickChip(value),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.space4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? AppColors.lime : null,
            border: Border.all(color: on ? AppColors.lime : AppColors.cream.withOpacity(0.3)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (locked) ...[
                const Icon(Icons.lock_outline, size: 13, color: AppColors.lightForeground),
                const SizedBox(width: 4),
              ],
              Text(label, style: AppTextStyles.bodyBold(color: on ? AppColors.lightForeground : AppColors.cream).copyWith(fontSize: 14)),
            ],
          ),
        ),
      ),
    );
  }
}

class _MemberTile extends StatelessWidget {
  const _MemberTile({required this.member, required this.saved, required this.onOpen, required this.onSave});
  final Profile member;
  final bool saved;
  final VoidCallback onOpen;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final name = (member.name ?? 'Member').trim().split(' ').first;
    final city = (member.location ?? '').split(',').first.trim();
    return GestureDetector(
      onTap: onOpen,
      child: Container(
        decoration: BoxDecoration(color: AppColors.cardFillDark, border: Border.all(color: AppColors.cardBorderDark)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  (member.photoUrl ?? '').isNotEmpty
                      ? MemberAvatar(storagePath: member.photoUrl, bucket: AppConfig.bucketProfilePhotos)
                      : Container(
                          color: const Color(0xFF242A10),
                          alignment: Alignment.center,
                          child: Text(name.isEmpty ? '?' : name[0].toUpperCase(),
                              style: AppTextStyles.displayLarge(color: const Color(0xFF6E735C)).copyWith(fontSize: 64, height: 1)),
                        ),
                  if (member.isTeam || member.isVerified)
                    Positioned(
                      top: AppDimens.space2,
                      left: AppDimens.space2,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        color: member.isTeam ? AppColors.lime : Colors.black.withOpacity(0.8),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!member.isTeam) ...[
                              const Icon(Icons.check, size: 11, color: AppColors.lime),
                              const SizedBox(width: 3),
                            ],
                            Text(member.isTeam ? 'TEAM' : 'VERIFIED',
                                style: AppTextStyles.label(color: member.isTeam ? AppColors.lightForeground : AppColors.lime).copyWith(fontSize: 9)),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppDimens.space3, AppDimens.space2, AppDimens.space1, AppDimens.space2),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('$name${member.age != null ? ', ${member.age}' : ''}',
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTextStyles.bodyBold().copyWith(fontSize: 15)),
                        if (city.isNotEmpty)
                          Text(city, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTextStyles.secondary().copyWith(fontSize: 12.5)),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: onSave,
                    tooltip: saved ? 'Saved' : 'Save',
                    icon: Icon(saved ? Icons.favorite : Icons.favorite_border, color: AppColors.lime),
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
