/// The integration guide is explicit: sign-up questionnaire answers must
/// be passed as Supabase user metadata *on sign-up*, not written anywhere
/// before the account exists — "Do not rely on local storage" (§1).
///
/// This class is not that storage. It's a short-lived in-memory relay
/// that only lives between "the member finishes the questionnaire" and
/// "the member submits the sign-up form" in the same app session — at
/// which point its contents are handed to `AuthRepository.signUp(...)`
/// as the `data:` payload and then cleared. Nothing here is written to
/// disk.
class QuestionnaireStore {
  QuestionnaireStore._();
  static final Map<String, dynamic> answers = {};

  static void setAnswer(String key, dynamic value) => answers[key] = value;

  static Map<String, dynamic> takeAll() {
    final copy = Map<String, dynamic>.from(answers);
    return copy;
  }

  static void clear() => answers.clear();
}
