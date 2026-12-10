import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/community_question.dart';
import '../services/public_api_client.dart';
import 'profile_repository.dart';

/// Backs AskLearnScreen against the real `community_questions` table
/// (v2 guide §13 "Community"; access rule "Answered questions are public
/// (select)"). Only rows with `status = 'answered'` are meant to be
/// shown publicly — the table can hold unanswered/pending rows too, but
/// this repository only surfaces what the access rule already lets
/// through by default for non-staff reads.
class AskLearnRepository {
  AskLearnRepository({ProfileRepository? profileRepository, PublicApiClient? apiClient})
      : _profileRepository = profileRepository ?? ProfileRepository(),
        _api = apiClient ?? PublicApiClient();

  final ProfileRepository _profileRepository;
  final PublicApiClient _api;

  /// Screen 43 — v3.3 §5 `POST /ask { action: ask, category, question }`
  /// plus `anonymous`. The anonymous flag isn't in the guide yet: if the
  /// server refuses it, the question is NOT re-sent with the member's
  /// name — [AnonymousNotSupportedException] lets them decide.
  Future<void> ask({required String category, required String question, required bool anonymous}) async {
    try {
      await _api.post('/api/public/mobile/ask', {
        'action': 'ask',
        'category': category,
        'question': question,
        if (anonymous) 'anonymous': true,
      });
    } on PublicApiException catch (e) {
      final m = (e.message ?? e.body).toLowerCase();
      if (anonymous && e.statusCode == 400 && m.contains('anonymous')) throw AnonymousNotSupportedException();
      rethrow;
    }
  }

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

class AnonymousNotSupportedException implements Exception {
  @override
  String toString() => "Anonymous questions aren't available yet. Turn off Ask anonymously to send it with your name.";
}
