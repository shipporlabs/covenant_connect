/// A single day's verse + reflection from an assumed `daily_wisdom`
/// table (not in the original guide — same caveat as CommunityQuestion:
/// verify against `src/integrations/supabase/types.ts`, and treat a
/// "relation does not exist" error as a real "this table isn't built
/// yet" signal, in which case DailyWisdomRepository falls back to
/// MockData.promptForToday()).
class DailyWisdom {
  const DailyWisdom({
    required this.verse,
    required this.reference,
    this.reflection,
    this.date,
  });

  final String verse;
  final String reference;
  final String? reflection;
  final DateTime? date;

  factory DailyWisdom.fromMap(Map<String, dynamic> map) => DailyWisdom(
        verse: (map['verse'] ?? '').toString(),
        reference: (map['reference'] ?? '').toString(),
        reflection: map['reflection'] as String?,
        date: DateTime.tryParse(map['date']?.toString() ?? map['created_at']?.toString() ?? ''),
      );
}

/// A member's saved reflection on a day's wisdom, from an assumed
/// `saved_wisdom` table (id, user_id, verse, reference, reflection,
/// is_private, created_at).
class SavedWisdom {
  const SavedWisdom({
    required this.id,
    required this.verse,
    required this.reference,
    required this.reflection,
    this.isPrivate = true,
    this.createdAt,
  });

  final String id;
  final String verse;
  final String reference;
  final String reflection;
  final bool isPrivate;
  final DateTime? createdAt;

  factory SavedWisdom.fromMap(Map<String, dynamic> map) => SavedWisdom(
        id: map['id'].toString(),
        verse: (map['verse'] ?? '').toString(),
        reference: (map['reference'] ?? '').toString(),
        reflection: (map['reflection'] ?? '').toString(),
        isPrivate: map['is_private'] as bool? ?? true,
        createdAt: DateTime.tryParse(map['created_at']?.toString() ?? ''),
      );
}
