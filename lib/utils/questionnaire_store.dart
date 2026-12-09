import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The Spotlight answers between "the member finishes the questions" and
/// "their profile has them".
///
/// They ride along as sign-up metadata (so the backend can use them when
/// it creates the profile), **and** they're kept in the platform's
/// secure storage, because v3.5 sends the member out to their email app
/// and the website to confirm, and Android often closes the app while
/// they're away. Before this, the answers lived only in memory and were
/// lost on that trip — which is why "nothing was saved". After the first
/// sign-in, [PendingSpotlight] writes them to the profile and clears
/// them here.
class QuestionnaireStore {
  QuestionnaireStore._();
  static final Map<String, dynamic> answers = {};

  static void setAnswer(String key, dynamic value) {
    answers[key] = value;
    PendingSpotlight.save();
  }

  static Map<String, dynamic> takeAll() => Map<String, dynamic>.from(answers);

  static bool get isEmpty => answers.isEmpty;

  /// The first name from question 1, if answered.
  static String? get name {
    final n = answers['name'];
    return n is String && n.trim().isNotEmpty ? n.trim() : null;
  }

  static void clear() {
    answers.clear();
    PendingSpotlight.save();
  }

  /// Sign-up metadata and profile fields built from the raw answers,
  /// using the profile's own column names (`full_name`, `gender`, `age`,
  /// `location`, `phone`, `whatsapp`, `denomination`, `goal`,
  /// `timeline`). The original keys are kept too so nothing the backend
  /// may already read disappears.
  static Map<String, dynamic> asProfileFields() {
    final a = answers;
    String? str(String key) {
      final v = a[key];
      return v is String && v.trim().isNotEmpty ? v.trim() : null;
    }

    final gender = str('gender');
    final phone = str('phone');
    final bracket = str('age_bracket');
    return {
      if (str('name') != null) 'full_name': str('name'),
      if (gender != null) 'gender': _profileGender(gender),
      if (bracket != null) 'age': ageFromBracket(bracket),
      if (str('location') != null) 'location': str('location'),
      if (phone != null) 'phone': phone,
      if (phone != null) 'whatsapp': phone,
      if (str('denomination') != null) 'denomination': str('denomination'),
      if (str('goal') != null) 'goal': str('goal'),
      if (str('timeline_goal') != null) 'timeline': str('timeline_goal'),
    }..removeWhere((_, v) => v == null);
  }

  /// "Woman"/"Man" from the questions → "Female"/"Male" as Edit profile
  /// stores them.
  static String _profileGender(String g) {
    final l = g.toLowerCase();
    if (l == 'woman' || l == 'female') return 'Female';
    if (l == 'man' || l == 'male') return 'Male';
    return g;
  }

  /// `profiles.age` is a number; the questions collect a range. Uses the
  /// middle of the range ("25-30" → 27, "46+" → 46). The member can set
  /// the exact age in Edit profile.
  static int? ageFromBracket(String bracket) {
    final nums = RegExp(r'\d+').allMatches(bracket).map((m) => int.parse(m.group(0)!)).toList();
    if (nums.isEmpty) return null;
    if (nums.length == 1) return nums.first;
    return ((nums[0] + nums[1]) / 2).floor();
  }
}

/// Keeps [QuestionnaireStore] in secure storage and pushes it to the
/// profile once the member is signed in.
class PendingSpotlight {
  PendingSpotlight._();

  static const _storage = FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true));
  static const _key = 'covenant_connect.pending_spotlight';

  /// Call once at start-up, before the first screen.
  static Future<void> load() async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        QuestionnaireStore.answers
          ..clear()
          ..addAll(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      // Unreadable storage shouldn't stop the app from opening.
    }
  }

  static Future<void> save() async {
    try {
      if (QuestionnaireStore.answers.isEmpty) {
        await _storage.delete(key: _key);
      } else {
        await _storage.write(key: _key, value: jsonEncode(QuestionnaireStore.answers));
      }
    } catch (_) {}
  }

  static bool get hasAnswers => QuestionnaireStore.answers.isNotEmpty;
}
