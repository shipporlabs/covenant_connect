import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/sound_item.dart';
import '../models/sound_pack.dart';
import 'profile_repository.dart';

/// Covenant Sound (v2 guide §13 "The Covenant Sound"). Real tables:
/// `sound_content`, `sound_categories`, `sound_likes`, `sound_saves`,
/// `sound_reflections`, `sound_challenges`, `sound_challenge_days`,
/// `sound_challenge_progress`. See the model doc comments in
/// `sound_item.dart`/`sound_pack.dart` for exactly which columns changed
/// from the earlier guess — the two biggest corrections: every like/
/// save/reflection keys on `content_id` + `profile_id` (not `sound_id` +
/// `user_id`), and there is no `sound_packs` table (replaced by
/// `sound_categories`, a fixed set of library sections). Published
/// content is already the only thing visible to members by policy
/// (`status` gating) — this repository doesn't add its own filter on
/// top, row-level security is the authority.
class SoundRepository {
  SoundRepository({ProfileRepository? profileRepository}) : _profileRepository = profileRepository ?? ProfileRepository();

  final ProfileRepository _profileRepository;

  SupabaseClient get _client => Supabase.instance.client;

  Future<List<SoundItem>> fetchAll() async {
    final myProfileId = await _myProfileIdOrNull();

    final rows = await _client.from('sound_content').select().order('sort_order');
    final categories = await _categoryNamesById();

    final likedIds = myProfileId == null
        ? <String>{}
        : {
            for (final r in await _client.from('sound_likes').select('content_id').eq('profile_id', myProfileId))
              r['content_id'].toString(),
          };
    final savedIds = myProfileId == null
        ? <String>{}
        : {
            for (final r in await _client.from('sound_saves').select('content_id').eq('profile_id', myProfileId))
              r['content_id'].toString(),
          };

    return (rows as List)
        .cast<Map<String, dynamic>>()
        .map((row) => _mapRow(row, categories, likedIds, savedIds))
        .toList();
  }

  Future<SoundItem> soundDetails(String soundId) async {
    final myProfileId = await _myProfileIdOrNull();
    final row = Map<String, dynamic>.from(await _client.from('sound_content').select().eq('id', soundId).single());
    final categories = await _categoryNamesById();
    final liked = myProfileId == null
        ? false
        : (await _client.from('sound_likes').select('content_id').eq('content_id', soundId).eq('profile_id', myProfileId))
            .isNotEmpty;
    final saved = myProfileId == null
        ? false
        : (await _client.from('sound_saves').select('content_id').eq('content_id', soundId).eq('profile_id', myProfileId))
            .isNotEmpty;
    return _mapRow(row, categories, liked ? {soundId} : {}, saved ? {soundId} : {});
  }

  SoundItem _mapRow(
    Map<String, dynamic> row,
    Map<String, String> categories,
    Set<String> likedIds,
    Set<String> savedIds,
  ) {
    final id = row['id'].toString();
    final categoryId = row['category_id']?.toString();
    final kind = row['kind'] as String? ?? 'video';
    final durationSeconds = row['duration_seconds'] as int?;
    return SoundItem(
      id: id,
      title: row['title'] as String? ?? 'Untitled',
      category: categories[categoryId] ?? (kind[0].toUpperCase() + kind.substring(1)),
      duration: _formatDuration(durationSeconds),
      thumbnailStoragePath: row['custom_thumbnail_path'] as String?,
      thumbnailUrl: row['thumbnail_url'] as String?,
      youtubeUrl: row['youtube_url'] as String?,
      youtubeId: row['youtube_id'] as String?,
      kind: kind,
      description: row['description'] as String?,
      featured: row['featured'] as bool? ?? false,
      audioUrl: row['youtube_url'] as String?,
      liked: likedIds.contains(id),
      saved: savedIds.contains(id),
    );
  }

  Future<Map<String, String>> _categoryNamesById() async {
    try {
      final rows = await _client.from('sound_categories').select('id, name').eq('active', true);
      return {for (final r in (rows as List).cast<Map<String, dynamic>>()) r['id'].toString(): r['name'].toString()};
    } catch (_) {
      return const {};
    }
  }

