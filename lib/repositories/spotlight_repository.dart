import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/spotlight_candidate.dart';
import 'profile_repository.dart';

/// Matching & connections. Every number here (daily matches, Pray &
/// Connect count, "who viewed me") must come from live calls — never
/// hard-coded — per the v2 guide's §5 "Rules that will reject a write".
///
/// **Not confirmed against the v2 guide:** `spotlight_candidates()`,
/// `spotlight_candidate_details()` and `spotlight_resolve_candidate()`
/// (used below for the curated match deck) don't appear anywhere in the
/// v2 guide's §3/§4/§8 function lists, even though the guide says it was
/// "generated from the live database and running code" and is meant to
/// match the system "as it is today". That's not proof they're gone —
/// §3/§4 aren't claimed to be an exhaustive RPC catalog — but it's worth
/// confirming with the team before relying on them further. The v2 guide
/// does confirm a `featured_members` table ("Members promoted on the
/// Spotlight surface", §13 "Discovery and connection") as a public,
/// directly-readable alternative; if the RPCs turn out to be gone, that
/// table plus `profile_likes`/`profile_views`/`connection_requests` is
/// almost certainly the new shape of this screen.
///
/// Everything below this point **is** confirmed against the v2 guide's
/// §13 table reference and has been corrected accordingly — the previous
/// version of this file had `connection_requests`, `warm_intro_requests`,
/// `saved_matches`, `profile_likes` and `profile_views` all keyed on the
/// wrong columns (guessed before the real schema was available).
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

  /// Live quota meter: how many Pray & Connect requests are left today.
  /// Confirmed in §5: "`connect_usage()` returns used, limit and bonus".
  /// Daily limits by tier: Seeker 3, Silver 10, Gold 15, Platinum
  /// unlimited; `extra_connect` boosts add up to five more a day.
  Future<Map<String, dynamic>> connectUsage() async {
    final result = await _client.rpc('connect_usage');
    return Map<String, dynamic>.from(result as Map);
  }

  /// Confirmed in §5: "`connect_daily_limit(me)` returns just the
  /// limit." — takes **my own** profile id, not a target's.
  Future<Map<String, dynamic>> connectDailyLimit(String myProfileId) async {
    final result = await _client.rpc('connect_daily_limit', params: {'profile_id': myProfileId});
    return Map<String, dynamic>.from(result as Map);
  }

  /// "Pray & Connect". `connection_requests` keys on `requester_id` /
  /// `addressee_id` (profile ids) per §13 — corrected from an earlier
  /// guess of `requester_profile_id` / `target_profile_id`. One open
  /// request per pair; the daily-quota trigger enforces itself
  /// server-side, so a failed insert should surface the backend's error
  /// rather than a client guess (§5 "Pray & Connect").
  Future<void> sendConnectionRequest(String targetProfileId) async {
    final myProfileId = await _profileRepository.myProfile().then((p) => p.id);
    await _client.from('connection_requests').insert({
      'requester_id': myProfileId,
      'addressee_id': targetProfileId,
      'status': 'pending',
    });
  }

  /// Only the addressee may accept/decline (§4, §13 access rule "Respond
  /// to connection requests").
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
        .or('requester_id.eq.$myProfileId,addressee_id.eq.$myProfileId');
    return (rows as List).cast<Map<String, dynamic>>();
  }

  /// "Seek warm intro" — asks a Journey Advisor to reach out on the
  /// member's behalf instead of a direct Pray & Connect.
  /// `warm_intro_requests` keys the other party as `candidate_profile_id`
  /// per §13, not `target_profile_id`.
  Future<void> requestWarmIntro(String candidateProfileId, {String? note}) async {
    final myProfileId = await _profileRepository.myProfile().then((p) => p.id);
    await _client.from('warm_intro_requests').insert({
      'requester_profile_id': myProfileId,
      'candidate_profile_id': candidateProfileId,
      if (note != null) 'note': note,
    });
  }

  /// Bookmarks a Spotlight candidate. `saved_matches` (§13) keys on
  /// `profile_id` (me) + `candidate_key` (text) — there's no target
  /// profile-id column, so this stores whatever identifier the caller
  /// has (a `SpotlightCandidate.key`, or a plain profile id when that's
  /// all that's on hand) in `candidate_key`. Either is a valid opaque
  /// string for this column; a real profile id just means the saved
  /// entry can't later be resolved back through
  /// `spotlight_candidate_details()`, only `profile_details()`.
  Future<void> saveMatch(String candidateKeyOrProfileId) async {
    final myProfileId = await _profileRepository.myProfile().then((p) => p.id);
    await _client.from('saved_matches').insert({
      'profile_id': myProfileId,
      'candidate_key': candidateKeyOrProfileId,
    });
  }

  /// `profile_likes` keys on `liker_id` / `liked_id` — **profile ids**,
  /// not auth user ids (§13; corrected from an earlier `user_id`
  /// guess that would have inserted the wrong kind of id entirely).
  Future<void> likeProfile(String targetProfileId) async {
    final myProfileId = await _profileRepository.myProfile().then((p) => p.id);
    await _client.from('profile_likes').insert({'liker_id': myProfileId, 'liked_id': targetProfileId});
  }

  /// Records that the member viewed this profile — feeds the other
  /// member's tier-gated "Who viewed me" (§5 "Viewer reveals": Seeker 3,
  /// Silver 15, Gold 50, Platinum unlimited). `profile_views` keys on
  /// `viewer_id` / `viewed_id` — **profile ids**, corrected from a mix
  /// of auth user id (`viewer_id`) and target profile id (`profile_id`).
  /// Fire-and-forget from the member profile screen's initState.
  Future<void> recordProfileView(String targetProfileId) async {
    try {
      final myProfileId = await _profileRepository.myProfile().then((p) => p.id);
      await _client.from('profile_views').insert({'viewer_id': myProfileId, 'viewed_id': targetProfileId});
    } catch (_) {
      // Best-effort — never let a view-tracking failure surface to the
      // member looking at someone's profile.
    }
  }
}
