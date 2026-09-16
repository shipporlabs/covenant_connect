/// Mirrors the server-side chat rule from the integration guide (§3):
/// "Any sequence of 10–14 digits, or digits spelled out in words, is
/// refused before send. Links are allowed."
///
/// This exists purely to give a friendly, immediate message before the
/// member even hits send — the database trigger is the actual authority
/// and will reject the message regardless of what this returns.
class PhoneNumberFilter {
  PhoneNumberFilter._();

  static final RegExp _digitRun = RegExp(r'(?:\d[\s\-.().]*){10,14}');

  static const List<String> _digitWords = [
    'zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'oh',
  ];

  /// True if [text] looks like it contains a phone number, either as
  /// digits or spelled out in words.
  static bool containsLikelyPhoneNumber(String text) {
    if (_digitRun.hasMatch(text)) return true;

    final words = text.toLowerCase().split(RegExp(r'[^a-z]+')).where((w) => w.isNotEmpty).toList();
    var run = 0;
    for (final word in words) {
      if (_digitWords.contains(word)) {
        run++;
        if (run >= 10) return true;
      } else {
        run = 0;
      }
    }
    return false;
  }

  static const String friendlyMessage =
      "For everyone's safety, phone numbers can't be shared in chat. Keep the conversation here until you're ready to meet.";
}
