import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../models/sound.dart';
import '../../repositories/sound_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/screen_kit.dart';
import 'sound_pack_screen.dart';
import 'sound_playlist_screen.dart';
import 'sound_widgets.dart';

/// The Covenant Sound — v4.5. One `GET /sound` fills Library, Packs and
/// Challenges; My Sound loads when its tab opens.
class SoundScreen extends StatefulWidget {
  const SoundScreen({super.key, this.initialTab});
  final String? initialTab;

  @override
  State<SoundScreen> createState() => _SoundScreenState();
}

class _SoundScreenState extends State<SoundScreen> {
  final _repo = SoundRepository();
  final _search = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;

  SoundHome? _home;
  String? _error;
  late String _tab = widget.initialTab ?? 'library';

  // Library
  SoundLibraryPage? _page;
  List<Sound> _items = [];
  String? _categoryId;
  bool _libraryLoading = false;
  bool _loadingMore = false;
  int _libraryRequest = 0;

  // My Sound
  MySound? _mine;
  bool _mineLoading = false;
  String? _mineError;

  // Challenges
  int _points = 0;
  List<SoundChallenge> _challenges = [];
  final Set<String> _busyDays = {};

  SoundCopy get _copy => _home?.copy ?? const SoundCopy();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final h = await _repo.home();
      if (!mounted) return;
      setState(() {
        _home = h;
        _points = h.points;
        _challenges = h.challenges;
        if (_search.text.trim().isEmpty && _categoryId == null) {
          _page = h.library;
          _items = h.library.items;
        }
      });
      if (_search.text.trim().isNotEmpty || _categoryId != null) await _reloadLibrary();
      if (_tab == 'mine') await _loadMine();
    } on SoundException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  // ------------------------------------------------------------- library

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _reloadLibrary);
    setState(() {});
  }

  Future<void> _reloadLibrary() async {
    final request = ++_libraryRequest;
    final q = _search.text.trim();
    if (q.isEmpty && _categoryId == null && _home != null) {
      setState(() {
        _page = _home!.library;
        _items = _home!.library.items;
      });
      return;
    }
    setState(() => _libraryLoading = true);
    try {
      final page = await _repo.library(q: q, categoryId: _categoryId);
      if (!mounted || request != _libraryRequest) return;
      setState(() {
        _page = page;
        _items = page.items;
      });
    } on SoundException catch (e) {
      if (mounted) soundSnack(context, e.message);
    } finally {
      if (mounted && request == _libraryRequest) setState(() => _libraryLoading = false);
    }
  }

  void _onScroll() {
    if (_tab != 'library') return;
    if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400) _loadMore();
  }

  Future<void> _loadMore() async {
    final page = _page;
    if (page == null || !page.hasMore || _loadingMore || _libraryLoading) return;
    final request = _libraryRequest;
    setState(() => _loadingMore = true);
    try {
      final next = await _repo.library(q: _search.text.trim(), categoryId: _categoryId, offset: _items.length);
      if (!mounted || request != _libraryRequest) return;
      final seen = _items.map((s) => s.id).toSet();
      setState(() {
        _items = [..._items, ...next.items.where((s) => !seen.contains(s.id))];
        _page = SoundLibraryPage(
          featured: page.featured,
          heading: page.heading,
          empty: page.empty,
          items: _items,
          total: next.total,
          offset: next.offset,
          limit: next.limit,
          hasMore: next.hasMore,
        );
      });
    } on SoundException catch (e) {
      if (mounted) soundSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  // ------------------------------------------------------------- my sound

  Future<void> _loadMine() async {
    setState(() {
      _mineLoading = _mine == null;
      _mineError = null;
    });
    try {
      final m = await _repo.mine();
      if (mounted) setState(() => _mine = m);
    } on SoundException catch (e) {
      if (mounted) setState(() => _mineError = e.message);
    } finally {
      if (mounted) setState(() => _mineLoading = false);
    }
  }

  Future<void> _createPlaylist() async {
    final max = _home?.limits.playlistNameMax ?? 60;
    final name = await askPlaylistName(context, max: max, title: 'New playlist');
    if (name == null) return;
    try {
      await _repo.createPlaylist(name);
      await _loadMine();
    } on SoundException catch (e) {
      if (mounted) soundSnack(context, e.message);
    }
  }

  // ----------------------------------------------------------- challenges

  Future<void> _toggleDay(SoundChallenge c, ChallengeDay day) async {
    final key = '${c.id}:${day.dayNumber}';
    if (_busyDays.contains(key)) return;
    setState(() => _busyDays.add(key));
    try {
      final r = await _repo.setDay(c.id, day.dayNumber, done: !day.done);
      if (!mounted) return;
      setState(() {
        _points = r.points;
        _challenges = [for (final x in _challenges) x.id == c.id ? r.challenge : x];
      });
      if (r.message != null) soundSnack(context, r.message!);
    } on SoundException catch (e) {
      if (!mounted) return;
      soundSnack(context, e.message);
      if (e.code == 'day_unavailable' || e.code == 'not_found') {
        try {
          final fresh = await _repo.challenges();
          if (mounted) {
            setState(() {
              _points = fresh.points;
              _challenges = fresh.challenges;
            });
          }
        } catch (_) {}
      }
    } finally {
      if (mounted) setState(() => _busyDays.remove(key));
    }
  }

  void _open(Sound s) => context.push('/community/sound/${s.id}');

  void _selectTab(String id) {
    setState(() => _tab = id);
    if (id == 'mine') _loadMine();
  }

  // ----------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final h = _home;
    final tabs = (h?.tabs.isNotEmpty ?? false)
        ? h!.tabs
        : const [
            (id: 'library', label: 'Library'),
            (id: 'mine', label: 'My Sound'),
            (id: 'packs', label: 'Date-night packs'),
            (id: 'challenges', label: 'Challenges'),
          ];
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Column(
          children: [
            TitleBar(title: _copy('title', 'The Covenant Sound')),
            Expanded(
              child: h == null
                  ? Center(
                      child: _error == null
                          ? const CircularProgressIndicator(color: AppColors.lime)
                          : Padding(
                              padding: const EdgeInsets.all(AppDimens.pageMargin),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(_error!, style: AppTextStyles.body(color: AppColors.muted), textAlign: TextAlign.center),
                                  const SizedBox(height: AppDimens.space4),
                                  BigSecondaryButton(label: 'Tap to retry', onPressed: _load),
                                ],
                              ),
                            ),
                    )
                  : RefreshIndicator(
                      color: AppColors.lime,
                      onRefresh: _load,
                      child: ListView(
                        controller: _scroll,
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, 0, AppDimens.pageMargin, AppDimens.space6),
                        children: [
                          Text(
                            _copy('subtitle', 'Listen. Reflect. Connect.'),
                            style: AppTextStyles.secondary(color: AppColors.cream.withOpacity(0.75)),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: AppDimens.space3),
                          Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                              decoration: BoxDecoration(color: kTintFill, border: Border.all(color: kTintBorder)),
                              child: Text(
                                h.pointsLabel != null && _points == h.points ? h.pointsLabel! : '$_points Covenant points',
                                style: AppTextStyles.secondary(color: AppColors.lime),
                              ),
                            ),
                          ),
                          const SizedBox(height: AppDimens.space4),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final t in tabs) ...[
                                  SquareChip(label: t.label, selected: _tab == t.id, onTap: () => _selectTab(t.id)),
                                  const SizedBox(width: AppDimens.space2),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: AppDimens.space4),
                          ...switch (_tab) {
                            'mine' => _mineTab(),
                            'packs' => _packsTab(h),
                            'challenges' => _challengesTab(),
                            _ => _libraryTab(h),
                          },
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _libraryTab(SoundHome h) {
    final page = _page;
    final featured = page?.featured;
    return [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: kFieldFill, border: Border.all(color: AppColors.cream.withOpacity(0.15))),
        child: Row(
          children: [
            const Icon(Icons.search, color: AppColors.muted),
            const SizedBox(width: AppDimens.space2),
            Expanded(
              child: TextField(
                controller: _search,
                onChanged: _onSearchChanged,
                textInputAction: TextInputAction.search,
                style: AppTextStyles.body(),
                decoration: InputDecoration(
                  hintText: _copy('search_placeholder', 'Search worship, podcasts, teachings…'),
                  hintStyle: AppTextStyles.body(color: AppColors.muted),
                  border: InputBorder.none,
                ),
              ),
            ),
            if (_search.text.isNotEmpty)
              GestureDetector(
                onTap: () {
                  _search.clear();
                  _onSearchChanged('');
                },
                child: const Icon(Icons.close, color: AppColors.muted, size: 20),
              ),
          ],
        ),
      ),
      const SizedBox(height: AppDimens.space3),
      if (h.categories.isNotEmpty)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              SquareChip(
                label: 'All',
                selected: _categoryId == null,
                onTap: () {
                  setState(() => _categoryId = null);
                  _reloadLibrary();
                },
              ),
              for (final c in h.categories) ...[
                const SizedBox(width: AppDimens.space2),
                SquareChip(
                  label: [c.icon, c.name].whereType<String>().join(' '),
                  selected: _categoryId == c.id,
                  onTap: () {
                    setState(() => _categoryId = _categoryId == c.id ? null : c.id);
                    _reloadLibrary();
                  },
                ),
              ],
            ],
          ),
        ),
      const SizedBox(height: AppDimens.space4),
      if (_libraryLoading)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: AppDimens.space6),
          child: Center(child: CircularProgressIndicator(color: AppColors.lime)),
        )
      else ...[
        if (featured != null) ...[
          FeaturedSoundCard(sound: featured, onTap: () => _open(featured), label: _copy('featured_label', 'Featured this week')),
          const SizedBox(height: AppDimens.space5),
        ],
        if (page?.heading != null) ...[
          SectionLabel(page!.heading!, divider: true),
          const SizedBox(height: AppDimens.space2),
        ],
        if (_items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppDimens.space5),
            child: Text(page?.empty ?? _copy('empty_library', 'Nothing here yet.'), style: AppTextStyles.body(color: AppColors.muted)),
          ),
        for (final s in _items) SoundTile(sound: s, onTap: () => _open(s)),
        if (_loadingMore)
          const Padding(
            padding: EdgeInsets.all(AppDimens.space4),
            child: Center(child: CircularProgressIndicator(color: AppColors.lime)),
          )
        else if (page?.hasMore == true)
          Center(
            child: TextButton(
              onPressed: _loadMore,
              child: Text('Show more', style: AppTextStyles.bodyBold(color: AppColors.lime)),
            ),
          ),
      ],
    ];
  }

  List<Widget> _mineTab() {
    final m = _mine;
    if (m == null) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppDimens.space6),
          child: Center(
            child: _mineLoading || _mineError == null
                ? const CircularProgressIndicator(color: AppColors.lime)
                : Column(
                    children: [
                      Text(_mineError!, style: AppTextStyles.body(color: AppColors.muted), textAlign: TextAlign.center),
                      const SizedBox(height: AppDimens.space3),
                      BigSecondaryButton(label: 'Tap to retry', onPressed: _loadMine),
                    ],
                  ),
          ),
        ),
      ];
    }
    return [
      SectionLabel('Saved · ${m.saved.length}', divider: true),
      const SizedBox(height: AppDimens.space2),
      if (m.saved.isEmpty) _empty(_copy('empty_saved', 'Sounds you save appear here.')),
      for (final s in m.saved) SoundTile(sound: s, onTap: () => _open(s)),
      const SizedBox(height: AppDimens.space5),
      SectionLabel('Liked · ${m.liked.length}', divider: true),
      const SizedBox(height: AppDimens.space2),
      if (m.liked.isEmpty) _empty(_copy('empty_liked', 'Sounds you like appear here.')),
      for (final s in m.liked) SoundTile(sound: s, onTap: () => _open(s)),
      const SizedBox(height: AppDimens.space5),
      Row(
        children: [
          Expanded(child: SectionLabel('Playlists · ${m.playlists.length}')),
          if (m.playlists.length < m.maxPlaylists)
            TextButton.icon(
              onPressed: _createPlaylist,
              icon: const Icon(Icons.add, color: AppColors.lime, size: 18),
              label: Text('New playlist', style: AppTextStyles.bodyBold(color: AppColors.lime)),
            ),
        ],
      ),
      Divider(height: 1, color: AppColors.cream.withOpacity(0.12)),
      const SizedBox(height: AppDimens.space2),
      if (m.playlists.isEmpty) _empty(_copy('empty_playlists', 'Make a playlist to keep sounds together.')),
      for (final p in m.playlists)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Container(
            width: 44,
            height: 44,
            color: kTintFill,
            child: const Icon(Icons.queue_music, color: AppColors.lime),
          ),
          title: Text(p.name, style: AppTextStyles.bodyBold()),
          subtitle: Text('${p.count} ${p.count == 1 ? 'sound' : 'sounds'}', style: AppTextStyles.secondary()),
          trailing: const Icon(Icons.chevron_right, color: AppColors.muted),
          onTap: () async {
            await Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => SoundPlaylistScreen(
                playlist: p,
                nameMax: _home?.limits.playlistNameMax ?? 60,
                emptyText: _copy('empty_playlist', 'This playlist is empty. Add sounds from the player.'),
              ),
            ));
            if (mounted) _loadMine();
          },
        ),
    ];
  }

  Widget _empty(String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: AppDimens.space3),
        child: Text(text, style: AppTextStyles.body(color: AppColors.muted)),
      );

  List<Widget> _packsTab(SoundHome h) {
    if (h.packs.isEmpty) {
      return [_empty(_copy('empty_packs', 'Date-night packs are on the way.'))];
    }
    return [
      for (final p in h.packs) ...[
        GestureDetector(
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SoundPackScreen(pack: p))),
          child: Container(
            decoration: BoxDecoration(color: kFieldFill, border: Border.all(color: AppColors.cream.withOpacity(0.15))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (p.coverUrl != null)
                  AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Image.network(p.coverUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: kTintFill)),
                  ),
                Padding(
                  padding: const EdgeInsets.all(AppDimens.space4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.title, style: AppTextStyles.displaySmall()),
                      if (p.blurb != null) ...[
                        const SizedBox(height: AppDimens.space2),
                        Text(p.blurb!, style: AppTextStyles.secondary(color: AppColors.cream.withOpacity(0.75))),
                      ],
                      const SizedBox(height: AppDimens.space3),
                      Text(
                        '${p.prompts.length} ${p.prompts.length == 1 ? 'prompt' : 'prompts'}${p.sound != null ? ' · ${p.sound!.kindLabel}' : ''}',
                        style: AppTextStyles.secondary(color: AppColors.lime),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppDimens.space4),
      ],
    ];
  }

  List<Widget> _challengesTab() {
    if (_challenges.isEmpty) return [_empty(_copy('empty_challenges', 'No listening challenges right now.'))];
    return [
      Text(
        'Tick a day when you finish it. These points belong to this screen only — they are not your Covenant Points wallet.',
        style: AppTextStyles.secondary(),
      ),
      const SizedBox(height: AppDimens.space4),
      for (final c in _challenges) ...[
        Container(
          padding: const EdgeInsets.all(AppDimens.space4),
          decoration: BoxDecoration(
            color: c.completed ? kTintFill : kFieldFill,
            border: Border.all(color: c.completed ? kTintBorder : AppColors.cream.withOpacity(0.15)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: Text(c.title, style: AppTextStyles.heading())),
                  if (c.badge != null)
                    Container(
                      margin: const EdgeInsets.only(left: AppDimens.space2),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      color: AppColors.lime,
                      child: Text(c.badge!, style: AppTextStyles.secondary(color: AppColors.ink).copyWith(fontSize: 12)),
                    ),
                ],
              ),
              if (c.blurb != null) ...[
                const SizedBox(height: AppDimens.space2),
                Text(c.blurb!, style: AppTextStyles.secondary(color: AppColors.cream.withOpacity(0.75))),
              ],
              const SizedBox(height: AppDimens.space3),
              LinearProgressIndicator(
                value: c.totalDays == 0 ? 0 : c.doneDays / c.totalDays,
                color: AppColors.lime,
                backgroundColor: AppColors.cream.withOpacity(0.12),
              ),
              const SizedBox(height: AppDimens.space2),
              Text(
                [c.progressLabel ?? '${c.doneDays}/${c.totalDays} days', if (c.pointsEarned > 0) '${c.pointsEarned} pts earned'].join(' · '),
                style: AppTextStyles.secondary(),
              ),
              const SizedBox(height: AppDimens.space2),
              for (final d in c.days) _dayRow(c, d),
            ],
          ),
        ),
        const SizedBox(height: AppDimens.space4),
      ],
    ];
  }

  Widget _dayRow(SoundChallenge c, ChallengeDay d) {
    final busy = _busyDays.contains('${c.id}:${d.dayNumber}');
    final next = !d.done && c.nextDay == d.dayNumber;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: AppColors.cream.withOpacity(0.08)))),
      child: Row(
        children: [
          GestureDetector(
            onTap: busy ? null : () => _toggleDay(c, d),
            child: Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: d.done ? AppColors.lime : Colors.transparent,
                border: Border.all(color: d.done || next ? AppColors.lime : AppColors.cream.withOpacity(0.35), width: 1.5),
              ),
              child: busy
                  ? SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: d.done ? AppColors.ink : AppColors.lime))
                  : (d.done ? const Icon(Icons.check, size: 18, color: AppColors.ink) : null),
            ),
          ),
          const SizedBox(width: AppDimens.space3),
          Expanded(
            child: GestureDetector(
              onTap: d.sound == null ? null : () => _open(d.sound!),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(d.label.toUpperCase(), style: AppTextStyles.label(color: next ? AppColors.lime : AppColors.muted).copyWith(fontSize: 10)),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      if (d.sound != null) ...[
                        const Icon(Icons.play_circle_outline, size: 16, color: AppColors.lime),
                        const SizedBox(width: 4),
                      ],
                      Flexible(
                        child: Text(
                          d.title,
                          style: AppTextStyles.body(color: d.sound != null ? AppColors.cream : AppColors.cream.withOpacity(0.85)),
                        ),
                      ),
                    ],
                  ),
                  if (d.note != null) Text(d.note!, style: AppTextStyles.secondary()),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
