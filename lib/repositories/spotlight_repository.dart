import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/spotlight_candidate.dart';
import 'profile_repository.dart';

/// Matching & connections (§2–§4). Every number here (daily matches,
/// Pray & Connect count, "who viewed me") must come from these live
/// calls — the guide is explicit: "Never hard-code these numbers."
///
/// Column-naming assumption used throughout this file:
/// `connection_requests` and `warm_intro_requests` reference **profile
/// ids** on both sides (`requester_profile_id` / `target_profile_id`),
/// matching the `profile_id` parameter used throughout §4's functions,
/// with row-level security joining through `profiles.user_id =
/// auth.uid()` rather than storing the auth id directly. `saved_matches`,
/// `profile_likes` and `profile_views` are simpler member-owned tables
/// and are assumed to key on the acting member's own `user_id`. Verify
/// both conventions against `src/integrations/supabase/types.ts` and
/// adjust the map keys below — nothing outside this file depends on them.
class SpotlightRepository {
  SpotlightRepository({ProfileRepository? profileRepository})
      : _profileRepository = profileRepository ?? ProfileRepository();

  final ProfileRepository _profileRepository;

  SupabaseClient get _client => Supabase.instance.client;

  Future<List<SpotlightCandidate>> spotlightCandidates() async {
    final result = await _client.rpc('spotlight_candidates');
    final rows = (result as List).cast<Map<String, dynamic>>();
    return rows.map(SpotlightCandidate.fromMap).toList();
  }

  Future<SpotlightCandidate> candidateDetails(String key) async {
    final result = await _client.rpc('spotlight_candidate_details', params: {'key': key});
    final map = result is List ? result.first : result;
    return SpotlightCandidate.fromMap(Map<String, dynamic>.from(map as Map));
  }

  /// Progressively "resolves" (reveals) a candidate — call this when the
  /// member takes an action that should unlock more detail, per whatever
  /// UX moment the backend expects it at (e.g. opening the profile).
  Future<void> resolveCandidate(String key) => _client.rpc('spotlight_resolve_candidate', params: {'key': key});

  /// Live quota meter: how many matches/connects/views are left today.
  Future<Map<String, dynamic>> connectUsage() async {
    final result = await _client.rpc('connect_usage');
    return Map<String, dynamic>.from(result as Map);
  }

  Future<Map<String, dynamic>> connectDailyLimit(String profileId) async {
    final result = await _client.rpc('connect_daily_limit', params: {'profile_id': profileId});
    return Map<String, dynamic>.from(result as Map);
  }

  /// "Pray & Connect" — the row's status starts pending; the trigger
  /// enforces the daily quota server-side, so a failed insert here
  /// should surface the backend's error rather than a client guess.
  Future<void> sendConnectionRequest(String targetProfileId) async {
    final myProfileId = await _profileRepository.myProfile().then((p) => p.id);
    await _client.from('connection_requests').insert({
      'requester_profile_id': myProfileId,
      'target_profile_id': targetProfileId,
      'status': 'pending',
    });
  }

  Future<void> respondToConnectionRequest(String requestId, {required bool accept}) async {
    await _client
        .from('connection_requests')
        .update({'status': accept ? 'accepted' : 'declined'}).eq('id', requestId);
  }

  /// Every accepted connection the member is part of, on either side —
  /// this is what backs the Chats tab's thread list. Returns the raw
  /// rows; ChatListScreen resolves the "other party" profile per row.
  Future<List<Map<String, dynamic>>> myAcceptedConnections() async {
    final myProfileId = await _profileRepository.myProfile().then((p) => p.id);
    final rows = await _client
        .from('connection_requests')
        .select()
        .eq('status', 'accepted')
        .or('requester_profile_id.eq.$myProfileId,target_profile_id.eq.$myProfileId');
    return (rows as List).cast<Map<String, dynamic>>();
  }

  /// "Seek warm intro" — asks a Journey Advisor to reach out on the
  /// member's behalf instead of a direct Pray & Connect.
  Future<void> requestWarmIntro(String targetProfileId, {String? note}) async {
    final myProfileId = await _profileRepository.myProfile().then((p) => p.id);
    await _client.from('warm_intro_requests').insert({
      'requester_profile_id': myProfileId,
      'target_profile_id': targetProfileId,
      if (note != null) 'note': note,
    });
  }

  Future<void> saveMatch(String profileId) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw StateError('No signed-in user.');
    await _client.from('saved_matches').insert({'user_id': userId, 'profile_id': profileId});
  }

  Future<void> likeProfile(String profileId) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw StateError('No signed-in user.');
    await _client.from('profile_likes').insert({'user_id': userId, 'profile_id': profileId});
  }

  /// Records that the member viewed this profile — feeds the other
  /// member's tier-gated "Who viewed me". Fire-and-forget from the
  /// member profile screen's initState.
  Future<void> recordProfileView(String profileId) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    await _client.from('profile_views').insert({'viewer_id': userId, 'profile_id': profileId});
  }
}
