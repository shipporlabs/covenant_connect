import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/member_profile_detail.dart';
import '../models/profile.dart';
import '../services/public_api_client.dart';

/// Wraps the identity/profile surface from the v2 integration guide's
/// §2 (identity map), §3 (common fetches) and §4 (common writes), plus
/// the confirmed single-profile-view REST endpoint from the v3.1 mobile
/// API guide (`fetchMobileProfile`). Every read/write here goes through
/// the sanctioned functions/endpoints or the member's own row — never a
/// raw cross-member query.
/// `my_profile()` returned nothing: the signed-in account has no
/// profile row yet (new sign-up that hasn't finished onboarding, or a
/// different account than the one that was set up).
class NoProfileRowException implements Exception {
  const NoProfileRowException();
  @override
  String toString() => "Your profile isn't set up yet. Finish the Spotlight questions to get started.";
}

class ProfileRepository {
  ProfileRepository({PublicApiClient? apiClient}) : _api = apiClient ?? PublicApiClient();

  final PublicApiClient _api;

  SupabaseClient get _client => Supabase.instance.client;

  /// `my_profile()` — the signed-in member's own full row. Confirmed in
  /// §3: `select * from my_profile();`.
  Future<Profile> myProfile() async {
    final result = await _client.rpc('my_profile');
    final map = result is List ? (result.isNotEmpty ? result.first : null) : result;
    if (map == null) throw const NoProfileRowException();
    return Profile.fromMap(Map<String, dynamic>.from(map as Map));
  }

  /// `profile_details(_profile_id)` — another member's profile, already
  /// tier-filtered server-side (§5 "Visibility": email/Instagram from
  /// Silver, phone/WhatsApp from Gold, pastor fields never shown).
  /// Contact fields may come back null; that's the backend enforcing the
  /// tier ladder, not a bug.
  ///
  /// **Param name fix (v3.1 mobile API guide):** the real Postgres
  /// function takes `_profile_id` (leading underscore), not `profile_id`
  /// — calling it with the unprefixed name is exactly what produces
  /// `Could not find the function public.profile_details(profile_id)`.
  /// Prefer [fetchMobileProfile] for viewing another member's full
  /// profile screen — it's the confirmed REST endpoint and also returns
  /// connection/permission state this RPC doesn't. This RPC is kept for
  /// the lighter-weight lookups elsewhere (chat list, conversation
  /// header, spark recipients) that just need the profile row.
  Future<Profile> profileDetails(String profileId) async {
    final result = await _client.rpc('profile_details', params: {'_profile_id': profileId});
    final map = result is List ? result.first : result;
    return Profile.fromMap(Map<String, dynamic>.from(map as Map));
  }

  /// `GET /api/public/mobile/profile?id=<profile uuid>` — the confirmed
  /// single-member profile view (v3.1 mobile API guide, "Member profile
  /// (view one person)"). Returns the profile, gallery, shared answers
  /// and connection/permission state all in one call, and **records the
  /// view automatically** server-side — so callers should *not* also
  /// call `SpotlightRepository.recordProfileView`, which would just
  /// double-record it.
  ///
  /// Blocked, hidden or suspended members come back as a plain `404`
  /// from this endpoint, which [PublicApiClient] normally treats as "this
  /// route isn't built yet" — that's the wrong story here, so it's
  /// translated into [ProfileUnavailableException] instead.
  Future<MemberProfileDetail> fetchMobileProfile(String profileId) async {
    try {
      final result = await _api.get('/api/public/mobile/profile', query: {'id': profileId});
      return MemberProfileDetail.fromMap(result);
    } on PublicEndpointNotExposedException {
      throw ProfileUnavailableException();
    }
  }

  /// Direct update to the member's own `profiles` row (§4: "Edit profile
  /// → `update profiles set ... where id = me`"). Row-level security
  /// ("Members can update own profile") enforces this can only ever
  /// touch their own row regardless of the filter used here, but we
  /// still need *some* filter — `user_id = auth.uid()` is what every
  /// other direct-table write in this app uses and avoids an extra
  /// `my_profile()` round trip just to get `id`.
  Future<void> updateMyProfile(Map<String, dynamic> changes) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw StateError('No signed-in user.');
    await _client.from('profiles').update(changes).eq('user_id', userId);
  }

  /// Best-effort presence heartbeat. **Not in the v2 guide's confirmed
  /// function list** (`profiles.last_seen_at` is a real column per §13,
  /// but no function to update it is documented) — §4/§8 aren't claimed
  /// exhaustive, so this is kept as a guess rather than deleted, but
  /// treat a "function does not exist" error as confirmation to remove
  /// it rather than a bug to chase.
  Future<void> touchLastSeen() => _client.rpc('touch_last_seen');

  /// Total Covenant Points available to spend right now (allowance +
  /// purchased balance). Uses `my_credit_wallet()`, confirmed in §3:
  /// `select * from my_credit_wallet();`. Replaces an earlier guess at
  /// a `covenant_points_total()` function that isn't in the v2 guide.
  Future<int> covenantPointsTotal() async {
    final result = await _client.rpc('my_credit_wallet');
    final map = result is List ? (result.isNotEmpty ? result.first : null) : result;
    if (map == null) return 0;
    final wallet = Map<String, dynamic>.from(map as Map);
    final purchased = (wallet['purchased_balance'] as num?)?.toInt() ?? 0;
    final allowance = (wallet['allowance_balance'] as num?)?.toInt() ?? 0;
    return purchased + allowance;
  }
}

/// Thrown by [ProfileRepository.fetchMobileProfile] when the endpoint
/// returns `404` — per the v3.1 guide, that means the member is blocked,
/// hidden or suspended, not that the route is missing. Catch this
/// specifically to show "this profile isn't available" instead of a
/// generic error.
class ProfileUnavailableException implements Exception {
  @override
  String toString() => "This profile isn't available.";
}
