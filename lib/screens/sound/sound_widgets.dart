import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../../models/sound.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/screen_kit.dart';

/// Thumbnail with a play mark; a dark box when there's no thumbnail.
class SoundThumb extends StatelessWidget {
  const SoundThumb({super.key, required this.sound, this.width = 112, this.clock = true});
  final Sound sound;
  final double width;
  final bool clock;

  @override
  Widget build(BuildContext context) {
    final url = sound.thumbnailUrl;
    final c = sound.durationClock;
    return SizedBox(
      width: width,
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Container(
              color: kFieldFill,
              child: url == null
                  ? const Icon(Icons.graphic_eq, color: AppColors.muted)
                  : Image.network(url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.graphic_eq, color: AppColors.muted)),
            ),
            const Center(child: Icon(Icons.play_circle_fill, color: Colors.white70, size: 28)),
            if (clock && c != null)
              Positioned(
                right: 4,
                bottom: 4,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  color: Colors.black.withOpacity(0.75),
                  child: Text(c, style: AppTextStyles.secondary(color: Colors.white).copyWith(fontSize: 11)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One row in a list of sounds.
class SoundTile extends StatelessWidget {
  const SoundTile({super.key, required this.sound, required this.onTap, this.trailing});
  final Sound sound;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppDimens.space2),
        child: Row(
          children: [
            SoundThumb(sound: sound),
            const SizedBox(width: AppDimens.space3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(sound.meta.toUpperCase(), style: AppTextStyles.label(color: AppColors.muted).copyWith(fontSize: 10), maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                  Text(sound.title, style: AppTextStyles.bodyBold(), maxLines: 2, overflow: TextOverflow.ellipsis),
                  if (sound.likes > 0 || sound.saved) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        if (sound.likes > 0) ...[
                          Icon(sound.liked ? Icons.favorite : Icons.favorite_border, size: 14, color: sound.liked ? AppColors.lime : AppColors.muted),
                          const SizedBox(width: 4),
                          Text('${sound.likes}', style: AppTextStyles.secondary()),
                          const SizedBox(width: AppDimens.space3),
                        ],
                        if (sound.saved) const Icon(Icons.bookmark, size: 14, color: AppColors.lime),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}

/// The week's featured sound — a big card at the top of the Library.
class FeaturedSoundCard extends StatelessWidget {
  const FeaturedSoundCard({super.key, required this.sound, required this.onTap, this.label = 'Featured this week'});
  final Sound sound;
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(color: kTintFill, border: Border.all(color: kTintBorder)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LayoutBuilder(builder: (context, c) => SoundThumb(sound: sound, width: c.maxWidth)),
            Padding(
              padding: const EdgeInsets.all(AppDimens.space4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label.toUpperCase(), style: AppTextStyles.label(color: AppColors.lime)),
                  const SizedBox(height: AppDimens.space2),
                  Text(sound.title, style: AppTextStyles.displaySmall()),
                  if (sound.description != null) ...[
                    const SizedBox(height: AppDimens.space2),
                    Text(sound.description!, style: AppTextStyles.secondary(color: AppColors.cream.withOpacity(0.75)), maxLines: 3, overflow: TextOverflow.ellipsis),
                  ],
                  const SizedBox(height: AppDimens.space3),
                  Row(
                    children: [
                      const Icon(Icons.play_arrow, color: AppColors.lime, size: 20),
                      const SizedBox(width: 4),
                      Text(sound.ctaLabel ?? 'Play', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                      const Spacer(),
                      Flexible(child: Text(sound.meta, style: AppTextStyles.secondary(), overflow: TextOverflow.ellipsis)),
                    ],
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

/// §9 — native share sheet with the server's text and link.
Future<void> shareSound(SoundShare share) => Share.share(share.message, subject: share.title);

void soundSnack(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Name field dialog for create / rename playlist (1–[max] characters).
Future<String?> askPlaylistName(BuildContext context, {String? initial, required int max, required String title}) {
  final controller = TextEditingController(text: initial ?? '');
  return showDialog<String>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (dialog, setDialog) {
        final name = controller.text.trim();
        return AlertDialog(
          backgroundColor: const Color(0xFF0E100B),
          shape: const RoundedRectangleBorder(),
          title: Text(title, style: AppTextStyles.heading()),
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLength: max,
            textCapitalization: TextCapitalization.sentences,
            style: AppTextStyles.body(),
            onChanged: (_) => setDialog(() {}),
            decoration: InputDecoration(
              hintText: 'Playlist name',
              hintStyle: AppTextStyles.body(color: AppColors.muted),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog), child: Text('Cancel', style: AppTextStyles.body(color: AppColors.muted))),
            TextButton(
              onPressed: name.isEmpty ? null : () => Navigator.pop(dialog, name),
              child: Text('Save', style: AppTextStyles.bodyBold(color: name.isEmpty ? AppColors.muted : AppColors.lime)),
            ),
          ],
        );
      },
    ),
  );
}
