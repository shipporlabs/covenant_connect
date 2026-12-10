import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/love_story.dart';
import '../services/public_api_client.dart';
import '../services/signed_upload.dart';
import 'profile_repository.dart';

/// Love Stories (v2 guide §13 "Community" section, `love_stories`
/// table). There is **no separate submissions table** — access rules
/// confirm members insert straight into `love_stories` itself
/// ("Members submit stories (insert)"), which moderators then review
/// (`moderation_note`/`reviewed_at`/`reviewed_by`). This replaces an
/// earlier guess at a `love_story_submissions` staging table that
/// doesn't exist.
class LoveStoriesRepository {
  LoveStoriesRepository({ProfileRepository? profileRepository, PublicApiClient? apiClient})
      : _profileRepository = profileRepository ?? ProfileRepository(),
        _api = apiClient ?? PublicApiClient();

  final ProfileRepository _profileRepository;
  final PublicApiClient _api;

  SupabaseClient get _client => Supabase.instance.client;

  /// Only `status = 'published'` stories are meant for this public feed
  /// — moderators can also read pending/rejected ones, but the app
  /// doesn't need those here.
  Future<List<LoveStory>> fetchAll() async {
    // v3.3: `GET /stories` returns published stories with ready-to-use
    // media URLs. Fall back to the table read if the endpoint isn't there.
    try {
      final r = await _api.get('/api/public/mobile/stories');
      final raw = r['stories'];
      if (raw is List) {
        return raw.whereType<Map>().map((m) => LoveStory.fromMap(Map<String, dynamic>.from(m))).toList();
      }
    } catch (_) {}
    final rows = await _client.from('love_stories').select().eq('status', 'published').order('created_at', ascending: false);
    return (rows as List).cast<Map<String, dynamic>>().map(LoveStory.fromMap).toList();
  }

  /// Inserts directly into `love_stories`. `status` defaults to
  /// `'published'` in the real schema, but a member-submitted story is
  /// inserted here as `'pending'` so it doesn't appear publicly before a
  /// moderator reviews it — the access rules don't force this (there's
  /// no check constraint), it's just the considerate reading of "members
  /// submit stories" alongside a moderation workflow that clearly
  /// exists (`moderation_note`, `reviewed_at`, `reviewed_by`).
  Future<void> submitStory({required String coupleNames, required String story}) async {
    final myProfileId = (await _profileRepository.myProfile()).id;
    await _client.from('love_stories').insert({
      'submitted_by': myProfileId,
      'couple': coupleNames,
      'title': coupleNames,
      'body': story,
      'status': 'pending',
    });
  }

  /// Screen 41 — v3.3 §4 submit: optional media first (`upload_url` →
  /// PUT), then `{ action: submit, title, body (20+), couple, media_* }`.
  /// Reviewed before it appears.
  Future<void> submitStoryV3({
    required String title,
    required String couple,
    required String body,
    Uint8List? mediaBytes,
    String? mediaExt,
    String? mediaKind,
    String? mediaCaption,
    void Function(double progress)? onProgress,
  }) async {
    String? mediaPath;
    if (mediaBytes != null && mediaExt != null) {
      final r = await _api.post('/api/public/mobile/stories', {'action': 'upload_url', 'ext': mediaExt});
      final url = (r['upload_url'] ?? '').toString();
      mediaPath = (r['path'] ?? '').toString();
      if (url.isEmpty || mediaPath.isEmpty) throw StateError("Couldn't get an upload link. Please try again.");
      await putToSignedUrl(url, mediaBytes, contentTypeForExt(mediaExt), onProgress: onProgress);
    }
    await _api.post('/api/public/mobile/stories', {
      'action': 'submit',
      'title': title,
      'body': body,
      'couple': couple,
      if (mediaPath != null) 'media_path': mediaPath,
      if (mediaPath != null) 'media_kind': mediaKind ?? 'photo',
      if (mediaPath != null && (mediaCaption ?? '').isNotEmpty) 'media_caption': mediaCaption,
    });
  }

  /// v3.3 `GET /stories?id=<id>` — one story (published ones, plus the
  /// member's own pending ones).
  Future<LoveStory> fetchOne(String id) async {
    final r = await _api.get('/api/public/mobile/stories', query: {'id': id});
    final story = r['story'];
    if (story is Map) return LoveStory.fromMap(Map<String, dynamic>.from(story));
    throw StateError('Story not found.');
  }

  /// v3.3 `GET /share?type=story&id=` — the link for the Share button.
  Future<String> shareUrl(String id) async {
    final r = await _api.get('/api/public/mobile/share', query: {'type': 'story', 'id': id});
    return (r['url'] ?? '').toString();
  }
}