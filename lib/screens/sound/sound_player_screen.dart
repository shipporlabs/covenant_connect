import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../models/sound.dart';
import '../../repositories/sound_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/screen_kit.dart';
import 'sound_widgets.dart';
import 'youtube_player.dart';

/// The player — v4.5 §4 (`GET /sound?id=`). YouTube player, like, save,
/// add to playlist, share, reflections and "More like this".
class SoundPlayerScreen extends StatefulWidget {
  const SoundPlayerScreen({super.key, required this.soundId});
  final String soundId;

  @override
  State<SoundPlayerScreen> createState() => _SoundPlayerScreenState();
}

class _SoundPlayerScreenState extends State<SoundPlayerScreen> {
  final _repo = SoundRepository();
  final _reflection = TextEditingController();

  SoundDetail? _detail;
  Sound? _sound;
  List<Reflection> _reflections = [];
  bool _hasMore = false;
  bool _loadingMore = false;
  String? _error;
  bool _gone = false;
  bool _posting = false;
  String? _reflectionError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reflection.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final d = await _repo.sound(widget.soundId);
      if (!mounted) return;
      setState(() {
        _detail = d;
        _sound = d.sound;
        _reflections = d.reflections;
        _hasMore = d.reflectionsHasMore;
      });
    } on SoundException catch (e) {
      if (!mounted) return;
      setState(() {
        _gone = e.code == 'not_found';
        _error = _gone ? 'This sound is no longer available.' : e.message;
      });
    }
  }

  Future<void> _more() async {
    if (_loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final d = await _repo.moreReflections(widget.soundId, _reflections.length);
      if (!mounted) return;
      final seen = _reflections.map((r) => r.id).toSet();
      setState(() {
        _reflections = [..._reflections, ...d.reflections.where((r) => !seen.contains(r.id))];
        _hasMore = d.reflectionsHasMore;
      });
    } on SoundException catch (e) {
      if (mounted) soundSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _toggleLike() async {
    final s = _sound!;
    final on = !s.liked;
    setState(() => _sound = s.copyWith(liked: on, likes: on ? s.likes + 1 : (s.likes > 0 ? s.likes - 1 : 0)));
    try {
      final r = await _repo.like(s.id, on);
      if (mounted) setState(() => _sound = _sound!.copyWith(liked: r.liked, likes: r.likes));
    } on SoundException catch (e) {
      if (!mounted) return;
      setState(() => _sound = s);
      soundSnack(context, e.message);
    }
  }

  Future<void> _toggleSave() async {
    final s = _sound!;
    final on = !s.saved;
    setState(() => _sound = s.copyWith(saved: on));
    try {
      final r = await _repo.save(s.id, on);
      if (!mounted) return;
      setState(() => _sound = _sound!.copyWith(saved: r.saved));
      soundSnack(context, r.message ?? (r.saved ? 'Saved to My Sound' : 'Removed from My Sound'));
    } on SoundException catch (e) {
      if (!mounted) return;
      setState(() => _sound = s);
      soundSnack(context, e.message);
    }
  }

  Future<void> _share() async {
    var share = _sound?.share;
    try {
      share ??= await _repo.share(widget.soundId);
    } on SoundException catch (e) {
      if (mounted) soundSnack(context, e.message);
      return;
    }
    if (share != null) await shareSound(share);
  }

  Future<void> _post() async {
    final d = _detail!;
    final body = _reflection.text.trim();
    if (body.length < d.reflectionMin || body.length > d.reflectionMax) {
      setState(() => _reflectionError = 'Write between ${d.reflectionMin} and ${d.reflectionMax} characters.');
      return;
    }
    setState(() {
      _posting = true;
      _reflectionError = null;
    });
    try {
      final r = await _repo.reflect(widget.soundId, body);
      if (!mounted) return;
      FocusScope.of(context).unfocus();
      setState(() {
        _reflections = [r, ..._reflections];
        _reflection.clear();
      });
    } on SoundException catch (e) {
      if (!mounted) return;
      if (e.code == 'invalid_reflection') {
        setState(() => _reflectionError = e.message);
      } else {
        soundSnack(context, e.message);
      }
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  Future<void> _delete(Reflection r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: const Color(0xFF0E100B),
        shape: const RoundedRectangleBorder(),
        title: Text('Delete your reflection?', style: AppTextStyles.heading()),
        content: Text('This removes it for everyone.', style: AppTextStyles.body(color: AppColors.muted)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text('Cancel', style: AppTextStyles.body(color: AppColors.muted))),
          TextButton(onPressed: () => Navigator.pop(d, true), child: Text('Delete', style: AppTextStyles.bodyBold(color: AppColors.alert))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _repo.deleteReflection(r.id);
      if (mounted) setState(() => _reflections = _reflections.where((x) => x.id != r.id).toList());
    } on SoundException catch (e) {
      if (!mounted) return;
      soundSnack(context, e.message);
      if (e.code == 'not_found') _load();
    }
  }

  Future<void> _report(Reflection r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: const Color(0xFF0E100B),
        shape: const RoundedRectangleBorder(),
        title: Text('Report this reflection?', style: AppTextStyles.heading()),
        content: Text("Our team will look at it. ${r.authorName} won't know who reported it.", style: AppTextStyles.body(color: AppColors.muted)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text('Cancel', style: AppTextStyles.body(color: AppColors.muted))),
          TextButton(onPressed: () => Navigator.pop(d, true), child: Text('Report', style: AppTextStyles.bodyBold(color: AppColors.lime))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final msg = await _repo.reportReflection(r.id);
      if (mounted) soundSnack(context, msg);
    } on SoundException catch (e) {
      if (!mounted) return;
      soundSnack(context, e.code == 'own_reflection' ? 'This is your own reflection — you can delete it instead.' : e.message);
    }
  }

  Future<void> _addToPlaylist() async {
    final d = _detail!;
    final s = _sound!;
    var playlists = List<SoundPlaylist>.from(d.playlists);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF0E100B),
      shape: const RoundedRectangleBorder(),
      isScrollControlled: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, setSheet) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(sheet).size.height * 0.8),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space5, AppDimens.pageMargin, AppDimens.space4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Add to playlist', style: AppTextStyles.displaySmall()),
                  const SizedBox(height: AppDimens.space2),
                  Text(s.title, style: AppTextStyles.secondary(), maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: AppDimens.space3),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        if (playlists.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: AppDimens.space3),
                            child: Text('You have no playlists yet.', style: AppTextStyles.body(color: AppColors.muted)),
                          ),
                        for (final p in playlists)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(p.name, style: AppTextStyles.body()),
                            trailing: p.contains
                                ? Text('Added', style: AppTextStyles.secondary(color: AppColors.lime))
                                : const Icon(Icons.add, color: AppColors.lime),
                            onTap: p.contains
                                ? null
                                : () async {
                                    try {
                                      await _repo.addToPlaylist(p.id, s.id);
                                      playlists = [
                                        for (final x in playlists)
                                          x.id == p.id ? SoundPlaylist(id: x.id, name: x.name, count: x.count + 1, contains: true) : x,
                                      ];
                                      setSheet(() {});
                                      if (mounted) soundSnack(context, 'Added to ${p.name}');
                                    } on SoundException catch (e) {
                                      if (mounted) soundSnack(context, e.message);
                                    }
                                  },
                          ),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.playlist_add, color: AppColors.lime),
                          title: Text('New playlist', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                          onTap: () async {
                            final name = await askPlaylistName(context, max: 60, title: 'New playlist');
                            if (name == null) return;
                            try {
                              final created = await _repo.createPlaylist(name);
                              final added = await _repo.addToPlaylist(created.id, s.id);
                              playlists = [
                                ...playlists,
                                SoundPlaylist(id: added.id, name: added.name, count: added.sounds.length, contains: true),
                              ];
                              setSheet(() {});
                              if (mounted) soundSnack(context, 'Added to ${added.name}');
                            } on SoundException catch (e) {
                              if (mounted) soundSnack(context, e.message);
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (mounted) setState(() => _detail = SoundDetail(
          sound: d.sound,
          reflections: d.reflections,
          reflectionTotal: d.reflectionTotal,
          reflectionsHasMore: d.reflectionsHasMore,
          reflectionMin: d.reflectionMin,
          reflectionMax: d.reflectionMax,
          placeholder: d.placeholder,
          emptyReflections: d.emptyReflections,
          playlists: playlists,
          moreLikeThis: d.moreLikeThis,
        ));
  }

  @override
  Widget build(BuildContext context) {
    final d = _detail;
    final s = _sound;
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Column(
          children: [
            const TitleBar(title: 'The Covenant Sound'),
            Expanded(
              child: d == null || s == null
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
                                  _gone
                                      ? BigPrimaryButton(label: 'Go back', onPressed: () => context.canPop() ? context.pop() : context.go('/community/sound'))
                                      : BigSecondaryButton(label: 'Tap to retry', onPressed: _load),
                                ],
                              ),
                            ),
                    )
                  : ListView(
                      padding: const EdgeInsets.only(bottom: AppDimens.space6),
                      children: [
                        YouTubePlayerBox(key: ValueKey(s.id), playback: s.playback),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space4, AppDimens.pageMargin, 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(s.meta.toUpperCase(), style: AppTextStyles.label(color: AppColors.lime)),
                              const SizedBox(height: AppDimens.space2),
                              Text(s.title, style: AppTextStyles.displayMedium()),
                              if (s.description != null) ...[
                                const SizedBox(height: AppDimens.space3),
                                Text(s.description!, style: AppTextStyles.body(color: AppColors.cream.withOpacity(0.8)).copyWith(height: 1.5)),
                              ],
                              const SizedBox(height: AppDimens.space4),
                              Row(
                                children: [
                                  _Action(
                                    icon: s.liked ? Icons.favorite : Icons.favorite_border,
                                    label: '${s.likes}',
                                    active: s.liked,
                                    onTap: _toggleLike,
                                  ),
                                  _Action(
                                    icon: s.saved ? Icons.bookmark : Icons.bookmark_border,
                                    label: s.saved ? 'Saved' : 'Save',
                                    active: s.saved,
                                    onTap: _toggleSave,
                                  ),
                                  _Action(icon: Icons.playlist_add, label: 'Playlist', onTap: _addToPlaylist),
                                  _Action(icon: Icons.ios_share, label: 'Share', onTap: _share),
                                ],
                              ),
                              const SizedBox(height: AppDimens.space6),
                              SectionLabel('Reflections${d.reflectionTotal > 0 ? ' · ${d.reflectionTotal}' : ''}', divider: true),
                              const SizedBox(height: AppDimens.space4),
                              _composer(d),
                              const SizedBox(height: AppDimens.space4),
                              if (_reflections.isEmpty)
                                Text(d.emptyReflections ?? 'Be the first to reflect on this.', style: AppTextStyles.body(color: AppColors.muted)),
                              for (final r in _reflections)
                                _ReflectionRow(
                                  reflection: r,
                                  onDelete: r.canDelete || r.mine ? () => _delete(r) : null,
                                  onReport: !r.mine ? () => _report(r) : null,
                                ),
                              if (_hasMore)
                                Center(
                                  child: TextButton(
                                    onPressed: _loadingMore ? null : _more,
                                    child: Text(_loadingMore ? 'Loading…' : 'More reflections', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                                  ),
                                ),
                              if (d.moreLikeThis.isNotEmpty) ...[
                                const SizedBox(height: AppDimens.space6),
                                const SectionLabel('More like this', divider: true),
                                const SizedBox(height: AppDimens.space2),
                                for (final m in d.moreLikeThis)
                                  SoundTile(sound: m, onTap: () => context.pushReplacement('/community/sound/${m.id}')),
                              ],
                            ],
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

  Widget _composer(SoundDetail d) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
          decoration: BoxDecoration(
            color: kFieldFill,
            border: Border.all(color: _reflectionError != null ? AppColors.alert : AppColors.cream.withOpacity(0.15)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _reflection,
                  minLines: 1,
                  maxLines: 5,
                  maxLength: d.reflectionMax,
                  textCapitalization: TextCapitalization.sentences,
                  style: AppTextStyles.body(),
                  onChanged: (_) => setState(() => _reflectionError = null),
                  decoration: InputDecoration(
                    hintText: d.placeholder ?? 'What did this stir in you?',
                    hintStyle: AppTextStyles.body(color: AppColors.muted),
                    border: InputBorder.none,
                    isDense: true,
                    counterText: '',
                  ),
                ),
              ),
              _posting
                  ? const Padding(
                      padding: EdgeInsets.all(10),
                      child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.lime)),
                    )
                  : IconButton(
                      onPressed: _reflection.text.trim().isEmpty ? null : _post,
                      icon: Icon(Icons.send, color: _reflection.text.trim().isEmpty ? AppColors.muted : AppColors.lime),
                    ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _reflectionError ?? '${_reflection.text.trim().length}/${d.reflectionMax}',
          style: AppTextStyles.secondary(color: _reflectionError != null ? AppColors.alert : AppColors.muted),
        ),
      ],
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, required this.onTap, this.active = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) => Expanded(
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppDimens.space2),
            child: Column(
              children: [
                Icon(icon, color: active ? AppColors.lime : AppColors.cream),
                const SizedBox(height: 4),
                Text(label, style: AppTextStyles.secondary(color: active ? AppColors.lime : AppColors.muted)),
              ],
            ),
          ),
        ),
      );
}

