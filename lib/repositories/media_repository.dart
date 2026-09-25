import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/app_config.dart';
import '../services/signed_url_cache.dart';
import 'profile_repository.dart';

/// `profile_media` row (v2 guide §13 "Member identity"). Real columns:
/// `id`, `profile_id`, `kind` ('photo'/'video'), `url`, `storage_path`,
/// `caption`, `sort_order`, `duration_seconds`, `bytes`, `created_at`,
/// `updated_at`.
class GalleryPhoto {
  GalleryPhoto({
    required this.id,
    required this.storagePath,
    this.kind = 'photo',
    this.caption,
    this.sortOrder = 0,
    this.durationSeconds,
  });

  final String id;
  final String storagePath;
  final String kind;
  final String? caption;
  final int sortOrder;
  final int? durationSeconds;

  bool get isVideo => kind == 'video';

  factory GalleryPhoto.fromMap(Map<String, dynamic> map) => GalleryPhoto(
        id: map['id'].toString(),
        storagePath: (map['storage_path'] ?? map['url'] ?? '') as String,
        kind: map['kind'] as String? ?? 'photo',
        caption: map['caption'] as String?,
        sortOrder: map['sort_order'] as int? ?? 0,
        durationSeconds: map['duration_seconds'] as int?,
      );

  Future<String?> signedUrl() => SignedUrlCache.instance.get(AppConfig.bucketProfileMedia, storagePath);
}

class MediaRepository {
  MediaRepository({ProfileRepository? profileRepository}) : _profileRepository = profileRepository ?? ProfileRepository();

  final ProfileRepository _profileRepository;

  SupabaseClient get _client => Supabase.instance.client;

  /// `profile_media_for(_profile_id)` — tier-filtered gallery for another
  /// member. If they have gallery photos but no main picture, the
  /// backend already fills that in — don't replicate the logic (§5).
  ///
  /// **Param name fix (v3.1 mobile API guide):** the real function takes
  /// `_profile_id` (leading underscore) — the unprefixed name is what
  /// produced "Could not find the function public.profile_media_for
  /// (profile_id)". Prefer `ProfileRepository.fetchMobileProfile` for the
  /// member profile screen, which returns `media` directly; this stays
  /// for any other caller that only needs the gallery.
  Future<List<GalleryPhoto>> profileMediaFor(String profileId) async {
    final result = await _client.rpc('profile_media_for', params: {'_profile_id': profileId});
    final rows = (result as List).cast<Map<String, dynamic>>();
    return rows.map(GalleryPhoto.fromMap).toList()..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  }

  /// Own gallery — `profile_media` keys on `profile_id` (the member's
  /// `profiles.id`), **not** the auth `user_id` — the v2 guide's identity
  /// map (§2) is explicit about this, and it was the one column this app
  /// had wrong before v2 (row-level security still protected the data,
  /// but the query itself matched nothing). Access rule in force:
  /// "Members manage own media (all)".
  Future<List<GalleryPhoto>> myMedia() async {
    final myProfileId = (await _profileRepository.myProfile()).id;
    final rows = await _client.from('profile_media').select().eq('profile_id', myProfileId).order('sort_order');
    return (rows as List).cast<Map<String, dynamic>>().map(GalleryPhoto.fromMap).toList();
  }

  /// `media_upload_usage()` / `media_tier_limits(tier)` — **not** in the
  /// v2 guide's confirmed function list (§3/§4 only cover the reads and
  /// writes actually needed). Kept as a best-effort call since §4 isn't
  /// claimed to be exhaustive, but treat a "function does not exist"
  /// error here as confirmation it should be removed rather than a bug
  /// to work around.
  Future<Map<String, dynamic>> myUploadUsage() async {
    final result = await _client.rpc('media_upload_usage');
    return Map<String, dynamic>.from(result as Map);
  }

  Future<Map<String, dynamic>> tierLimits(String tier) async {
    final result = await _client.rpc('media_tier_limits', params: {'tier': tier});
    return Map<String, dynamic>.from(result as Map);
  }

  /// Uploads bytes into the member's own folder inside [bucket] — storage
  /// policies reject anything outside `<user_id>/...`, so the path is
  /// built here rather than left to the caller (§5).
  Future<String> uploadToOwnFolder({
    required String bucket,
    required String fileName,
    required Uint8List bytes,
    String? contentType,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw StateError('No signed-in user.');
    final path = '$userId/$fileName';
    await _client.storage.from(bucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType, upsert: true),
        );
    return path;
  }
}
