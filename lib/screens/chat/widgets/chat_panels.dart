import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../../models/chat_media.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_dimens.dart';
import '../../../theme/app_text_styles.dart';

const _panelFill = Color(0xFF0D0F0A);

BoxDecoration _panelDecoration({Color? topColor}) => BoxDecoration(
      color: _panelFill,
      border: Border(top: BorderSide(color: topColor ?? AppColors.cardBorderDark)),
    );

/// Screens 22–23 — conversation starters above the message box. A tap
/// only fills the box; nothing is sent until the member taps send.
class StartersPanel extends StatelessWidget {
  const StartersPanel({super.key, required this.starters, required this.selected, required this.onTap});

  final List<String> starters;
  final String? selected;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: _panelDecoration(),
      padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space4, AppDimens.pageMargin, AppDimens.space3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome, size: 16, color: AppColors.lime),
              const SizedBox(width: 8),
              Text('CONVERSATION STARTERS', style: AppTextStyles.label(color: AppColors.lime)),
              const Spacer(),
              Flexible(
                child: Text(
                  'Tap one to drop it into your message.',
                  style: AppTextStyles.secondary(),
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDimens.space3),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 230),
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in starters)
                    GestureDetector(
                      onTap: () => onTap(s),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(40),
                          border: Border.all(
                            color: s == selected ? AppColors.lime : AppColors.cream.withOpacity(0.25),
                          ),
                        ),
                        child: Text(
                          s,
                          style: AppTextStyles.body(color: s == selected ? AppColors.lime : AppColors.cream),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Screen 25 — the app's own emoji picker. Emoji go into the message
/// text; every plan can send them with no limit.
class EmojiPanel extends StatelessWidget {
  const EmojiPanel({super.key, required this.onPick});

  final ValueChanged<String> onPick;

  static const emoji = [
    '😊', '😂', '🥰', '🙏', '🙌', '❤️', '🎉', '👏', //
    '😇', '🤗', '😅', '🥹', '✨', '🔥', '🌸', '☕', //
    '🎶', '📖', '🕊️', '💐', '👍', '😢', '🤍', '💛',
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: _panelDecoration(),
      padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space4, AppDimens.pageMargin, AppDimens.space3),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text('EMOJI', style: AppTextStyles.label(color: AppColors.lime)),
              const Spacer(),
              Text('Tap to add to your message', style: AppTextStyles.secondary()),
            ],
          ),
          const SizedBox(height: AppDimens.space3),
          GridView.count(
            crossAxisCount: 8,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            children: [
              for (final e in emoji)
                GestureDetector(
                  onTap: () => onPick(e),
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.cream.withOpacity(0.05),
                      border: Border.all(color: AppColors.cream.withOpacity(0.08)),
                    ),
                    child: Text(e, style: const TextStyle(fontSize: 22)),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A photo picked for sending, already shrunk on the phone.
class PickedChatPhoto {
  const PickedChatPhoto({required this.bytes, required this.name, required this.ext, required this.contentType});
  final Uint8List bytes;
  final String name;
  final String ext;
  final String contentType;
}

/// Screen 26 — preview before sending. The message box above is the
/// optional caption; the send arrow sends the photo.
class PhotoPreviewPanel extends StatelessWidget {
  const PhotoPreviewPanel({
    super.key,
    required this.photo,
    required this.partnerFirstName,
    required this.chatMedia,
    required this.onClose,
    this.progress,
  });

  final PickedChatPhoto photo;
  final String partnerFirstName;
  final ChatMedia? chatMedia;
  final VoidCallback onClose;

  /// 0–1 while uploading.
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final media = chatMedia;
    final maxMb = ((media?.maxFileBytes ?? 10485760) / (1024 * 1024)).round();
    final fraction = media?.storageFraction;
    return Container(
      width: double.infinity,
      decoration: _panelDecoration(),
      padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space3, AppDimens.pageMargin, AppDimens.space3),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('SEND A PHOTO', style: AppTextStyles.label(color: AppColors.lime)),
              const Spacer(),
              GestureDetector(
                onTap: progress == null ? onClose : null,
                child: Container(
                  width: 40,
                  height: 36,
                  decoration: BoxDecoration(border: Border.all(color: AppColors.cream.withOpacity(0.35))),
                  child: const Icon(Icons.close, color: AppColors.cream, size: 20),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDimens.space3),
          Container(
            width: double.infinity,
            height: 220,
            color: const Color(0xFF232612),
            child: Image.memory(photo.bytes, fit: BoxFit.contain, gaplessPlayback: true),
          ),
          const SizedBox(height: AppDimens.space3),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${photo.name} · ${formatBytes(photo.bytes.length)}',
                  style: AppTextStyles.body(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (media?.usesLabel != null) Text(media!.usesLabel!, style: AppTextStyles.secondary()),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'JPG, PNG or WebP, up to $maxMb MB. Only you and $partnerFirstName can see it.',
            style: AppTextStyles.secondary(),
          ),
          if (progress != null) ...[
            const SizedBox(height: AppDimens.space2),
            LinearProgressIndicator(
              value: progress,
              minHeight: 4,
              color: AppColors.lime,
              backgroundColor: AppColors.cream.withOpacity(0.1),
            ),
            const SizedBox(height: 4),
            Text('Sending… ${(progress! * 100).round()}%', style: AppTextStyles.secondary()),
          ] else if (fraction != null) ...[
            const SizedBox(height: AppDimens.space2),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: fraction,
                minHeight: 6,
                color: AppColors.lime,
                backgroundColor: AppColors.cream.withOpacity(0.1),
              ),
            ),
            const SizedBox(height: 6),
            Text(media!.storageLabel!, style: AppTextStyles.secondary()),
          ],
        ],
      ),
    );
  }
}

