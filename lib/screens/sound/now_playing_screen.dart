import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../config/app_config.dart';
import '../../models/sound_item.dart';
import '../../repositories/sound_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/member_avatar.dart';

/// Full-screen "Now Playing" player — scrub bar, transport controls, and
/// an up-next queue drawn from the rest of the catalog. No
/// `audio_player`-style package is in `pubspec.yaml` (and `pub get` can't
/// run in this sandbox to add one), so playback here is **UI-only**: the
/// play/pause state toggles and the scrub position is a local animation,
/// but no real audio ever plays. Wire a real player (just_audio /
/// audioplayers) using [SoundItem.audioUrl] as the source when the
/// package is added — nothing else about this screen needs to change.
class NowPlayingScreen extends StatefulWidget {
  const NowPlayingScreen({super.key, required this.soundId});
  final String soundId;

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen> {
  final _repository = SoundRepository();
  SoundItem? _current;
  List<SoundItem> _upNext = [];
  bool _loading = true;
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final current = await _repository.soundDetails(widget.soundId);
      final all = await _repository.fetchAll();
      if (mounted) {
        setState(() {
          _current = current;
          _upNext = all.where((i) => i.id != current.id).take(6).toList();
        });
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = _current;
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
            : item == null
                ? Center(child: Text('Not found.', style: AppTextStyles.secondary()))
                : Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
                    child: Column(
                      children: [
                        const SizedBox(height: AppDimens.space2),
                        Row(
                          children: [
                            IconButton(onPressed: () => context.pop(), icon: const Icon(Icons.keyboard_arrow_down, color: AppColors.cream, size: 28)),
                            const Spacer(),
                            Text('NOW PLAYING', style: AppTextStyles.label(color: AppColors.muted)),
                            const Spacer(),
                            const SizedBox(width: 44),
                          ],
                        ),
                        const SizedBox(height: AppDimens.space5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                          child: SizedBox(
                            width: 260,
                            height: 260,
                            child: MemberAvatar(storagePath: item.thumbnailStoragePath, bucket: AppConfig.bucketSoundThumbnails, borderRadius: AppDimens.radiusCard),
                          ),
                        ),
                        const SizedBox(height: AppDimens.space5),
                        Text(item.title, style: AppTextStyles.displaySmall().copyWith(fontSize: 20), textAlign: TextAlign.center),
                        const SizedBox(height: 4),
                        Text('${item.category} · ${item.duration}', style: AppTextStyles.secondary()),
                        const SizedBox(height: AppDimens.space5),
                        SliderTheme(
                          data: SliderThemeData(
                            activeTrackColor: AppColors.lime,
                            inactiveTrackColor: AppColors.cardBorderDark,
                            thumbColor: AppColors.lime,
                            trackHeight: 3,
                            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                          ),
                          child: Slider(value: _playing ? 0.35 : 0, onChanged: (_) {}),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(_playing ? '1:24' : '0:00', style: AppTextStyles.secondary()),
                            Text(item.duration, style: AppTextStyles.secondary()),
                          ],
                        ),
                        const SizedBox(height: AppDimens.space4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton(onPressed: () {}, icon: const Icon(Icons.skip_previous, color: AppColors.cream, size: 32)),
                            const SizedBox(width: AppDimens.space4),
                            InkWell(
                              onTap: () => setState(() => _playing = !_playing),
                              borderRadius: BorderRadius.circular(36),
                              child: Container(
                                width: 72,
                                height: 72,
                                decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.lime),
                                child: Icon(_playing ? Icons.pause : Icons.play_arrow, color: AppColors.ink, size: 36),
                              ),
                            ),
                            const SizedBox(width: AppDimens.space4),
                            IconButton(onPressed: () {}, icon: const Icon(Icons.skip_next, color: AppColors.cream, size: 32)),
                          ],
                        ),
                        const SizedBox(height: AppDimens.space6),
                        if (_upNext.isNotEmpty) ...[
                          Align(alignment: Alignment.centerLeft, child: Text('UP NEXT', style: AppTextStyles.label(color: AppColors.muted))),
                          const SizedBox(height: AppDimens.space2),
                          Expanded(
                            child: ListView.separated(
                              itemCount: _upNext.length,
                              separatorBuilder: (_, __) => const SizedBox(height: AppDimens.space2),
                              itemBuilder: (context, i) {
                                final track = _upNext[i];
                                return InkWell(
                                  onTap: () => context.pushReplacement('/community/sound/now-playing/${track.id}'),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 38,
                                        height: 38,
                                        child: MemberAvatar(storagePath: track.thumbnailStoragePath, bucket: AppConfig.bucketSoundThumbnails, borderRadius: AppDimens.radiusCard),
                                      ),
                                      const SizedBox(width: AppDimens.space3),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(track.title, style: AppTextStyles.bodyBold().copyWith(fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis),
                                            Text('${track.category} · ${track.duration}', style: AppTextStyles.secondary()),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                        ] else
                          const Spacer(),
                        const SizedBox(height: AppDimens.space3),
                      ],
                    ),
                  ),
      ),
    );
  }
}
