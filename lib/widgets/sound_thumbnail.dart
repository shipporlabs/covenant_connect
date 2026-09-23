import 'package:flutter/material.dart';
import '../config/app_config.dart';
import 'avatar_placeholder.dart';
import 'member_avatar.dart';

/// A `sound_content` row's cover image. Real `sound_content` rows
/// usually only have `thumbnail_url` (YouTube's own thumbnail, a plain
/// network URL) — `custom_thumbnail_path` (a storage path needing a
/// signed URL, like every other image in the app) is the exception, set
/// only when the team uploaded a custom cover. `MemberAvatar` only knows
/// how to resolve a storage path, so this picks whichever the row
/// actually has: storage path first, then the plain URL, then the
/// illustrated placeholder.
class SoundThumbnail extends StatelessWidget {
  const SoundThumbnail({super.key, this.storagePath, this.url, this.borderRadius = 0, this.seed = 0});

  final String? storagePath;
  final String? url;
  final double borderRadius;
  final int seed;

  @override
  Widget build(BuildContext context) {
    if ((storagePath ?? '').isNotEmpty) {
      return MemberAvatar(
        storagePath: storagePath,
        bucket: AppConfig.bucketSoundThumbnails,
        borderRadius: borderRadius,
        seed: seed,
      );
    }
    if ((url ?? '').isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: Image.network(
          url!,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => AvatarPlaceholder(borderRadius: borderRadius, seed: seed),
        ),
      );
    }
    return AvatarPlaceholder(borderRadius: borderRadius, seed: seed);
  }
}