/// Screen 28 — today's (or this month's) photos and voice notes are used
/// up. Text and emoji still send. The upgrade button opens the plans
/// screen and is hidden on Platinum.
class MediaLimitPanel extends StatelessWidget {
  const MediaLimitPanel({super.key, required this.media, required this.onSeePlans});

  final ChatMedia media;
  final VoidCallback onSeePlans;

  String? get _higherPlans {
    if (media.blockedReason != null && media.blockedReason != 'daily') return null;
    // Only a hint; the real numbers come from the server on each plan.
    const all = {'silver': 'Silver 6', 'gold': 'Gold 10', 'platinum': 'Platinum 20'};
    const order = ['free', 'silver', 'gold', 'platinum'];
    final idx = order.indexOf(media.tier.toLowerCase());
    final higher = order.skip(idx < 0 ? 1 : idx + 1).map((t) => all[t]).whereType<String>().toList();
    if (higher.isEmpty) return null;
    return '${higher.join(' · ')} a day';
  }

  @override
  Widget build(BuildContext context) {
    final hint = _higherPlans;
    return Container(
      width: double.infinity,
      decoration: _panelDecoration(topColor: AppColors.lime),
      padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space4, AppDimens.pageMargin, AppDimens.space4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.lock_outline, color: AppColors.lime, size: 24),
              const SizedBox(width: AppDimens.space3),
              Expanded(child: Text(media.limitTitle, style: AppTextStyles.headingSmall())),
            ],
          ),
          const SizedBox(height: AppDimens.space2),
          Text(media.limitBody, style: AppTextStyles.secondary(color: AppColors.cream.withOpacity(0.8))),
          if (!media.isPlatinum) ...[
            const SizedBox(height: AppDimens.space4),
            Row(
              children: [
                GestureDetector(
                  onTap: onSeePlans,
                  child: Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: AppColors.lime, borderRadius: BorderRadius.circular(30)),
                    child: Text('SEE PLANS WITH MORE', style: AppTextStyles.label(color: AppColors.ink)),
                  ),
                ),
                if (hint != null) ...[
                  const SizedBox(width: AppDimens.space3),
                  Expanded(child: Text(hint, style: AppTextStyles.secondary())),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}