  Future<String?> _myProfileIdOrNull() async {
    if (_client.auth.currentUser == null) return null;
    try {
      return (await _profileRepository.myProfile()).id;
    } catch (_) {
      return null;
    }
  }

  static String _formatDuration(int? seconds) {
    if (seconds == null) return '';
    final minutes = seconds ~/ 60;
    final remaining = seconds % 60;
    return '$minutes:${remaining.toString().padLeft(2, '0')}';
  }

  Future<void> toggleLike(String soundId, {required bool liked}) async {
    final myProfileId = (await _profileRepository.myProfile()).id;
    if (liked) {
      await _client.from('sound_likes').insert({'content_id': soundId, 'profile_id': myProfileId});
    } else {
      await _client.from('sound_likes').delete().eq('content_id', soundId).eq('profile_id', myProfileId);
    }
  }

  Future<void> toggleSave(String soundId, {required bool saved}) async {
    final myProfileId = (await _profileRepository.myProfile()).id;
    if (saved) {
      await _client.from('sound_saves').insert({'content_id': soundId, 'profile_id': myProfileId});
    } else {
      await _client.from('sound_saves').delete().eq('content_id', soundId).eq('profile_id', myProfileId);
    }
  }

  Future<void> addReflection(String soundId, String text) async {
    final myProfileId = (await _profileRepository.myProfile()).id;
    await _client.from('sound_reflections').insert({
      'content_id': soundId,
      'profile_id': myProfileId,
      'body': text,
    });
  }

  /// Reflections thread on the detail page. Only rows where
  /// `hidden = false` are meant for the public thread — moderators can
  /// hide one without deleting it (§13 access rule "Members read visible
  /// reflections").
  Future<List<SoundReflection>> reflections(String soundId) async {
    try {
      final rows = await _client
          .from('sound_reflections')
          .select()
          .eq('content_id', soundId)
          .eq('hidden', false)
          .order('created_at', ascending: false);
      return (rows as List).cast<Map<String, dynamic>>().map(SoundReflection.fromMap).toList();
    } catch (_) {
      return const [];
    }
  }

  /// Library sections for the hub's "Packs" row — really
  /// `sound_categories`, not member-curated bundles (see SoundCategory's
  /// doc comment).
  Future<List<SoundCategory>> fetchCategories() async {
    try {
      final rows = await _client.from('sound_categories').select().eq('active', true).order('sort_order');
      return (rows as List).cast<Map<String, dynamic>>().map(SoundCategory.fromMap).toList();
    } catch (_) {
      return const [];
    }
  }

  /// Challenges section on the hub — `sound_challenges` filtered to
  /// `status = 'published'`, with each member's progress counted from
  /// `sound_challenge_progress` rather than a participants table that
  /// doesn't exist.
  Future<List<SoundChallenge>> fetchChallenges() async {
    final myProfileId = await _myProfileIdOrNull();
    try {
      final rows = await _client.from('sound_challenges').select().eq('status', 'published').order('sort_order');
      final progressByChallenge = <String, int>{};
      if (myProfileId != null) {
        final progressRows =
            await _client.from('sound_challenge_progress').select('challenge_id').eq('profile_id', myProfileId);
        for (final r in (progressRows as List).cast<Map<String, dynamic>>()) {
          final id = r['challenge_id'].toString();
          progressByChallenge[id] = (progressByChallenge[id] ?? 0) + 1;
        }
      }
      return (rows as List)
          .cast<Map<String, dynamic>>()
          .map((row) => SoundChallenge.fromMap(row, daysCompleted: progressByChallenge[row['id'].toString()] ?? 0))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// "Join"/continue a challenge — marks the next day complete in
  /// `sound_challenge_progress`. There's no separate join step in the
  /// real schema (no participants table), so the first tap both joins
  /// and completes day 1. Points are most likely awarded by a database
  /// trigger reading `points_per_day` into `covenant_points_events`
  /// rather than by this call — nothing here writes points directly.
  Future<void> markChallengeDayComplete(String challengeId, int dayNumber) async {
    final myProfileId = (await _profileRepository.myProfile()).id;
    await _client.from('sound_challenge_progress').insert({
      'challenge_id': challengeId,
      'profile_id': myProfileId,
      'day_number': dayNumber,
    });
  }
}
