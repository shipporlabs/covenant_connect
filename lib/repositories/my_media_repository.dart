import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../services/public_api_client.dart';
import 'media_repository.dart';
import 'profile_repository.dart';
import 'settings_repository.dart';

/// One of the signed-in member's own photos or their intro video.
class MyMediaItem {
  const MyMediaItem({
    required this.id,
    required this.kind,
    required this.source,
    this.isMain = false,
    this.status,
    this.sortOrder = 0,
    this.durationSeconds,
  });

  final String id;

  /// `photo` or `video`.
  final String kind;

  /// A ready URL or a `profile-media` storage path — `MemberAvatar`
  /// handles either.
  final String source;
  final bool isMain;

  /// Review state if the server sends one (`pending`, `approved`, …).
  final String? status;
  final int sortOrder;
  final int? durationSeconds;

  bool get isVideo => kind == 'video';

  /// "New main photos are reviewed first" (screen 72) — any of the
  /// usual "not yet approved" spellings counts.
  bool get pendingReview {
    final s = (status ?? '').toLowerCase();
    return s == 'pending' || s == 'pending_review' || s == 'in_review' || s == 'review' || s == 'submitted';
  }

  factory MyMediaItem.fromMap(Map<String, dynamic> map, {String? mainId, String? mainUrl}) {
    final id = (map['id'] ?? '').toString();
    final source = (map['url'] ?? map['signed_url'] ?? map['storage_path'] ?? '').toString();
    final status = map['status'] ?? map['review_status'] ?? map['moderation_status'];
    return MyMediaItem(
      id: id,
      kind: (map['kind'] ?? 'photo').toString(),
      source: source,
      isMain: map['is_main'] == true ||
          (mainId != null && mainId == id) ||
          (mainUrl != null && mainUrl.isNotEmpty && (map['url'] == mainUrl || map['storage_path'] == mainUrl)),
      status: status?.toString(),
      sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
      durationSeconds: (map['duration_seconds'] as num?)?.toInt(),
    );
  }
}

/// The member's own gallery, main photo first.
class MyMedia {
  const MyMedia({this.photos = const [], this.video, this.mainPhotoUrl, this.maxPhotos = 6});

  /// Main photo first, then gallery by `sort_order`.
  final List<MyMediaItem> photos;
  final MyMediaItem? video;

  /// `profiles.photo_url` — shown in the main slot when no gallery item
  /// is flagged as main (older accounts set the main photo directly).
  final String? mainPhotoUrl;
  final int maxPhotos;

  int get remaining => (maxPhotos - photos.length).clamp(0, maxPhotos);
}

/// Thrown when a picked file breaks a limit from screens 72–73.
class MediaLimitException implements Exception {
  MediaLimitException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Own photos & intro video — screens 72–75, backed by the confirmed
/// `GET/POST /settings/media` section (v3.2 guide: "`upload_url` → PUT to
/// Supabase storage → `add`/`set_main`/`delete`").
///
/// **Field names inside those actions aren't pinned down by any guide
/// we have.** The request bodies below use the obvious names
/// (`kind`, `file_name`, `content_type`, `size_bytes`, `storage_path`,
/// `id`) and every response is read defensively (`upload_url` or
/// `signed_url`, `storage_path` or `path`, `media`/`items`/`photos`).
/// If the server rejects a body with `400 Invalid fields`, the error's
/// own message is shown; adjust the names here once confirmed.
class MyMediaRepository {
  MyMediaRepository({SettingsRepository? settings, MediaRepository? media, ProfileRepository? profile})
      : _settings = settings ?? SettingsRepository(),
        _media = media ?? MediaRepository(),
        _profile = profile ?? ProfileRepository();

  final SettingsRepository _settings;
  final MediaRepository _media;
  final ProfileRepository _profile;

  static const int maxPhotos = 6;
  static const int maxPhotoBytes = 5 * 1024 * 1024;
  static const int maxVideoBytes = 50 * 1024 * 1024;
  static const Duration maxVideoLength = Duration(seconds: 60);

  Future<MyMedia> fetch() async {
    try {
      final r = await _settings.getSection('media');
      return _parse(r);
    } on PublicEndpointNotExposedException {
      // Fall back to the member's own `profile_media` rows (RLS: "Members
      // manage own media") plus `profiles.photo_url`.
      final rows = await _media.myMedia();
      final me = await _profile.myProfile();
      return _sort(
        rows
            .map((g) => MyMediaItem(
                  id: g.id,
                  kind: g.kind,
                  source: g.storagePath,
                  sortOrder: g.sortOrder,
                  durationSeconds: g.durationSeconds,
                  isMain: (me.photoUrl ?? '').isNotEmpty && g.storagePath == me.photoUrl,
                ))
            .toList(),
        mainPhotoUrl: me.photoUrl,
        limit: maxPhotos,
      );
    }
  }

