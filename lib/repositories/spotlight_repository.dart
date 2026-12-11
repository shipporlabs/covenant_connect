import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/match_card.dart';
import '../models/members_result.dart';
import '../services/public_api_client.dart';
import '../models/intro_exchange.dart';
import 'home_repository.dart';
import 'profile_repository.dart';

/// Matching & connections. Every number here (daily matches, Pray &
/// Connect count, "who viewed me") must come from live calls — never
/// hard-coded — per the v2 guide's §5 "Rules that will reject a write".
///
/// **The curated match deck and "browse everyone" are now confirmed** by
/// the v3 mobile API guide ("Mobile API v3 (Matches, Members,
/// Checkout)"): `GET /api/public/mobile/matches` and
/// `GET /api/public/mobile/members`. Both replace the earlier
/// `spotlight_candidates()`/`spotlight_candidate_details()`/
/// `spotlight_resolve_candidate()` RPCs, which never appeared in either
/// guide's function lists and are removed here — the v3 guide is
/// explicit: "Don't try to rebuild them from raw tables. Call these
/// endpoints instead." Both endpoints return a real `profiles.id`
/// directly on every row (`id`), so there's no more opaque
/// "candidate key" indirection or resolve-before-viewing step — opening
/// a profile is just `ProfileRepository.profileDetails(id)`.
///
/// Everything below this point is confirmed against the v2 guide's §13
/// table reference — the previous version of this file had
/// `connection_requests`, `warm_intro_requests`, `saved_matches`,
/// `profile_likes` and `profile_views` all keyed on the wrong columns
/// (guessed before the real schema was available).
class SpotlightRepository {
  SpotlightRepository({ProfileRepository? profileRepository, PublicApiClient? apiClient, HomeRepository? homeRepository})
      : _profileRepository = profileRepository ?? ProfileRepository(),
        _api = apiClient ?? PublicApiClient(),
        _home = homeRepository ?? HomeRepository();

  // ignore: unused_field
  final ProfileRepository _profileRepository;
  final PublicApiClient _api;
  final HomeRepository _home;

  /// v3.6: `me.id` from `GET /home` (not the sign-in id).
  Future<String> _myProfileId() async => (await _home.me()).me.id;

  /// v3.6 §4.3: saved_matches stores MD5 (lower-case hex) of the profile id.
  static String candidateKey(String profileId) => md5.convert(utf8.encode(profileId)).toString();

  /// "New set" on the Matches tab (v3.6 §3.1): a fresh seed for today.
  static void newDailySeed() {
    _seed = Random().nextDouble();
    final now = DateTime.now();
    _seedDay = '${now.year}-${now.month}-${now.day}';
  }

  SupabaseClient get _client => Supabase.instance.client;

  /// Today's match deck — `GET /api/public/mobile/matches` (v3.4).
  ///
  /// [filters] outside the member's plan are ignored server-side and
  /// come back in `MatchesResult.filtersLocked`. Locking is decided
  /// before filters, so the same people stay unlocked however the
  /// member filters.
  ///
  /// [seed] (0–1) keeps the deck stable on refresh. When omitted, one
  /// seed per calendar day is used for the whole app session, so Home's
  /// preview and the Matches tab show the same deck in the same order.
  Future<MatchesResult> fetchMatches({double? seed, MatchFilters filters = MatchFilters.empty}) async {
    final query = <String, String>{
      'seed': (seed ?? dailySeed()).toString(),
      ...filters.toQuery(),
    };
    final result = await _api.get('/api/public/mobile/matches', query: query);
    return MatchesResult.fromMap(result);
  }

  static String? _seedDay;
  static double? _seed;

  /// One random seed per local calendar day, kept in memory.
  static double dailySeed() {
    final now = DateTime.now();
    final day = '${now.year}-${now.month}-${now.day}';
    if (_seedDay != day || _seed == null) {
      _seedDay = day;
      _seed = Random().nextDouble();
    }
    return _seed!;
  }

