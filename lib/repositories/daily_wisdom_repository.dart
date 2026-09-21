import 'package:supabase_flutter/supabase_flutter.dart';
import '../data/mock_data.dart';
import '../models/daily_wisdom.dart';

/// Backs DailyWisdomScreen. Tries an assumed `daily_wisdom` table
/// (today's row, by date) first; if that table doesn't exist yet, falls
/// back to the existing client-side `MockData.promptForToday()` rotation
/// used on the Home dashboard, so the screen still shows something real
/// rather than an error. Saved reflections go to an assumed
/// `saved_wisdom` table scoped to the signed-in user by RLS.
class DailyWisdomRepository {
  SupabaseClient get _client => Supabase.instance.client;

  Future<DailyWisdom> today() async {
    try {
      final today = DateTime.now().toUtc();
      final dateOnly = '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
      final rows = await _client.from('daily_wisdom').select().eq('date', dateOnly).limit(1);
      final list = (rows as List).cast<Map<String, dynamic>>();
      if (list.isNotEmpty) return DailyWisdom.fromMap(list.first);
    } catch (_) {
      // Table doesn't exist yet, or another read error — fall through to
      // the local rotation rather than blocking the screen.
    }
    final prompt = MockData.promptForToday();
    return DailyWisdom(verse: prompt['verse'] ?? '', reference: prompt['reference'] ?? '');
  }

  Future<List<SavedWisdom>> savedWisdom({int limit = 10}) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const [];
    try {
      final rows = await _client
          .from('saved_wisdom')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(limit);
      return (rows as List).cast<Map<String, dynamic>>().map(SavedWisdom.fromMap).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveReflection({
    required String verse,
    required String reference,
    required String reflection,
    bool isPrivate = true,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw StateError('No signed-in user.');
    await _client.from('saved_wisdom').insert({
      'user_id': userId,
      'verse': verse,
      'reference': reference,
      'reflection': reflection,
      'is_private': isPrivate,
    });
  }
}
