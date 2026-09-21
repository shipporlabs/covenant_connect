import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/love_story.dart';

/// Community & content (§2, §4): read-only testimonials from `love_stories`.
/// "Share your story" writes to `love_story_submissions` — assumed
/// separate from the published `love_stories` table so a submission
/// needs review before appearing publicly; adjust both table names once
/// confirmed against `src/integrations/supabase/types.ts`.
class LoveStoriesRepository {
  SupabaseClient get _client => Supabase.instance.client;

  Future<List<LoveStory>> fetchAll() async {
    final rows = await _client.from('love_stories').select().order('created_at', ascending: false);
    return (rows as List).cast<Map<String, dynamic>>().map(LoveStory.fromMap).toList();
  }

  Future<void> submitStory({required String coupleNames, required String story}) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw StateError('No signed-in user.');
    await _client.from('love_story_submissions').insert({
      'user_id': userId,
      'couple_names': coupleNames,
      'story': story,
    });
  }
}
