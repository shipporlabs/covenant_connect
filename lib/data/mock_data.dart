/// Static content that isn't backend data — just the option lists shown
/// on the Spotlight questionnaire steps this app implements, plus a small
/// rotating set of prayer-prompt scriptures used on the Home dashboard.
///
/// Everything else that used to live here (fake members, conversations,
/// events, sound items, membership plans) has been replaced by the real
/// repositories in lib/repositories/ now that the backend is wired up.
class MockData {
  MockData._();

  /// Step 6 of 7 — "What are you here for?"
  static const List<String> questionnaireGoalOptions = [
    'Marriage-focused',
    'Open, but praying about it',
  ];

  /// Step 7 of 7 — "If God leads, when would you hope to marry?"
  static const List<String> questionnaireOptions = [
    'Within a year',
    '1-2 years',
    '2-3 years',
    'When the time is right',
  ];

  /// Step 5 of 7 — "Where do you worship?"
  static const List<String> denominationOptions = [
    'Pentecostal',
    'Baptist',
    'Anglican',
    'Catholic',
    'Methodist',
    'Non-denominational',
    'Other',
  ];

  /// Step 3 of 7 — age bracket. The guide's `profiles.age` field is a
  /// number, so the bracket picked here is converted to a representative
  /// integer before being sent as sign-up metadata (see
  /// SpotlightScreen._ageForBracket) — flagged in BACKEND_INTEGRATION.md.
  static const List<String> ageBracketOptions = [
    '18-24',
    '25-30',
    '31-36',
    '37-45',
    '46+',
  ];

  /// Step 2 of 7 — gender.
  static const List<String> genderOptions = ['Woman', 'Man'];

  /// No design was supplied for a daily-prompt table, so this is a small
  /// client-side rotation (by day of year) rather than a backend call —
  /// swap for a real `daily_prompts`/`daily_wisdom` table read once one
  /// exists.
  static const List<Map<String, String>> prayerPrompts = [
    {
      'verse': '"Commit to the Lord whatever you do, and he will establish your plans."',
      'reference': 'Proverbs 16:3',
    },
    {
      'verse': '"Delight yourself in the Lord, and he will give you the desires of your heart."',
      'reference': 'Psalm 37:4',
    },
    {
      'verse': '"Above all else, guard your heart, for everything you do flows from it."',
      'reference': 'Proverbs 4:23',
    },
    {
      'verse': '"Two are better than one, because they have a good return for their labor."',
      'reference': 'Ecclesiastes 4:9',
    },
    {
      'verse': '"Wait for the Lord; be strong and take heart and wait for the Lord."',
      'reference': 'Psalm 27:14',
    },
  ];

  static Map<String, String> promptForToday() {
    final dayOfYear = DateTime.now().difference(DateTime(DateTime.now().year, 1, 1)).inDays;
    return prayerPrompts[dayOfYear % prayerPrompts.length];
  }
}
