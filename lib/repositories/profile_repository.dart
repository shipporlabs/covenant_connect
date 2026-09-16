import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/profile.dart';

/// Wraps the identity/profile surface from §2 and §4 of the guide.
/// Every read/write here goes through the sanctioned functions or the
/// member's own row — never a raw cross-member query.
class ProfileRepository {
  SupabaseClient get _client => Supabase.instance.client;

  /// `my_profile()` — the signed-in member's own full row.
  Future<Profile> myProfile() async {
    final result = await _client.rpc('my_profile');
    final map = result is List ? (result.isNotEmpty ? result.first : null) : result;
    if (map == null) throw StateError('No profile row yet — has the member confirmed their email?');
    return Profile.fromMap(Map<String, dynamic>.from(map as Map));
  }

  /// `profile_details(profile_id)` — another member's profile, already
  /// tier-filtered server-side. Contact fields may come back null; that's
  /// the backend enforcing the daily ladder, not a bug.
  Future<Profile> profileDetails(String profileId) async {
    final result = await _client.rpc('profile_details', params: {'profile_id': profileId});
    final map = result is List ? result.first : result;
    return Profile.fromMap(Map<String, dynamic>.from(map as Map));
  }

  /// Direct update to the member's own `profiles` row. Row-level security
  /// enforces that this can only ever touch their own row — no `user_id`
  /// filter needs to be (or should be) added client-side.
  Future<void> updateMyProfile(Map<String, dynamic> changes) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw StateError('No signed-in user.');
    await _client.from('profiles').update(changes).eq('user_id', userId);
  }

  /// Presence heartbeat — call on app foreground per §4.
  Future<void> touchLastSeen() => _client.rpc('touch_last_seen');

  /// Gamification score used in a few places in the design (not currently
  /// wired to a specific screen).
  Future<int> covenantPointsTotal() async {
    final result = await _client.rpc('covenant_points_total');
    if (result is int) return result;
    return int.tryParse(result.toString()) ?? 0;
  }
}
