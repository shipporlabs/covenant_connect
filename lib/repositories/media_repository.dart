import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/app_config.dart';
import '../services/signed_url_cache.dart';

class GalleryPhoto {
  GalleryPhoto({required this.id, required this.storagePath, this.caption, this.sortOrder = 0});

  final String id;
  final String storagePath;
  final String? caption;
  final int sortOrder;

  factory GalleryPhoto.fromMap(Map<String, dynamic> map) => GalleryPhoto(
        id: map['id'].toString(),
        storagePath: map['storage_path'] as String,
        caption: map['caption'] as String?,
        sortOrder: map['sort_order'] as int? ?? 0,
      );

  Future<String?> signedUrl() => SignedUrlCache.instance.get(AppConfig.bucketProfileMedia, storagePath);
}

class MediaRepository {
  SupabaseClient get _client => Supabase.instance.client;

  /// `profile_media_for(profile_id)` — tier-filtered gallery for another
  /// member. If they have gallery photos but no main picture, the
  /// backend already fills that in — don't replicate the logic (§5).
  Future<List<GalleryPhoto>> profileMediaFor(String profileId) async {
    final result = await _client.rpc('profile_media_for', params: {'profile_id': profileId});
    final rows = (result as List).cast<Map<String, dynamic>>();
    return rows.map(GalleryPhoto.fromMap).toList()..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  }

  /// Own gallery — the member reads/writes only their own `profile_media`
  /// rows directly (§3), no controlled function needed.
  Future<List<GalleryPhoto>> myMedia() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw StateError('No signed-in user.');
    final rows = await _client.from('profile_media').select().eq('user_id', userId).order('sort_order');
    return (rows as List).cast<Map<String, dynamic>>().map(GalleryPhoto.fromMap).toList();
  }

  /// `media_upload_usage()` / `media_tier_limits(tier)` — check before
  /// showing the picker so the member isn't surprised by a rejected
  /// upload after already choosing a photo.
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