  /// "Browse everyone" — confirmed shape (v3 guide):
  /// `GET /api/public/mobile/members`. Filters the member's plan doesn't
  /// include come back in the result's `ignoredFilters` rather than
  /// erroring, so the UI can show a lock icon on those controls instead
  /// of silently dropping the member's choice.
  Future<MembersResult> fetchMembers({
    int page = 1,
    int pageSize = 20,
    String? search,
    String? gender,
    String? goal,
    String? denomination,
    String? location,
    String? timeline,
    String? faithLevel,
    int? ageMin,
    int? ageMax,
    bool? verified,
  }) async {
    final query = <String, String>{
      'page': page.toString(),
      'page_size': pageSize.toString(),
      if ((search ?? '').isNotEmpty) 'search': search!,
      if (gender != null) 'gender': gender,
      if (goal != null) 'goal': goal,
      if (denomination != null) 'denomination': denomination,
      if (location != null) 'location': location,
      if (timeline != null) 'timeline': timeline,
      if (faithLevel != null) 'faith_level': faithLevel,
      if (ageMin != null) 'age_min': ageMin.toString(),
      if (ageMax != null) 'age_max': ageMax.toString(),
      if (verified == true) 'verified': 'true',
    };
    final result = await _api.get('/api/public/mobile/members', query: query);
    return MembersResult.fromMap(result);
  }

  // Another member's full gallery — confirmed by the v3 guide to still
  // go through `rpc('profile_media_for', { _profile_id })` rather than
  // reading `profile_media` directly ("it only returns your own
  // files"). `MediaRepository.profileMediaFor` already calls this RPC;
  // noted here since the v3 guide calls it out specifically alongside
  // matches/members.

  /// Live quota meter: how many Pray & Connect requests are left today.
  /// Confirmed in §5: "`connect_usage()` returns used, limit and bonus".
  /// Daily limits by tier: Seeker 3, Silver 10, Gold 15, Platinum
  /// unlimited; `extra_connect` boosts add up to five more a day.
  Future<Map<String, dynamic>> connectUsage() async {
    final result = await _client.rpc('connect_usage');
    // PostgREST/RPC can come back as `[]` instead of `{}` for an empty
    // result (same shape surprise already fixed once in
    // `MemberProfileDetail.fromMap`) — a bare `as Map` then throws
    // "type 'List<dynamic>' is not a subtype of type 'Map<dynamic,
    // dynamic>'", which is exactly the crash reported on the Home
    // screen. Guard with `is Map` and fall back to an empty map (shown
    // as "0 of 0 left" by `_extractInt`) instead of crashing.
    final row = result is List ? (result.isNotEmpty ? result.first : null) : result;
    return row is Map ? Map<String, dynamic>.from(row) : <String, dynamic>{};
  }

  /// v3.6 §2.2: `{ profile_id, tier, used_today, daily_limit, bonus,
  /// unlimited }`. `daily_limit` already includes bonus requests.
  Future<ConnectUsage> fetchConnectUsage() async => ConnectUsage.fromMap(await connectUsage());

  /// Confirmed in §5: "`connect_daily_limit(me)` returns just the
  /// limit." — takes **my own** profile id, not a target's.
  Future<Map<String, dynamic>> connectDailyLimit(String myProfileId) async {
    final result = await _client.rpc('connect_daily_limit', params: {'profile_id': myProfileId});
    // Same defensive cast as `connectUsage` above — don't let an
    // empty-list response crash this.
    final row = result is List ? (result.isNotEmpty ? result.first : null) : result;
    return row is Map ? Map<String, dynamic>.from(row) : <String, dynamic>{};
  }

