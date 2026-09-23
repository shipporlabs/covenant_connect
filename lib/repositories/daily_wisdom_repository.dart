import 'package:supabase_flutter/supabase_flutter.dart';
import '../data/mock_data.dart';
import '../models/daily_wisdom.dart';
import 'profile_repository.dart';

/// Backs DailyWisdomScreen against the real `daily_wisdom` /
/// `wisdom_saves` tables (v2 guide §13 "Community"). See DailyWisdom's
/// doc comment for the corrected schema.
class DailyWisdomRepository {
  DailyWisdomRepository({ProfileRepository? profileRepository}) : _profileRepository = profileRepository ?? ProfileRepository();

  final ProfileRepository _profileRepository;

  SupabaseClient get _client => Supabase.instance.client;

  /// `daily_wisdom.date_label` is a sequential "Day N" label matched to
  /// `sort_order`, not a calendar date (every example row follows this
  /// shape) — so "today's" card is picked the same way the app's local
  /// `MockData.promptForToday()` rotation already worked: day-of-year
  /// modulo however many published cards exist, ordered by
  /// `sort_order`. Falls back to the local rotation if the table is
  /// empty or unreachable.
  Future<DailyWisdom> today() async {
    try {
      final rows = await _client.from('daily_wisdom').select().eq('status', 'published').order('sort_order');
      final list = (rows as List).cast<Map<String, dynamic>>();
      if (list.isNotEmpty) {
        final dayOfYear = DateTime.now().difference(DateTime(DateTime.now().year, 1, 1)).inDays;
        return DailyWisdom.fromMap(list[dayOfYear % list.length]);
      }
    } catch (_) {
      // Table unreachable — fall through to the local rotation rather
      // than blocking the screen.
    }
    final prompt = MockData.promptForToday();
    return DailyWisdom(id: 'local', verse: prompt['reference'] ?? '', text: prompt['verse'] ?? '');
  }

  /// The member's saved wisdom cards, most recent first. `wisdom_saves`
  /// only stores `wisdom_id` + a personal note — the verse/reference
  /// text itself is resolved per-save from `daily_wisdom` (a second,
  /// small lookup) so the saved list can still show what was saved even
  /// if the underlying card changes later.
  Future<List<(WisdomSave, DailyWisdom?)>> savedWisdom({int limit = 10}) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const [];
    try {
      final myProfileId = (await _profileRepository.myProfile()).id;
      final rows = await _client
          .from('wisdom_saves')
          .select()
          .eq('profile_id', myProfileId)
          .order('created_at', ascending: false)
          .limit(limit);
      final saves = (rows as List).cast<Map<String, dynamic>>().map(WisdomSave.fromMap).toList();

      final result = <(WisdomSave, DailyWisdom?)>[];
      for (final save in saves) {
        try {
          final wisdomRow = await _client.from('daily_wisdom').select().eq('id', save.wisdomId).single();
          result.add((save, DailyWisdom.fromMap(Map<String, dynamic>.from(wisdomRow))));
        } catch (_) {
          result.add((save, null));
        }
      }
      return result;
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveReflection({required String wisdomId, required String reflectionNote}) async {
    final myProfileId = (await _profileRepository.myProfile()).id;
    await _client.from('wisdom_saves').insert({
      'wisdom_id': wisdomId,
      'profile_id': myProfileId,
      'reflection_note': reflectionNote,
    });
  }
}
