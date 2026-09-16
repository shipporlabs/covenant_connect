/// Static content that isn't backend data — just the options shown on
/// the Spotlight questionnaire step this app implements. Everything
/// else that used to live here (fake members, conversations, events,
/// sound items, membership plans) has been replaced by the real
/// repositories in lib/repositories/ now that the backend is wired up.
class MockData {
  MockData._();

  static const List<String> questionnaireOptions = [
    'Marriage within a year',
    'Marriage in 1-2 years',
    'Marriage in 2-3 years',
    'When the time is right',
  ];
}
