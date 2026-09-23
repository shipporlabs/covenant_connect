import 'package:flutter/material.dart';
import 'avatar_placeholder.dart';
import 'member_avatar.dart';

/// A row's cover image when the exact shape (storage path vs. plain
/// URL) isn't confirmed by the guide. Several v2 tables (`spark_services
/// .image_url`, `vendors.logo_url`) name the column `..._url` while
/// still living under a **private** storage bucket per §10 — meaning the
/// stored value could be either a plain external URL a vendor pasted in,
/// or a storage path that needs a signed link like every other image in
/// this app. This widget tries [storagePath] via [MemberAvatar] (signed
/// URL) when given, otherwise falls back to [url] as a direct
/// `Image.network`, otherwise a placeholder — mirroring the same
/// storage-path-OR-live-url pattern `SoundThumbnail` uses for
/// `sound_content.thumbnail_url`.
class RemoteImage extends StatelessWidget {
  const RemoteImage({super.key, this.storagePath, this.url, required this.bucket, this.borderRadius = 0, this.seed = 0});

  final String? storagePath;
  final String? url;
  final String bucket;
  final double borderRadius;
  final int seed;

  @override
  Widget build(BuildContext context) {
    if ((storagePath ?? '').isNotEmpty) {
      return MemberAvatar(storagePath: storagePath, bucket: bucket, borderRadius: borderRadius, seed: seed);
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
