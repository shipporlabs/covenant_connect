import 'package:flutter/material.dart';
import '../config/app_config.dart';
import '../services/signed_url_cache.dart';
import 'avatar_placeholder.dart';

/// Resolves [storagePath] (inside [bucket]) to a signed URL and renders
/// it — every bucket is private, so there is never a public URL to just
/// drop into an `Image.network` (§5). Falls back to the illustrated
/// [AvatarPlaceholder] while loading, on error, or when [storagePath] is
/// null (no photo uploaded yet).
///
/// **`profiles.photo_url` is already a full URL, not a bare storage
/// path.** The v2 guide's common-writes table says the upload flow
/// "store[s] the signed link on `profiles.photo_url`", and the v3 mobile
/// API's example rows confirm it directly — every `photo_url` in
/// `GET /api/public/mobile/matches` and `.../members` is a plain
/// `"https://…"` string. Every call site in this app was passing that
/// same `Profile.photoUrl` in as [storagePath] as if it still needed
/// signing, which would have tried (and failed) to sign an already-full
/// URL as a bucket-relative path. Rather than fix each of the ~8 call
/// sites individually, this widget now detects the shape itself: a
/// value starting with `http` is rendered directly via `Image.network`,
/// and anything else is still treated as a bucket-relative path needing
/// [SignedUrlCache].
class MemberAvatar extends StatelessWidget {
  const MemberAvatar({
    super.key,
    required this.storagePath,
    this.bucket = AppConfig.bucketProfileMedia,
    this.borderRadius = 0,
    this.seed = 0,
  });

  final String? storagePath;
  final String bucket;
  final double borderRadius;
  final int seed;

  @override
  Widget build(BuildContext context) {
    final path = storagePath;
    if (path == null || path.isEmpty) {
      return AvatarPlaceholder(borderRadius: borderRadius, seed: seed);
    }

    if (path.startsWith('http://') || path.startsWith('https://')) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: Image.network(
          path,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => AvatarPlaceholder(borderRadius: borderRadius, seed: seed),
        ),
      );
    }

    return FutureBuilder<String?>(
      future: SignedUrlCache.instance.get(bucket, path),
      builder: (context, snapshot) {
        final url = snapshot.data;
        if (snapshot.connectionState != ConnectionState.done || url == null) {
          return AvatarPlaceholder(borderRadius: borderRadius, seed: seed);
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(borderRadius),
          child: Image.network(
            url,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => AvatarPlaceholder(borderRadius: borderRadius, seed: seed),
          ),
        );
      },
    );
  }
}
