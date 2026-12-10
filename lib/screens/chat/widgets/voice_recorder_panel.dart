import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_dimens.dart';
import '../../../theme/app_text_styles.dart';
import 'voice_note_player.dart';

/// A recorded voice note, ready to upload as `.m4a` / `audio/mp4`.
class RecordedVoiceNote {
  const RecordedVoiceNote(this.bytes, this.seconds);
  final Uint8List bytes;
  final int seconds;
}

/// Screen 27 — recording a voice note. Starts recording as soon as it
/// opens (AAC in .m4a, mono, 64 kbps per v3.8 §4.2) and stops by itself
/// at [maxSeconds], sending what was recorded. Tap the bin or slide the
/// panel sideways to cancel.
class VoiceRecorderPanel extends StatefulWidget {
  const VoiceRecorderPanel({
    super.key,
    required this.onSend,
    required this.onCancel,
    this.maxSeconds = 60,
  });

  final ValueChanged<RecordedVoiceNote> onSend;
  final VoidCallback onCancel;
  final int maxSeconds;

  @override
  State<VoiceRecorderPanel> createState() => _VoiceRecorderPanelState();
}

class _VoiceRecorderPanelState extends State<VoiceRecorderPanel> {
  final _recorder = AudioRecorder();
  StreamSubscription<Amplitude>? _ampSub;
  Timer? _ticker;
  final _stopwatch = Stopwatch();
  final List<double> _levels = List.filled(30, 0.08, growable: true);
  bool _recording = false;
  bool _finishing = false;
  double _drag = 0;

  int get _limit => widget.maxSeconds.clamp(1, 60);

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      if (!await _recorder.hasPermission()) {
        _fail('Allow microphone access in Settings to record voice notes.');
        return;
      }
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000, sampleRate: 44100, numChannels: 1),
        path: path,
      );
      _stopwatch.start();
      _ampSub = _recorder.onAmplitudeChanged(const Duration(milliseconds: 120)).listen((a) {
        // dBFS (-160..0) → 0..1, ignoring the quiet floor.
        final level = ((a.current + 50) / 50).clamp(0.05, 1.0);
        if (!mounted) return;
        setState(() {
          _levels.removeAt(0);
          _levels.add(level.toDouble());
        });
      });
      _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (!mounted) return;
        if (_stopwatch.elapsed.inSeconds >= _limit) {
          _stopAndSend();
        } else {
          setState(() {});
        }
      });
      if (mounted) setState(() => _recording = true);
    } catch (_) {
      _fail("Couldn't start recording. Check microphone access and try again.");
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
    widget.onCancel();
  }

  Future<void> _stopAndSend() async {
    if (_finishing || !_recording) return;
    _finishing = true;
    _ticker?.cancel();
    _stopwatch.stop();
    try {
      final path = await _recorder.stop();
      final seconds = _stopwatch.elapsed.inMilliseconds / 1000;
      if (path == null || seconds < 1) {
        _fail('Hold on a little longer — that voice note was too short.');
        return;
      }
      final file = File(path);
      final bytes = await file.readAsBytes();
      unawaited(file.delete().catchError((_) => file));
      widget.onSend(RecordedVoiceNote(bytes, seconds.round().clamp(1, _limit)));
    } catch (_) {
      _fail("That recording couldn't be saved. Please try again.");
    }
  }

  Future<void> _cancel() async {
    if (_finishing) return;
    _finishing = true;
    _ticker?.cancel();
    try {
      await _recorder.cancel();
    } catch (_) {}
    widget.onCancel();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _ampSub?.cancel();
    _recorder.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final elapsed = _stopwatch.elapsed;
    return GestureDetector(
      onHorizontalDragUpdate: (d) => setState(() => _drag += d.delta.dx),
      onHorizontalDragEnd: (_) {
        if (_drag.abs() > 90) {
          _cancel();
        } else {
          setState(() => _drag = 0);
        }
      },
      child: Transform.translate(
        offset: Offset(_drag, 0),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space4, AppDimens.pageMargin, AppDimens.space3),
          decoration: BoxDecoration(
            color: const Color(0xFF0D0F0A),
            border: Border(top: BorderSide(color: AppColors.cardBorderDark)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('RECORDING VOICE NOTE', style: AppTextStyles.label(color: AppColors.lime)),
                  const Spacer(),
                  Text('Up to $_limit seconds', style: AppTextStyles.secondary()),
                ],
              ),
              const SizedBox(height: AppDimens.space4),
              Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: _recording ? const Color(0xFFE8806E) : AppColors.muted,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Text(formatClock(elapsed), style: AppTextStyles.heading()),
                  const SizedBox(width: 10),
                  Text('/ ${formatClock(Duration(seconds: _limit))}', style: AppTextStyles.secondary()),
                  const SizedBox(width: AppDimens.space4),
                  Expanded(
                    child: ClipRect(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: VoiceBars(seed: 'rec', levels: List.of(_levels)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppDimens.space4),
              Row(
                children: [
                  GestureDetector(
                    onTap: _cancel,
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(border: Border.all(color: AppColors.cream.withOpacity(0.35))),
                      child: const Icon(Icons.delete_outline, color: AppColors.cream),
                    ),
                  ),
                  const SizedBox(width: AppDimens.space3),
                  Expanded(
                    child: Text('Slide away or tap the bin to cancel', style: AppTextStyles.secondary()),
                  ),
                  GestureDetector(
                    onTap: _recording ? _stopAndSend : null,
                    child: Container(
                      height: 48,
                      padding: const EdgeInsets.symmetric(horizontal: 26),
                      alignment: Alignment.center,
                      color: _recording ? AppColors.lime : AppColors.lime.withOpacity(0.4),
                      child: _finishing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.ink),
                            )
                          : Text('STOP & SEND', style: AppTextStyles.label(color: AppColors.ink)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
