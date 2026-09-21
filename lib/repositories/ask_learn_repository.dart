import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/community_question.dart';

/// Backs AskLearnScreen against an assumed `community_questions` table —
/// see the doc comment on CommunityQuestion for why this is flagged as
/// not in the original guide.
class AskLearnRepository {
  SupabaseClient get _client => Supabase.instance.client;

  Future<List<CommunityQuestion>> fetchAll({String? category}) async {
    var query = _client.from('community_questions').select();
    if (category != null && category != 'All') {
      query = query.eq('category', category);
    }
    final rows = await query.order('created_at', ascending: false);
    return (rows as List).cast<Map<String, dynamic>>().map(CommunityQuestion.fromMap).toList();
  }

  /// "Ask a question" — inserts a new row of type 'question' authored by
  /// the signed-in user. Assumes RLS lets a member insert their own row;
  /// if the backend team wants questions moderated before publishing,
  /// this is the call to point at a separate `_submissions` table
  /// instead, same as `love_story_submissions`.
  Future<void> askQuestion({required String title, String? category}) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw StateError('No signed-in user.');
    await _client.from('community_questions').insert({
      'user_id': userId,
      'title': title,
      'type': 'question',
      if (category != null) 'category': category,
    });
  }
}
