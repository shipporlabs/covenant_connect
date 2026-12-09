import 'package:supabase_flutter/supabase_flutter.dart';

/// Today's Daily Spark — v3.6 §2.3, `rpc('daily_spark_today')`.
class DailySpark {
  const DailySpark({
    required this.questionId,
    required this.kind,
    required this.prompt,
    this.options = const [],
    this.correctIndex,
    this.answered = false,
    this.myChoice,
    this.myText,
    this.total = 0,
    this.counts,
    this.streak = 0,
  });

  final String questionId;

  /// this_or_that · would_you_rather · poll · question · sentence · quiz
  final String kind;
  final String prompt;

  /// Empty → a written answer (max 280 characters).
  final List<String> options;

  /// Quiz only, and only after the member has answered.
  final int? correctIndex;
  final bool answered;
  final int? myChoice;
  final String? myText;
  final int total;

  /// Votes per option, in option order. `null` until 5 members answered.
  final List<int>? counts;
  final int streak;

  bool get isWritten => options.isEmpty;

  static const maxTextLength = 280;

  String get kindLabel {
    switch (kind) {
      case 'this_or_that':
        return 'This or That';
      case 'would_you_rather':
        return 'Would You Rather';
      case 'poll':
        return 'Community Poll';
      case 'question':
        return 'Daily Question';
      case 'sentence':
        return 'Finish the Sentence';
      case 'quiz':
        return 'Bible & Love Quiz';
      default:
        return 'Daily Spark';
    }
  }

  /// Percentages rounded so they add up to 100 (largest remainder).
  List<int>? get percentages {
    final c = counts;
    if (c == null || c.isEmpty) return null;
    final sum = c.fold<int>(0, (a, b) => a + b);
    if (sum == 0) return List.filled(c.length, 0);
    final raw = [for (final v in c) v * 100 / sum];
    final floors = [for (final r in raw) r.floor()];
    var left = 100 - floors.fold<int>(0, (a, b) => a + b);
    final order = List.generate(c.length, (i) => i)..sort((a, b) => (raw[b] - floors[b]).compareTo(raw[a] - floors[a]));
    for (final i in order) {
      if (left <= 0) break;
      floors[i]++;
      left--;
    }
    return floors;
  }

  /// "4 more days to a +25 streak bonus" — the next of days 3, 7, 30
  /// above [streak]. Null after day 30.
  static ({int daysLeft, int bonus})? nextBonus(int streak) {
    const days = {3: 10, 7: 25, 30: 100};
    for (final e in days.entries) {
      if (e.key > streak) return (daysLeft: e.key - streak, bonus: e.value);
    }
    return null;
  }

  /// Null when there's no Spark today (hide the card).
  static DailySpark? fromRpc(dynamic raw) {
    final row = raw is List ? (raw.isNotEmpty ? raw.first : null) : raw;
    if (row is! Map) return null;
    final q = row['question'];
    if (q is! Map) return null;
    final countsRaw = row['counts'];
    return DailySpark(
      questionId: (q['id'] ?? '').toString(),
      kind: (q['kind'] ?? '').toString(),
      prompt: (q['prompt'] ?? '').toString(),
      options: q['options'] is List ? (q['options'] as List).map((e) => e.toString()).toList() : const [],
      correctIndex: (q['correct_index'] as num?)?.toInt(),
      answered: row['answered'] == true,
      myChoice: (row['my_choice'] as num?)?.toInt(),
      myText: row['my_text'] as String?,
      total: (row['total'] as num?)?.toInt() ?? 0,
      counts: countsRaw is List ? countsRaw.map((e) => (e as num?)?.toInt() ?? 0).toList() : null,
      streak: (row['streak'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Result of answering: `{ points, streak, bonus }`.
class SparkReward {
  const SparkReward({required this.points, required this.streak, required this.bonus});
  final int points;
  final int streak;
  final int bonus;

  /// The toast text from v3.6 §2.3.
  String get toast => bonus > 0
      ? '+$points Points — $streak-day streak bonus!'
      : '+$points Covenant Points · $streak-day streak';
}

class DailySparkRepository {
  SupabaseClient get _client => Supabase.instance.client;

  Future<DailySpark?> today() async => DailySpark.fromRpc(await _client.rpc('daily_spark_today'));

  /// Choice kinds send the option index; written kinds send text. On
  /// failure the backend's `message` is a sentence written for members
  /// (e.g. "You already answered today's Spark.") — show it as is.
  Future<SparkReward> answer({int? choice, String? text}) async {
    final raw = await _client.rpc('answer_daily_spark', params: {'_choice': choice, '_text': text});
    final row = raw is List ? (raw.isNotEmpty ? raw.first : null) : raw;
    final m = row is Map ? row : const {};
    return SparkReward(
      points: (m['points'] as num?)?.toInt() ?? 5,
      streak: (m['streak'] as num?)?.toInt() ?? 0,
      bonus: (m['bonus'] as num?)?.toInt() ?? 0,
    );
  }
}