class _ReflectionRow extends StatelessWidget {
  const _ReflectionRow({required this.reflection, this.onDelete, this.onReport});
  final Reflection reflection;
  final VoidCallback? onDelete;
  final VoidCallback? onReport;

  @override
  Widget build(BuildContext context) {
    final r = reflection;
    final dim = r.hiddenByTeam;
    final photo = r.authorPhotoUrl;
    return Opacity(
      opacity: dim ? 0.5 : 1,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: AppDimens.space3),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.cream.withOpacity(0.08)))),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: kTintFill,
              foregroundImage: photo == null ? null : NetworkImage(photo),
              child: Text(r.initials, style: AppTextStyles.secondary(color: AppColors.lime)),
            ),
            const SizedBox(width: AppDimens.space3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(child: Text(r.mine ? '${r.authorName} (you)' : r.authorName, style: AppTextStyles.bodyBold(), overflow: TextOverflow.ellipsis)),
                      if (r.createdAt != null) ...[
                        const SizedBox(width: AppDimens.space2),
                        Text(soundWhen(r.createdAt!), style: AppTextStyles.secondary()),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(r.body, style: AppTextStyles.body(color: AppColors.cream.withOpacity(0.85)).copyWith(height: 1.45)),
                  if (dim) ...[
                    const SizedBox(height: 4),
                    Text('Hidden by the team', style: AppTextStyles.secondary(color: AppColors.alert)),
                  ],
                ],
              ),
            ),
            if (onDelete != null || onReport != null)
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert, color: AppColors.muted, size: 20),
                color: const Color(0xFF1A1D14),
                onSelected: (v) {
                  if (v == 'delete') onDelete?.call();
                  if (v == 'report') onReport?.call();
                },
                itemBuilder: (_) => [
                  if (onDelete != null) PopupMenuItem(value: 'delete', child: Text('Delete', style: AppTextStyles.body())),
                  if (onReport != null) PopupMenuItem(value: 'report', child: Text('Report', style: AppTextStyles.body())),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
