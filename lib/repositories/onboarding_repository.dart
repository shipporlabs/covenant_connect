import '../services/public_api_client.dart';
import '../utils/questionnaire_store.dart';
import 'settings_repository.dart';

/// Writes the Spotlight answers to the member's profile after their
/// first sign-in, through the same `POST /settings/profile` Edit profile
/// uses.
///
/// Only fields that are still empty on the profile are sent, so this
/// never overwrites anything the backend filled from the sign-up
/// metadata or the member changed since. When it succeeds, the answers
/// are cleared from the device. When it fails (for example the profile
/// row isn't there yet), they're kept and it tries again next time.
class OnboardingRepository {
  OnboardingRepository({SettingsRepository? settings}) : _settings = settings ?? SettingsRepository();

  final SettingsRepository _settings;

  /// Returns true when there was nothing to do or the answers were saved.
  Future<bool> syncPendingSpotlight() async {
    if (!PendingSpotlight.hasAnswers) return true;
    final wanted = QuestionnaireStore.asProfileFields();
    if (wanted.isEmpty) {
      QuestionnaireStore.clear();
      return true;
    }

    // The profile is created when the member confirms and signs in, so
    // give it a moment if the first look finds none.
    Map<String, dynamic>? profile;
    for (var attempt = 0; attempt < 3 && profile == null; attempt++) {
      try {
        final result = await _settings.getSection('profile');
        profile = result['profile'] is Map ? Map<String, dynamic>.from(result['profile'] as Map) : <String, dynamic>{};
      } on PublicEndpointNotExposedException {
        if (attempt < 2) await Future<void>.delayed(const Duration(seconds: 2));
      } catch (_) {
        return false;
      }
    }
    if (profile == null) return false;

    bool isEmpty(dynamic v) => v == null || (v is String && v.trim().isEmpty) || (v is List && v.isEmpty);
    final changes = <String, dynamic>{
      for (final e in wanted.entries)
        if (isEmpty(profile[e.key])) e.key: e.value,
    };

    if (changes.isNotEmpty) {
      try {
        await _settings.postSection('profile', changes);
      } catch (_) {
        // A field the server won't take shouldn't block the rest; try
        // once more field by field and keep whatever sticks.
        var anySaved = false;
        for (final e in changes.entries) {
          try {
            await _settings.postSection('profile', {e.key: e.value});
            anySaved = true;
          } catch (_) {}
        }
        if (!anySaved) return false;
      }
    }
    QuestionnaireStore.clear();
    return true;
  }
}
