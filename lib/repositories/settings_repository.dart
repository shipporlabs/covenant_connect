import '../services/public_api_client.dart';

/// `GET/POST /api/public/mobile/settings/<section>` — the confirmed v3.2
/// mobile API guide's "Profile & Settings (screens 45–61)" surface. One
/// generic repository rather than one per section, since every section
/// shares the same shape (`GET` reads it, `POST` saves it) and the guide
/// lists the sections as data, not as distinct endpoints:
///
/// `home`, `profile`, `media`, `verification`, `match`, `visibility`,
/// `notifications`, `blocked`, `billing`, `points`, `report`,
/// `delete-account`.
///
/// A section name the server doesn't recognize comes back `404 "Unknown
/// section"` per the guide's own troubleshooting note — that's a typo in
/// the section string, not a missing feature, so it's surfaced as-is
/// rather than caught and reinterpreted.
class SettingsRepository {
  SettingsRepository({PublicApiClient? apiClient}) : _api = apiClient ?? PublicApiClient();

  final PublicApiClient _api;

  Future<Map<String, dynamic>> getSection(String section) {
    return _api.get('/api/public/mobile/settings/$section');
  }

  Future<Map<String, dynamic>> postSection(String section, Map<String, dynamic> body) {
    return _api.post('/api/public/mobile/settings/$section', body);
  }

  // --- Thin, section-specific convenience wrappers -------------------

  /// `home` — profile summary, `completion {percent, missing}`, plan,
  /// points, verification, visible. This replaces the client-computed
  /// "profile completeness" percentage the Profile & Settings screen
  /// used to estimate from whichever `Profile` fields happened to be
  /// non-null — the server now has the real figure (and tells you what's
  /// still missing).
  Future<Map<String, dynamic>> fetchHome() => getSection('home');

  /// `blocked` — the list of blocked members. This is the endpoint the
  /// Profile & Settings screen's "Blocked members" row used to say
  /// didn't exist; it does now.
  Future<Map<String, dynamic>> fetchBlocked() => getSection('blocked');

  Future<void> setBlocked(String profileId, {required bool blocked}) =>
      postSection('blocked', {'action': blocked ? 'block' : 'unblock', 'profile_id': profileId});

  /// `billing` — tier, subscription, invoices (each with a 1-hour
  /// `pdf_url`). Paying still goes through `MembershipRepository`'s
  /// `POST /checkout`, per the guide's own "use `POST /checkout` to pay"
  /// note for this section.
  Future<Map<String, dynamic>> fetchBilling() => getSection('billing');

  /// `points` — wallet, monthly_allowance, active_benefits, unlocks
  /// (cost/label/blurb), bundles, activity. `?limit=` on activity isn't
  /// expressible through the generic `getSection`, so callers that need
  /// it hit `getSection('points')` directly with a query — the guide
  /// doesn't actually show `limit` as a query *param* on the section GET
  /// itself, just mentions it exists, so this is left as the plain
  /// section fetch pending confirmation of the exact param name.
  Future<Map<String, dynamic>> fetchPoints() => getSection('points');

  Future<Map<String, dynamic>> spendPoints(String kind, {String? targetId}) =>
      postSection('points', {'kind': kind, if (targetId != null) 'target_id': targetId});

  /// `visibility` — `{ spotlight_public: bool }`.
  Future<Map<String, dynamic>> fetchVisibility() => getSection('visibility');

  Future<void> setSpotlightPublic(bool value) => postSection('visibility', {'spotlight_public': value});

  /// `verification` — latest request status. `{note?}` starts a new one.
  Future<Map<String, dynamic>> fetchVerification() => getSection('verification');

  @Deprecated('Retired in v4.4 (410 moved) — use VerificationRepository.')
  Future<void> startVerification({String? note}) => postSection('verification', {if (note != null) 'note': note});

  /// `match` — `match_age_min`/`match_age_max` (18–99).
  Future<Map<String, dynamic>> fetchMatchPreferences() => getSection('match');

  Future<void> updateMatchPreferences({required int ageMin, required int ageMax}) =>
      postSection('match', {'match_age_min': ageMin, 'match_age_max': ageMax});

  /// `report` — `{profile_id, reason, detail?}`. Not the same as a
  /// per-message report (`MessagingRepository.report`), which reports a
  /// single message rather than a member in general.
  Future<void> reportMember(String profileId, {required String reason, String? detail}) =>
      postSection('report', {'profile_id': profileId, 'reason': reason, if (detail != null) 'detail': detail});

  /// `delete-account` — `{action:"request", confirm:"DELETE", reason?}`
  /// or `{action:"cancel"}`. This replaces the earlier
  /// `AuthRepository.requestAccountDeletion()`, which inserted directly
  /// into an `account_deletion_requests` table — the guide now confirms
  /// this goes through the settings endpoint instead.
  Future<Map<String, dynamic>> fetchDeleteAccountRequests() => getSection('delete-account');

  Future<void> requestAccountDeletion({String? reason}) =>
      postSection('delete-account', {'action': 'request', 'confirm': 'DELETE', if (reason != null) 'reason': reason});

  Future<void> cancelAccountDeletion() => postSection('delete-account', {'action': 'cancel'});
}
