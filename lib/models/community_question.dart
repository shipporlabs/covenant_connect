/// "Ask & Learn" entry — a question-and-answer or a short article shared
/// with the community. `community_questions` is **not** in the original
/// integration guide's table list (§2/§4 cover `community_events`,
/// `sound_content`, `love_stories`, but never mention Q&A/articles) —
/// this is a wholly assumed table, added because the design shows a
/// dedicated screen for it. Column names below are a best guess; verify
/// against `src/integrations/supabase/types.ts` (the table may not exist
/// at all yet, in which case AskLearnRepository's calls will surface a
/// normal "relation does not exist" Postgrest error, shown via
/// BackendError like any other failure — nothing here pretends the data
/// is real if the table isn't).
class CommunityQuestion {
  const CommunityQuestion({
    required this.id,
    required this.title,
    required this.type,
    this.authorName,
    this.answerCount = 0,
    this.minutesRead,
    this.category,
    this.featured = false,
    this.body,
    this.createdAt,
  });

  final String id;
  final String title;

  /// 'question' or 'article' — drives the icon/badge shown in the list.
  final String type;
  final String? authorName;
  final int answerCount;
  final int? minutesRead;
  final String? category;
  final bool featured;
  final String? body;
  final DateTime? createdAt;

  bool get isArticle => type == 'article';

  factory CommunityQuestion.fromMap(Map<String, dynamic> map) => CommunityQuestion(
        id: map['id'].toString(),
        title: (map['title'] ?? 'Untitled').toString(),
        type: (map['type'] ?? 'question').toString(),
        authorName: map['author_name'] as String?,
        answerCount: map['answer_count'] as int? ?? 0,
        minutesRead: map['minutes_read'] as int?,
        category: map['category'] as String?,
        featured: map['featured'] as bool? ?? false,
        body: map['body'] as String?,
        createdAt: DateTime.tryParse(map['created_at']?.toString() ?? ''),
      );
}
