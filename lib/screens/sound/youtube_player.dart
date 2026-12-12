import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../models/sound.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_dimens.dart';

/// v4.5 §2 "Playing a sound": every sound — Video, Audio and Podcast —
/// plays through YouTube's own embedded player. Its controls handle play,
/// pause, scrubbing and time; there's no queue, background play or
/// download. If YouTube says the video is unavailable we show "This can't
/// be played right now" with "Open in YouTube".
class YouTubePlayerBox extends StatefulWidget {
  const YouTubePlayerBox({super.key, required this.playback});
  final SoundPlayback playback;

  @override
  State<YouTubePlayerBox> createState() => _YouTubePlayerBoxState();
}

class _YouTubePlayerBoxState extends State<YouTubePlayerBox> {
  WebViewController? _controller;
  bool _failed = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    if (!widget.playback.playable) {
      _failed = true;
      return;
    }
    final c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..addJavaScriptChannel('CovenantPlayer', onMessageReceived: (m) {
        if (!mounted) return;
        if (m.message.startsWith('error')) {
          setState(() => _failed = true);
        } else if (m.message == 'ready') {
          setState(() => _loading = false);
        }
      })
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            final host = uri?.host ?? '';
            // Keep the embed inside; anything that would leave it (the
            // YouTube logo, "Watch on YouTube") opens the YouTube app.
            if (request.isMainFrame && (host.endsWith('youtube.com') || host.endsWith('youtu.be')) && !request.url.contains('/embed/')) {
              launchUrl(Uri.parse(request.url), mode: LaunchMode.externalApplication);
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      // A real origin, or YouTube refuses to play inside a web view.
      ..loadHtmlString(_html(widget.playback), baseUrl: 'https://covenantconnect.app');
    _controller = c;
  }

  String _html(SoundPlayback p) {
    final vars = <String, Object>{
      'playsinline': 1,
      'rel': 0,
      'modestbranding': 1,
      'origin': 'https://covenantconnect.app',
      if (p.playlistId != null) 'listType': 'playlist',
      if (p.playlistId != null) 'list': p.playlistId!,
    };
    final config = <String, Object>{
      'host': 'https://www.youtube-nocookie.com',
      'width': '100%',
      'height': '100%',
      if (p.videoId != null) 'videoId': p.videoId!,
      'playerVars': vars,
    };
    return '''<!DOCTYPE html>
<html><head><meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1">
<style>html,body{margin:0;padding:0;background:#000;height:100%;overflow:hidden}#p{position:absolute;top:0;left:0;width:100%;height:100%}</style>
</head><body><div id="p"></div>
<script>
var cfg = ${jsonEncode(config)};
cfg.events = {
  onReady: function(){ CovenantPlayer.postMessage('ready'); },
  onError: function(e){ CovenantPlayer.postMessage('error:' + e.data); }
};
function onYouTubeIframeAPIReady(){ new YT.Player('p', cfg); }
</script>
<script src="https://www.youtube.com/iframe_api" onerror="CovenantPlayer.postMessage('error:load')"></script>
</body></html>''';
  }

  @override
  Widget build(BuildContext context) {
    final watch = widget.playback.watchUrl;
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Container(
        color: Colors.black,
        child: _failed || _controller == null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppDimens.space4),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text("This can't be played right now", style: AppTextStyles.body(), textAlign: TextAlign.center),
                      if (watch != null) ...[
                        const SizedBox(height: AppDimens.space3),
                        OutlinedButton(
                          onPressed: () => launchUrl(Uri.parse(watch), mode: LaunchMode.externalApplication),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: AppColors.lime),
                            shape: const RoundedRectangleBorder(),
                          ),
                          child: Text('Open in YouTube', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                        ),
                      ],
                    ],
                  ),
                ),
              )
            : Stack(
                children: [
                  Positioned.fill(child: WebViewWidget(controller: _controller!)),
                  if (_loading) const Center(child: CircularProgressIndicator(color: AppColors.lime)),
                ],
              ),
      ),
    );
  }
}
