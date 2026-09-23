import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/community_question.dart';
import 'profile_repository.dart';

/// Backs AskLearnScreen against the real `community_questions` table
/// (v2 guide §13 "Community"; access rule "Answered questions are public
/// (select)"). Only rows with `status = 'answered'` are meant to be
/// shown publicly — the table can hold unanswered/pending rows too, but
/// this repository only surfaces what the access rule already lets
/// through by default for non-staff reads.
class AskLearnRepository {
  AskLearnRepository({ProfileRepository? profileRepository}) : _profileRepository = profileRepository ?? ProfileRepository();

  final ProfileRepository _profileRepository;

  SupabaseClient get _client => Supabase.instance.client;

  Future<List<CommunityQuestion>> fetchAll({String? category}) async {
    var query = _client.from('community_questions').select();
    if (category != null && category != 'All') {
      query = query.eq('category', category);
    }
    final rows = await query.order('created_at', ascending: false);
    return (rows as List).cast<Map<String, dynamic>>().map(CommunityQuestion.fromMap).toList();
  }

  /// "Ask a question" — access rule "Members ask questions (insert)".
  /// `asked_by` is the member's own `profiles.id`; `status` is left
  /// unset so the table's own default/moderation trigger decides
  /// whether a member-submitted question needs review before it's
  /// public, rather than the client asserting `'answered'` for a
  /// question nobody has answered yet.
  Future<void> askQuestion({required String question, String? category}) async {
    final myProfileId = (await _profileRepository.myProfile()).id;
    await _client.from('community_questions').insert({
      'asked_by': myProfileId,
      'question': question,
      if (category != null) 'category': category,
      // `author`/`date_label` are marked required with no default in the
      // v2 guide's table reference, which reads oddly for a
      // member-submitted question nobody has answered yet — most likely
      // a database trigger fills both in on insert (the way `date_label`
      // clearly must be for events too). If this insert starts failing
      // with a not-null violation on either column, that trigger doesn't
      // exist and they need to be sent explicitly instead.
    });
  }
}