  /// "Pray & Connect". `connection_requests` keys on `requester_id` /
  /// `addressee_id` (profile ids) per §13 — corrected from an earlier
  /// guess of `requester_profile_id` / `target_profile_id`. One open
  /// request per pair; the daily-quota trigger enforces itself
  /// server-side, so a failed insert should surface the backend's error
  /// rather than a client guess (§5 "Pray & Connect").
  Future<void> sendConnectionRequest(String targetProfileId) async {
    // v3.6 §4.2: requester is me.id from /home, with the standard note.
    final home = await _home.me();
    final myName = (home.me.name ?? '').trim();
    await _client
        .from('connection_requests')
        .insert({
          'requester_id': home.me.id,
          'addressee_id': targetProfileId,
          'note': '${myName.isEmpty ? 'A member' : myName} would love to pray and connect with you.',
        })
        .select('id')
        .single();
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
    final myProfileId = await _myProfileId();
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
  /// v3.7 §3.2. Returns the new request. 23505 → [AlreadyRequestedException].
  Future<WarmIntroRequest> requestWarmIntro(String candidateProfileId, {String? note}) async {
    final myProfileId = await _myProfileId();
    final trimmed = note?.trim() ?? '';
    try {
      final row = await _client
          .from('warm_intro_requests')
          .insert({
            'requester_profile_id': myProfileId,
            'candidate_profile_id': candidateProfileId,
            'note': trimmed.isEmpty ? null : trimmed,
          })
          .select('*')
          .single();
      return WarmIntroRequest.fromMap(Map<String, dynamic>.from(row));
    } on PostgrestException catch (e) {
      if (e.code == '23505') throw const AlreadyRequestedException();
      rethrow;
    }
  }

  /// v3.7 §3.1(a): my latest warm intro request for this member, if any.
  Future<WarmIntroRequest?> latestWarmIntro(String candidateProfileId) async {
    final myProfileId = await _myProfileId();
    final row = await _client
        .from('warm_intro_requests')
        .select('*')
        .eq('requester_profile_id', myProfileId)
        .eq('candidate_profile_id', candidateProfileId)
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    return row == null ? null : WarmIntroRequest.fromMap(Map<String, dynamic>.from(row));
  }

  /// True while an open (not closed/declined) request exists.
  Future<bool> hasWarmIntro(String candidateProfileId) async =>
      (await latestWarmIntro(candidateProfileId))?.isOpen ?? false;

  // --- Covenant Points (v3.7 §5) ---

  /// `rpc('my_credit_wallet')` → `[{ total, ... }]`.
  Future<int> myPoints() async {
    final raw = await _client.rpc('my_credit_wallet');
    final row = raw is List ? (raw.isNotEmpty ? raw.first : null) : raw;
    return row is Map ? ((row['total'] as num?)?.toInt() ?? 0) : 0;
  }

  Future<List<Boost>> myBoosts() async {
    final raw = await _client.rpc('my_boosts');
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((m) => Boost.fromMap(Map<String, dynamic>.from(m))).toList();
  }

  /// v3.7 §3.3: `buy_boost(_kind: 'intro_priority')` — 100 Points, 14 days.
  Future<void> buyBoost(String kind) async {
    await _client.rpc('buy_boost', params: {'_kind': kind});
  }

  /// v3.7 §2.3: everyone I've sent a request to or received one from,
  /// keyed by their profile id → status (pending/accepted/declined).
  Future<Map<String, String>> myConnectionStates() async {
    final me = await _myProfileId();
    final rows = await _client
        .from('connection_requests')
        .select('addressee_id, requester_id, status')
        .or('requester_id.eq.$me,addressee_id.eq.$me');
    final out = <String, String>{};
    for (final r in (rows as List).whereType<Map>()) {
      final other = r['requester_id']?.toString() == me ? r['addressee_id']?.toString() : r['requester_id']?.toString();
      if (other != null) out[other] = (r['status'] ?? 'pending').toString();
    }
    return out;
  }

  /// v3.6 §4.3 Save. A duplicate (23505) counts as already saved.
  Future<void> saveMatch(String profileId) async {
    final myProfileId = await _myProfileId();
    try {
      await _client.from('saved_matches').insert({'profile_id': myProfileId, 'candidate_key': candidateKey(profileId)});
    } on PostgrestException catch (e) {
      if (e.code != '23505') rethrow;
    }
  }

  Future<void> unsaveMatch(String profileId) async {
    final myProfileId = await _myProfileId();
    await _client.from('saved_matches').delete().eq('profile_id', myProfileId).eq('candidate_key', candidateKey(profileId));
  }

  /// Keys of everyone I've saved — compare with [candidateKey].
  Future<Set<String>> savedKeys() async {
    final myProfileId = await _myProfileId();
    final rows = await _client.from('saved_matches').select('candidate_key').eq('profile_id', myProfileId);
    return {for (final r in (rows as List)) (r as Map)['candidate_key'].toString()};
  }

  // --- Contact Exchange (v3.6 §4.5) ---

  Future<PhoneExchange?> phoneExchangeFor(String partnerId) async =>
      PhoneExchange.fromRpc(await _client.rpc('phone_exchange_for', params: {'_partner_id': partnerId}));

  Future<void> requestPhoneExchange(String partnerId) async {
    await _client.rpc('request_phone_exchange', params: {'_partner_id': partnerId});
  }

  /// Returns "accepted" or "declined".
  Future<String> respondPhoneExchange(String exchangeId, {required bool accept}) async {
    final r = await _client.rpc('respond_phone_exchange', params: {'_id': exchangeId, '_accept': accept});
    return (r ?? (accept ? 'accepted' : 'declined')).toString();
  }

  Future<void> revokePhoneExchange(String exchangeId) async {
    await _client.rpc('revoke_phone_exchange', params: {'_id': exchangeId});
  }

  /// `profile_likes` keys on `liker_id` / `liked_id` — **profile ids**,
  /// not auth user ids (§13; corrected from an earlier `user_id`
  /// guess that would have inserted the wrong kind of id entirely).
  Future<void> likeProfile(String targetProfileId) async {
    final myProfileId = await _myProfileId();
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
      final myProfileId = await _myProfileId();
      await _client.from('profile_views').insert({'viewer_id': myProfileId, 'viewed_id': targetProfileId});
    } catch (_) {
      // Best-effort — never let a view-tracking failure surface to the
      // member looking at someone's profile.
    }
  }

