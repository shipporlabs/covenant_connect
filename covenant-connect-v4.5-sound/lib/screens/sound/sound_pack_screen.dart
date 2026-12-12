import 'package:flutter/material.dart';
import '../../models/sound.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/screen_kit.dart';
import 'sound_widgets.dart';
import 'youtube_player.dart';

/// A date-night pack (v4.5 §7): one sound to play together, then
/// conversation prompts one at a time.
class SoundPackScreen extends StatefulWidget {
  const SoundPackScreen({super.key, required this.pack});
  final SoundPack pack;

  @override
  State<SoundPackScreen> createState() => _SoundPackScreenState();
}

class _SoundPackScreenState extends State<SoundPackScreen> {
  final _pages = PageController();
  int _index = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int i) => _pages.animateToPage(i, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);

  @override
  Widget build(BuildContext context) {
    final p = widget.pack;
    final sound = p.sound;
    final prompts = p.prompts;
    final share = sound?.share;
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Column(
          children: [
            const TitleBar(title: 'Date-night pack'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: AppDimens.space6),
                children: [
                  if (sound != null) YouTubePlayerBox(playback: sound.playback),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space4, AppDimens.pageMargin, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.title, style: AppTextStyles.displayMedium()),
                        if (p.blurb != null) ...[
                          const SizedBox(height: AppDimens.space2),
                          Text(p.blurb!, style: AppTextStyles.body(color: AppColors.cream.withOpacity(0.8))),
                        ],
                        if (sound != null) ...[
                          const SizedBox(height: AppDimens.space3),
                          Text('Listen together: ${sound.title}', style: AppTextStyles.secondary(color: AppColors.lime)),
                        ],
                        const SizedBox(height: AppDimens.space6),
                        if (prompts.isEmpty)
                          TintNote(p.emptyPrompt ?? 'Prompts for this pack are on the way.')
                        else ...[
                          SectionLabel('Prompt ${_index + 1} of ${prompts.length}'),
                          const SizedBox(height: AppDimens.space3),
                          SizedBox(
                            height: 220,
                            child: PageView.builder(
                              controller: _pages,
                              itemCount: prompts.length,
                              onPageChanged: (i) => setState(() => _index = i),
                              itemBuilder: (_, i) => Container(
                                margin: const EdgeInsets.only(right: 4),
                                padding: const EdgeInsets.all(AppDimens.space5),
                                alignment: Alignment.centerLeft,
                                decoration: BoxDecoration(color: kTintFill, border: Border.all(color: kTintBorder)),
                                child: Text(prompts[i], style: AppTextStyles.displaySmall().copyWith(height: 1.35)),
                              ),
                            ),
                          ),
                          const SizedBox(height: AppDimens.space4),
                          Row(
                            children: [
                              Expanded(child: BigSecondaryButton(label: 'Previous', onPressed: _index == 0 ? null : () => _go(_index - 1))),
                              const SizedBox(width: AppDimens.space3),
                              Expanded(
                                child: BigPrimaryButton(
                                  label: 'Next',
                                  onPressed: _index >= prompts.length - 1 ? null : () => _go(_index + 1),
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (share != null) ...[
                          const SizedBox(height: AppDimens.space4),
                          Center(
                            child: TextButton.icon(
                              onPressed: () => shareSound(share),
                              icon: const Icon(Icons.ios_share, color: AppColors.lime, size: 18),
                              label: Text('Share this sound', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                            ),
                          ),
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
}
