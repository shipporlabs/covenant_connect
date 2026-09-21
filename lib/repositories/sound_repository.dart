import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/app_config.dart';
import '../models/sound_item.dart';
import '../models/sound_pack.dart';
import '../services/signed_url_cache.dart';

/// Covenant Sound (§2). Draft/unpublished content is already invisible
/// to members by policy (§3) — this repository doesn't add its own
/// `published` filter on top, the row-level security policy is the one
/// enforcing it.
class SoundRepository {
  SupabaseClient get _client => Supabase.instance.client;

  Future<List<SoundItem>> fetchAll() async {
    final userId = _client.auth.currentUser?.id;

    final rows = await _client.from('sound_content').select().order('created_at', ascending: false);

    final likedIds = userId == null
        ? <String>{}
        : {
            for (final r in await _client.from('sound_likes').select('sound_id').eq('user_id', userId))
              r['sound_id'].toString(),
          };
    final savedIds = userId == null
        ? <String>{}
        : {
            for (final r in await _client.from('sound_saves').select('sound_id').eq('user_id', userId))
              r['sound_id'].toString(),
          };

    final items = <SoundItem>[];
    for (final row in (rows as List).cast<Map<String, dynamic>>()) {
      final id = row['id'].toString();
      final thumbPath = row['thumbnail_path'] as String?;
      items.add(SoundItem(
        id: id,
        title: row['title'] as String? ?? 'Untitled',
        category: (row['category'] as String? ?? 'Teaching'),
        duration: row['duration_label'] as String? ?? '',
        thumbnailStoragePath: thumbPath,
        audioUrl: thumbPath == null
            ? null
            : await SignedUrlCache.instance.get(AppConfig.bucketSoundThumbnails, thumbPath),
        liked: likedIds.contains(id),
        saved: savedIds.contains(id),
      ));
    }
    return items;
  }

  Future<void> toggleLike(String soundId, {required bool liked}) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw StateError('No signed-in user.');
    if (liked) {
      await _client.from('sound_likes').insert({'sound_id': soundId, 'user_id': userId});
    } else {
      await _client.from('sound_likes').delete().eq('sound_id', soundId).eq('user_id', userId);
    }
  }

  Future<void> toggleSave(String soundId, {required bool saved}) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw StateError('No signed-in user.');
    if (saved) {
      await _client.from('sound_saves').insert({'sound_id': soundId, 'user_id': userId});
    } else {
      await _client.from('sound_saves').delete().eq('sound_id', soundId).eq('user_id', userId);
    }
  }

  Future<void> addReflection(String soundId, String text) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw StateError('No signed-in user.');
    await _client.from('sound_reflections').insert({
      'sound_id': soundId,
      'user_id': userId,
      'body': text,
    });
  }

  /// Single-item fetch for the detail page — same shape as `fetchAll()`'s
  /// per-row mapping, just scoped to one id.
  Future<SoundItem> soundDetails(String soundId) async {
    final userId = _client.auth.currentUser?.id;
    final row = Map<String, dynamic>.from(await _client.from('sound_content').select().eq('id', soundId).single());
    final liked = userId == null
        ? false
        : (await _client.from('sound_likes').select('sound_id').eq('sound_id', soundId).eq('user_id', userId)).isNotEmpty;
    final saved = userId == null
        ? false
        : (await _client.from('sound_saves').select('sound_id').eq('sound_id', soundId).eq('user_id', userId)).isNotEmpty;
    final thumbPath = row['thumbnail_path'] as String?;
    return SoundItem(
      id: soundId,
      title: row['title'] as String? ?? 'Untitled',
      category: (row['category'] as String? ?? 'Teaching'),
      duration: row['duration_label'] as String? ?? '',
      thumbnailStoragePath: thumbPath,
      audioUrl: thumbPath == null ? null : await SignedUrlCache.instance.get(AppConfig.bucketSoundThumbnails, thumbPath),
      liked: liked,
      saved: saved,
    );
  }

  /// Reflections thread on the detail page — reads `sound_reflections`,
  /// the same table `addReflection` already writes to. `author_name` is
  /// assumed to be denormalized onto the row (or joined via a view); if
  /// it isn't, this falls back to "A member" rather than failing.
  Future<List<SoundReflection>> reflections(String soundId) async {
    try {
      final rows = await _client
          .from('sound_reflections')
          .select()
          .eq('sound_id', soundId)
          .order('created_at', ascending: false);
      return (rows as List).cast<Map<String, dynamic>>().map(SoundReflection.fromMap).toList();
    } catch (_) {
      return const [];
    }
  }

  /// Packs section on the hub — assumed `sound_packs` table, not in the
  /// original guide. See SoundPack's doc comment.
  Future<List<SoundPack>> fetchPacks() async {
    try {
      final rows = await _client.from('sound_packs').select().order('created_at', ascending: false);
      return (rows as List).cast<Map<String, dynamic>>().map(SoundPack.fromMap).toList();
    } catch (_) {
      return const [];
    }
  }

  /// Challenges section on the hub — assumed `sound_challenges` +
  /// `sound_challenge_participants` tables, not in the original guide.
  Future<List<SoundChallenge>> fetchChallenges() async {
    final userId = _client.auth.currentUser?.id;
    try {
      final rows = await _client.from('sound_challenges').select().order('created_at', ascending: false);
      final joinedIds = userId == null
          ? <String>{}
          : {
              for (final r in await _client.from('sound_challenge_participants').select('challenge_id').eq('user_id', userId))
                r['challenge_id'].toString(),
            };
      return (rows as List)
          .cast<Map<String, dynamic>>()
          .map((row) => SoundChallenge.fromMap(row, joined: joinedIds.contains(row['id'].toString())))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> joinChallenge(String challengeId) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw StateError('No signed-in user.');
    await _client.from('sound_challenge_participants').insert({'challenge_id': challengeId, 'user_id': userId});
  }
}
