import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../models/sound.dart';
import '../../repositories/sound_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/screen_kit.dart';
import 'sound_widgets.dart';

/// One of my playlists (v4.5 §6): reorder one place at a time, remove,
/// rename, delete. Every change returns the fresh ordered list.
class SoundPlaylistScreen extends StatefulWidget {
  const SoundPlaylistScreen({super.key, required this.playlist, required this.nameMax, required this.emptyText});
  final SoundPlaylist playlist;
  final int nameMax;
  final String emptyText;

  @override
  State<SoundPlaylistScreen> createState() => _SoundPlaylistScreenState();
}

class _SoundPlaylistScreenState extends State<SoundPlaylistScreen> {
  final _repo = SoundRepository();
  late SoundPlaylist _p = widget.playlist;
  bool _busy = false;

  Future<void> _run(Future<SoundPlaylist> Function() call) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final fresh = await call();
      if (mounted) setState(() => _p = fresh);
    } on SoundException catch (e) {
      if (!mounted) return;
      if (e.code != 'cannot_move') soundSnack(context, e.message);
      if (e.code == 'not_found') Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rename() async {
    final name = await askPlaylistName(context, initial: _p.name, max: widget.nameMax, title: 'Rename playlist');
    if (name == null || name == _p.name) return;
    await _run(() => _repo.renamePlaylist(_p.id, name));
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: const Color(0xFF0E100B),
        shape: const RoundedRectangleBorder(),
        title: Text('Delete “${_p.name}”?', style: AppTextStyles.heading()),
        content: Text("This can't be undone. The sounds stay in the library.", style: AppTextStyles.body(color: AppColors.muted)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text('Cancel', style: AppTextStyles.body(color: AppColors.muted))),
          TextButton(onPressed: () => Navigator.pop(d, true), child: Text('Delete', style: AppTextStyles.bodyBold(color: AppColors.alert))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _repo.deletePlaylist(_p.id);
      if (mounted) Navigator.of(context).pop();
    } on SoundException catch (e) {
      if (mounted) soundSnack(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sounds = _p.sounds;
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Column(
          children: [
            Stack(
              children: [
                TitleBar(title: _p.name),
                Positioned(
                  right: AppDimens.space1,
                  top: 4,
                  child: PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert, color: AppColors.cream),
                    color: const Color(0xFF1A1D14),
                    onSelected: (v) => v == 'rename' ? _rename() : _delete(),
                    itemBuilder: (_) => [
                      PopupMenuItem(value: 'rename', child: Text('Rename', style: AppTextStyles.body())),
                      PopupMenuItem(value: 'delete', child: Text('Delete playlist', style: AppTextStyles.body(color: AppColors.alert))),
                    ],
                  ),
                ),
              ],
            ),
            if (_busy) const LinearProgressIndicator(color: AppColors.lime, minHeight: 2),
            Expanded(
              child: sounds.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppDimens.pageMargin),
                        child: Text(widget.emptyText, style: AppTextStyles.body(color: AppColors.muted), textAlign: TextAlign.center),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin, vertical: AppDimens.space2),
                      itemCount: sounds.length,
                      itemBuilder: (_, i) {
                        final s = sounds[i];
                        return SoundTile(
                          sound: s,
                          onTap: () => context.push('/community/sound/${s.id}'),
                          trailing: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints.tightFor(width: 36, height: 28),
                                onPressed: i == 0 || _busy ? null : () => _run(() => _repo.move(_p.id, s.id, up: true)),
                                icon: Icon(Icons.arrow_upward, size: 18, color: i == 0 ? AppColors.muted.withOpacity(0.3) : AppColors.cream),
                              ),
                              IconButton(
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints.tightFor(width: 36, height: 28),
                                onPressed: _busy ? null : () => _run(() => _repo.removeFromPlaylist(_p.id, s.id)),
                                icon: const Icon(Icons.close, size: 18, color: AppColors.muted),
                              ),
                              IconButton(
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints.tightFor(width: 36, height: 28),
                                onPressed: i == sounds.length - 1 || _busy ? null : () => _run(() => _repo.move(_p.id, s.id, up: false)),
                                icon: Icon(Icons.arrow_downward, size: 18, color: i == sounds.length - 1 ? AppColors.muted.withOpacity(0.3) : AppColors.cream),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
