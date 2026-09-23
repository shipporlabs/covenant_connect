/// A daily wisdom card from the real `daily_wisdom` table (v2 guide
/// §13 "Community"). Real columns: `id`, `date_label` (a sequential
/// label like `"Day 19"`, not a calendar date — every example row uses
/// this "Day N" shape, matched by `sort_order`), `title`, `verse`,
/// `text`, `reflection`, `sort_order`, `status` (default `'published'`),
/// `submitted_by`. This replaces an earlier guess at `date`/`reference`
/// columns and a literal by-calendar-date lookup — see
/// DailyWisdomRepository.today() for how "today's" entry is now picked.
class DailyWisdom {
  const DailyWisdom({
    required this.id,
    required this.verse,
    required this.text,
    this.title,
    this.reflection,
    this.dateLabel,
    this.sortOrder = 0,
  });

  final String id;
  final String verse;

  /// The wisdom passage itself (v2's `text` column) — this app's UI
  /// calls it "the verse text", not to be confused with [verse], which
  /// is the reference (e.g. "1 Corinthians 7:5").
  final String text;
  final String? title;
  final String? reflection;
  final String? dateLabel;
  final int sortOrder;

  factory DailyWisdom.fromMap(Map<String, dynamic> map) => DailyWisdom(
        id: map['id'].toString(),
        verse: (map['verse'] ?? '').toString(),
        text: (map['text'] ?? '').toString(),
        title: map['title'] as String?,
        reflection: map['reflection'] as String?,
        dateLabel: map['date_label'] as String?,
        sortOrder: map['sort_order'] as int? ?? 0,
      );
}

/// A member's saved wisdom card, from the real `wisdom_saves` table.
/// Real columns: `id`, `wisdom_id` (FK to `daily_wisdom.id`),
/// `profile_id`, `reflection_note` (the member's own private note — not
/// a copy of the verse/reference), `created_at`. Replaces an earlier
/// guess at a `saved_wisdom` table that stored its own copy of the verse
/// text.
class WisdomSave {
  const WisdomSave({
    required this.id,
    required this.wisdomId,
    this.reflectionNote,
    this.createdAt,
  });

  final String id;
  final String wisdomId;
  final String? reflectionNote;
  final DateTime? createdAt;

  factory WisdomSave.fromMap(Map<String, dynamic> map) => WisdomSave(
        id: map['id'].toString(),
        wisdomId: map['wisdom_id'].toString(),
        reflectionNote: map['reflection_note'] as String?,
        createdAt: DateTime.tryParse(map['created_at']?.toString() ?? ''),
      );
}
