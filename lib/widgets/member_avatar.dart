import 'package:flutter/material.dart';
import '../config/app_config.dart';
import '../services/signed_url_cache.dart';
import 'avatar_placeholder.dart';

/// Resolves [storagePath] (inside [bucket]) to a signed URL and renders
/// it — every bucket is private, so there is never a public URL to just
/// drop into an `Image.network` (§5). Falls back to the illustrated
/// [AvatarPlaceholder] while loading, on error, or when [storagePath] is
/// null (no photo uploaded yet).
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
