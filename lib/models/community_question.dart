/// "Ask & Learn" entry — a member's question with a published answer,
/// from the real `community_questions` table (v2 guide §13 "Community").
/// Real columns: `id`, `category`, `question`, `author` (a free-text
/// display name, e.g. "Covenant Connect counsellor" — not a profile
/// link), `answer`, `date_label`, `likes`, `asked_by` (profile id of
/// whoever submitted it), `status` (default `'answered'`), plus
/// moderation fields. This replaces an earlier guess at a
/// `title`/`type`/`answer_count`/`minutes_read`/`featured` shape that
/// doesn't exist — there is no question/article distinction on the real
/// table, just a single answered-question feed.
class CommunityQuestion {
  const CommunityQuestion({
    required this.id,
    required this.question,
    this.answer,
    this.author,
    this.category,
    this.dateLabel,
    this.likes = 0,
    this.status = 'answered',
    this.createdAt,
  });

  final String id;
  final String question;
  final String? answer;

  /// Free-text attribution (e.g. "Covenant Connect counsellor"), not a
  /// profile reference.
  final String? author;
  final String? category;

  /// Pre-formatted by the backend (e.g. "Sep 17, 2026").
  final String? dateLabel;
  final int likes;
  final String status;
  final DateTime? createdAt;

  bool get isAnswered => status == 'answered' && (answer ?? '').isNotEmpty;

  factory CommunityQuestion.fromMap(Map<String, dynamic> map) => CommunityQuestion(
        id: map['id'].toString(),
        question: (map['question'] ?? '').toString(),
        answer: map['answer'] as String?,
        author: map['author'] as String?,
        category: map['category'] as String?,
        dateLabel: map['date_label'] as String?,
        likes: map['likes'] as int? ?? 0,
        status: map['status'] as String? ?? 'answered',
        createdAt: DateTime.tryParse(map['created_at']?.toString() ?? ''),
      );
}
