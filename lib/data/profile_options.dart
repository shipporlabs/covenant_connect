import 'mock_data.dart';

/// Option lists shared by Edit profile (screens 76–78) and the Matches
/// filter sheet (screen 66), so a value a member picks on their own
/// profile is the same string the filter sends to `GET /matches`.
///
/// None of these lists is confirmed by an API guide — the backend stores
/// free text for every one of them. Where the Spotlight questionnaire
/// already writes a value (goal, timeline, denomination) its list is
/// reused so the two screens agree. Every dropdown also keeps a member's
/// current value even when it isn't in the list, so nothing saved
/// earlier is lost by opening the editor.
class ProfileOptions {
  ProfileOptions._();

  static const List<String> genders = ['Male', 'Female'];

  static List<String> get denominations => [
        ...MockData.denominationOptions.where((d) => d != 'Other'),
        'Presbyterian',
        'Evangelical',
        'Orthodox',
        'Other',
      ];

  static const List<String> faithLevels = ['Exploring', 'Growing daily', 'Committed', 'Deeply rooted'];

  static List<String> get goals => [...MockData.questionnaireGoalOptions, 'Marriage', 'Friendship first'];

  static List<String> get timelines => MockData.questionnaireOptions;

  static const List<String> loveLanguages = [
    'Words of affirmation',
    'Quality time',
    'Acts of service',
    'Receiving gifts',
    'Physical touch',
  ];

  static const List<String> maritalStatuses = ['Never married', 'Divorced', 'Widowed'];

  /// "Pick up to 5" on screen 78.
  static const int maxCoreValues = 5;

  static const List<String> coreValues = [
    'Faith',
    'Family',
    'Honesty',
    'Kindness',
    'Service',
    'Growth',
    'Loyalty',
    'Humility',
  ];

  static const List<String> interests = [
    'Worship music',
    'Travel',
    'Cooking',
    'Reading',
    'Fitness',
    'Art',
    'Volunteering',
    'Tech',
  ];

  static const List<String> lifestyle = ['Non-smoker', 'No alcohol', 'Early riser', 'Homebody', 'Outdoorsy'];

  /// Every list from [values] that isn't already in [base] is appended,
  /// so a chip group or dropdown never hides what the member saved.
  static List<String> withCurrent(List<String> base, Iterable<String> values) {
    final out = [...base];
    for (final v in values) {
      final t = v.trim();
      if (t.isNotEmpty && !out.any((o) => o.toLowerCase() == t.toLowerCase())) out.add(t);
    }
    return out;
  }
}

/// Display name for a plan key from the API (`free`, `silver`, `gold`,
/// `platinum`). `free` is shown as "Seeker" everywhere in the app.
String tierDisplayName(String? tier) {
  final t = (tier ?? '').trim().toLowerCase();
  if (t.isEmpty || t == 'free' || t == 'seeker') return 'Seeker';
  return t[0].toUpperCase() + t.substring(1);
}
