import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';

/// Voice note in a chat bubble — screen 24. Shows the length before it
/// plays (`duration_seconds`); the bars fill lime as it plays. Only one
/// voice note plays at a time.
///
/// [resolveUrl] returns a fresh signed link (they last 1 hour, v3.8 §3);
/// the chat re-reads the conversation when the one it has is too old.
class VoiceNotePlayer extends StatefulWidget {
  const VoiceNotePlayer({
    super.key,
    required this.seed,
    required this.durationSeconds,
    required this.resolveUrl,
    this.onLinkFailed,
  });

  final String seed;
  final int? durationSeconds;
  final Future<String?> Function() resolveUrl;

  /// Called when playback fails, so the chat can refresh its links.
  final VoidCallback? onLinkFailed;

  @override
  State<VoiceNotePlayer> createState() => _VoiceNotePlayerState();
}

class _VoiceNotePlayerState extends State<VoiceNotePlayer> {
  static _VoiceNotePlayerState? _playing;

  AudioPlayer? _player;
  final _subs = <StreamSubscription<dynamic>>[];
  Duration _position = Duration.zero;
  Duration? _duration;
  bool _isPlaying = false;
  bool _starting = false;

  Duration get _total => _duration ?? Duration(seconds: widget.durationSeconds ?? 0);

  AudioPlayer _ensurePlayer() {
    final existing = _player;
    if (existing != null) return existing;
    final p = AudioPlayer();
    _subs.add(p.onPositionChanged.listen((d) {
      if (mounted) setState(() => _position = d);
    }));
    _subs.add(p.onDurationChanged.listen((d) {
      if (mounted && d > Duration.zero) setState(() => _duration = d);
    }));
    _subs.add(p.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() {
          _isPlaying = false;
          _position = Duration.zero;
        });
      }
      if (identical(_playing, this)) _playing = null;
    }));
    _subs.add(p.onPlayerStateChanged.listen((s) {
      if (!mounted) return;
      final playing = s == PlayerState.playing;
      if (playing != _isPlaying) setState(() => _isPlaying = playing);
    }));
    _player = p;
    return p;
  }

  Future<void> _toggle() async {
    if (_starting) return;
    final player = _ensurePlayer();
    if (_isPlaying) {
      await player.pause();
      return;
    }
    final other = _playing;
    if (other != null && !identical(other, this)) {
      await other._player?.pause();
    }
    _playing = this;
    if (_position > Duration.zero && _position < _total) {
      await player.resume();
      return;
    }
    setState(() => _starting = true);
    try {
      final url = await widget.resolveUrl();
      if (url == null || url.isEmpty) throw StateError('no url');
      await player.play(UrlSource(url));
    } catch (_) {
      widget.onLinkFailed?.call();
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text("That voice note couldn't play. Try again in a moment.")));
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _player?.dispose();
    if (identical(_playing, this)) _playing = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final totalMs = _total.inMilliseconds;
    final progress = totalMs <= 0 ? 0.0 : (_position.inMilliseconds / totalMs).clamp(0.0, 1.0);
    final shown = _isPlaying || _position > Duration.zero ? _total - _position : _total;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: _toggle,
          child: Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(color: AppColors.lime, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: _starting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.ink),
                  )
                : Icon(_isPlaying ? Icons.pause : Icons.play_arrow, color: AppColors.ink, size: 24),
          ),
        ),
        const SizedBox(width: 14),
        Flexible(child: VoiceBars(seed: widget.seed, progress: progress, count: 28)),
        const SizedBox(width: 14),
        Text(formatClock(shown), style: AppTextStyles.body()),
      ],
    );
  }
}

/// The waveform bars. Not a real waveform — heights come from [seed] so
/// the same note always looks the same. Bars up to [progress] are lime.
class VoiceBars extends StatelessWidget {
  const VoiceBars({super.key, required this.seed, this.progress = 0, this.count = 28, this.levels});

  final String seed;
  final double progress;
  final int count;

  /// Live levels (0–1) while recording; overrides [seed].
  final List<double>? levels;

  @override
  Widget build(BuildContext context) {
    final heights = levels ?? _heights(seed, count);
    final filled = (progress * heights.length).floor();
    return SizedBox(
      height: 30,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          for (var i = 0; i < heights.length; i++)
            Container(
              width: 2.5,
              height: 6 + 24 * heights[i],
              margin: const EdgeInsets.symmetric(horizontal: 1.6),
              decoration: BoxDecoration(
                color: levels != null || i < filled ? AppColors.lime : AppColors.muted.withOpacity(0.55),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
        ],
      ),
    );
  }

  static List<double> _heights(String seed, int count) {
    var h = seed.hashCode & 0x7fffffff;
    return List.generate(count, (i) {
      h = (h * 1103515245 + 12345) & 0x7fffffff;
      return ((h >> 8) % 100) / 100.0;
    });
  }
}

String formatClock(Duration d) {
  final s = d.inSeconds < 0 ? 0 : d.inSeconds;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}