  MyMedia _parse(Map<String, dynamic> r) {
    final raw = r['media'] ?? r['items'] ?? r['photos'] ?? const [];
    final mainId = r['main_id']?.toString();
    final profile = r['profile'] is Map ? r['profile'] as Map : const {};
    final mainUrl = (r['main_photo_url'] ?? r['photo_url'] ?? profile['photo_url'])?.toString();
    final items = raw is List
        ? raw.whereType<Map>().map((m) => MyMediaItem.fromMap(Map<String, dynamic>.from(m), mainId: mainId, mainUrl: mainUrl)).toList()
        : <MyMediaItem>[];
    if (r['video'] is Map) {
      items.add(MyMediaItem.fromMap(Map<String, dynamic>.from(r['video'] as Map)..putIfAbsent('kind', () => 'video')));
    }
    final limits = r['limits'] is Map ? r['limits'] as Map : const {};
    final limit = (limits['photos'] ?? limits['max_photos'] ?? r['max_photos']) as num?;
    return _sort(items, mainPhotoUrl: mainUrl, limit: limit?.toInt() ?? maxPhotos);
  }

  MyMedia _sort(List<MyMediaItem> items, {String? mainPhotoUrl, required int limit}) {
    final photos = items.where((i) => !i.isVideo).toList()
      ..sort((a, b) {
        if (a.isMain != b.isMain) return a.isMain ? -1 : 1;
        return a.sortOrder.compareTo(b.sortOrder);
      });
    final videos = items.where((i) => i.isVideo).toList();
    return MyMedia(
      photos: photos,
      video: videos.isEmpty ? null : videos.first,
      mainPhotoUrl: mainPhotoUrl,
      maxPhotos: limit,
    );
  }

  /// Uploads [bytes] and adds it to the member's media. Calls
  /// [onProgress] with 0–1 while the file is sent. When [setMain] is
  /// true the new photo becomes the main photo (it is reviewed before
  /// other members see it).
  Future<void> upload({
    required Uint8List bytes,
    required String fileName,
    required String contentType,
    String kind = 'photo',
    bool setMain = false,
    void Function(double progress)? onProgress,
  }) async {
    final limit = kind == 'video' ? maxVideoBytes : maxPhotoBytes;
    if (bytes.length > limit) {
      throw MediaLimitException(kind == 'video' ? 'Intro videos can be up to 50 MB.' : 'Photos can be up to 5 MB each.');
    }

    final ticket = await _settings.postSection('media', {
      'action': 'upload_url',
      'kind': kind,
      'file_name': fileName,
      'content_type': contentType,
      'size_bytes': bytes.length,
    });
    final uploadUrl = (ticket['upload_url'] ?? ticket['signed_url'] ?? ticket['url'])?.toString();
    final storagePath = (ticket['storage_path'] ?? ticket['path'])?.toString();
    if (uploadUrl == null || uploadUrl.isEmpty || storagePath == null || storagePath.isEmpty) {
      throw StateError("The server didn't return an upload link. Please try again.");
    }

    await _put(Uri.parse(uploadUrl), bytes, contentType, onProgress);

    final added = await _settings.postSection('media', {
      'action': 'add',
      'kind': kind,
      'storage_path': storagePath,
      'size_bytes': bytes.length,
      if (setMain) 'set_main': true,
    });

    if (setMain && kind == 'photo') {
      final item = added['media'] ?? added['item'] ?? added;
      final id = item is Map ? item['id']?.toString() : null;
      final alreadyMain = item is Map && item['is_main'] == true;
      if (id != null && id.isNotEmpty && !alreadyMain) await setMainPhoto(id);
    }
  }

  Future<void> setMainPhoto(String id) => _settings.postSection('media', {'action': 'set_main', 'id': id});

  Future<void> delete(String id) => _settings.postSection('media', {'action': 'delete', 'id': id});

  /// PUT to the signed storage URL in chunks so the UI can show a
  /// percentage. The percentage tracks bytes handed to the connection,
  /// which is close to, but slightly ahead of, bytes on the wire.
  Future<void> _put(Uri uri, Uint8List bytes, String contentType, void Function(double)? onProgress) async {
    final request = http.StreamedRequest('PUT', uri)
      ..headers['Content-Type'] = contentType
      ..headers['x-upsert'] = 'true'
      ..contentLength = bytes.length;
    final responseFuture = request.send();
    const chunk = 64 * 1024;
    for (var offset = 0; offset < bytes.length; offset += chunk) {
      final end = (offset + chunk < bytes.length) ? offset + chunk : bytes.length;
      request.sink.add(bytes.sublist(offset, end));
      onProgress?.call(end / bytes.length * 0.95);
      await Future<void>.delayed(Duration.zero);
    }
    request.sink.close();
    final response = await responseFuture;
    final body = await response.stream.bytesToString();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw PublicApiException(response.statusCode, body, message: 'Upload failed (${response.statusCode}). Please try again.');
    }
    onProgress?.call(1);
  }
}