  /// `GET /share?type=member&id=<profile id>` (v3.3 §3). Returns the web
  /// `url`, the in-app `app_url`, and `title`/`text` for a share sheet.
  Future<({String url, String title, String text})> shareLink(String profileId, {String type = 'member'}) async {
    final r = await _api.get('/api/public/mobile/share', query: {'type': type, 'id': profileId});
    return (
      url: (r['url'] ?? '').toString(),
      title: (r['title'] ?? 'Covenant Connect').toString(),
      text: (r['text'] ?? '').toString(),
    );
  }

  /// `GET /match-report` → allowed reasons.
  Future<List<String>> reportReasons() async {
    try {
      final r = await _api.get('/api/public/mobile/match-report');
      final raw = r['reasons'];
      if (raw is List && raw.isNotEmpty) return raw.map((e) => e.toString()).toList();
    } catch (_) {}
    return const ['fake_profile', 'inappropriate', 'harassment', 'scam', 'underage', 'other'];
  }

  /// `POST /match-report`. Staff are alerted automatically; [alsoBlock]
  /// blocks the member in the same call.
  Future<bool> reportMember(String profileId, String reason, {String? detail, bool alsoBlock = false}) async {
    final r = await _api.post('/api/public/mobile/match-report', {
      'profile_id': profileId,
      'reason': reason,
      if (detail != null && detail.trim().isNotEmpty) 'detail': detail.trim(),
      'also_block': alsoBlock,
    });
    return r['blocked'] == true;
  }
}

/// v3.6 §2.2 Pray & Connect meter.
class ConnectUsage {
  const ConnectUsage({this.usedToday = 0, this.dailyLimit = 0, this.unlimited = false, this.tier});
  final int usedToday;
  final int dailyLimit;
  final bool unlimited;
  final String? tier;

  int get left {
    final l = dailyLimit - usedToday;
    return l < 0 ? 0 : l;
  }

  /// "14 of 20 left" or "Unlimited".
  String get label => unlimited ? 'Unlimited' : '$left of $dailyLimit left';

  bool get exhausted => !unlimited && dailyLimit > 0 && left == 0;

  factory ConnectUsage.fromMap(Map<String, dynamic> m) {
    int n(String k) => (m[k] as num?)?.toInt() ?? 0;
    return ConnectUsage(
      usedToday: n('used_today'),
      dailyLimit: n('daily_limit'),
      unlimited: m['unlimited'] == true,
      tier: m['tier']?.toString(),
    );
  }
}

/// 23505 on warm_intro_requests.
class AlreadyRequestedException implements Exception {
  const AlreadyRequestedException();
  @override
  String toString() => 'You already have an open warm intro request for this member.';
}

/// v3.7 §3.3 / §4.2: the server's "not enough credits" message, in the
/// app's words.
String pointsErrorMessage(Object error, String fallback) {
  final m = error.toString();
  if (m.contains('enough credits')) return 'You do not have enough Covenant Points. Top up to continue.';
  return fallback;
}
