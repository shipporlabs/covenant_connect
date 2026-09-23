import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/love_story.dart';
import 'profile_repository.dart';

/// Love Stories (v2 guide §13 "Community" section, `love_stories`
/// table). There is **no separate submissions table** — access rules
/// confirm members insert straight into `love_stories` itself
/// ("Members submit stories (insert)"), which moderators then review
/// (`moderation_note`/`reviewed_at`/`reviewed_by`). This replaces an
/// earlier guess at a `love_story_submissions` staging table that
/// doesn't exist.
class LoveStoriesRepository {
  LoveStoriesRepository({ProfileRepository? profileRepository}) : _profileRepository = profileRepository ?? ProfileRepository();

  final ProfileRepository _profileRepository;

  SupabaseClient get _client => Supabase.instance.client;

  /// Only `status = 'published'` stories are meant for this public feed
  /// — moderators can also read pending/rejected ones, but the app
  /// doesn't need those here.
  Future<List<LoveStory>> fetchAll() async {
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
}
