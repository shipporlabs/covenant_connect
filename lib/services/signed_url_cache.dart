import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/app_config.dart';

/// Every storage bucket is private (§5 of the integration guide) — there
/// are no public image URLs. This wraps `createSignedUrl` with a small
/// in-memory cache so the same widget rebuilding, or the same photo
/// appearing on two screens, doesn't re-request a signed URL every time.
///
/// The cache is intentionally process-lifetime only (no disk persistence)
/// since a signed URL is a bearer credential for that file.
class SignedUrlCache {
  SignedUrlCache._();
  static final SignedUrlCache instance = SignedUrlCache._();

  final Map<String, _CachedUrl> _cache = {};

  SupabaseClient get _client => Supabase.instance.client;

  /// Returns a signed URL for [path] inside [bucket], reusing a cached one
  /// if it hasn't expired yet (with a 60s safety margin).
  Future<String?> get(String bucket, String path) async {
    final cacheKey = '$bucket/$path';
    final cached = _cache[cacheKey];
    if (cached != null && cached.expiresAt.isAfter(DateTime.now().add(const Duration(seconds: 60)))) {
      return cached.url;
    }

    try {
      final url = await _client.storage.from(bucket).createSignedUrl(
            path,
            AppConfig.signedUrlLifetimeSeconds,
          );
      _cache[cacheKey] = _CachedUrl(
        url: url,
        expiresAt: DateTime.now().add(Duration(seconds: AppConfig.signedUrlLifetimeSeconds)),
      );
      return url;
    } on StorageException {
      // File missing, path outside the member's own folder, or policy
      // rejected the request — the caller should fall back to a
      // placeholder rather than crash.
      return null;
    }
  }

  void invalidate(String bucket, String path) => _cache.remove('$bucket/$path');

  void clear() => _cache.clear();
}

class _CachedUrl {
  _CachedUrl({required this.url, required this.expiresAt});
  final String url;
  final DateTime expiresAt;
}
