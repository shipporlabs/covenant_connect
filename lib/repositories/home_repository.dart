import '../models/profile.dart';
import '../services/public_api_client.dart';

/// Result of `GET /api/public/mobile/home` (v3.3 mobile API guide §1).
///
/// Replaces reading the `profiles` table (or `my_profile()`) for the Home
/// screen. Those returned `{}` / `[]` because the member row is keyed by
/// `profiles.id`, not the sign-in id. This endpoint always returns `me` as
/// ONE object, plus unread/pending counts and the Points balance, in one
/// round trip.
class HomeData {
  HomeData({
    required this.me,
    this.unreadMessages = 0,
    this.unreadNotifications = 0,
    this.pendingRequests = 0,
    this.pointsBalance = 0,
  });

  final Profile me;
  final int unreadMessages;
  final int unreadNotifications;
  final int pendingRequests;
  final int pointsBalance;

  static int _int(dynamic v) => v is num ? v.toInt() : 0;

  factory HomeData.fromMap(Map<String, dynamic> map) {
    final me = map['me'];
    if (me is! Map) throw const HomeNoProfileException();
    final counts = map['counts'] is Map ? Map<String, dynamic>.from(map['counts'] as Map) : <String, dynamic>{};
    return HomeData(
      me: Profile.fromMap(Map<String, dynamic>.from(me)),
      unreadMessages: _int(counts['unread_messages']),
      unreadNotifications: _int(counts['unread_notifications']),
      pendingRequests: _int(counts['pending_requests']),
      pointsBalance: _int(map['points_balance']),
    );
  }
}

/// `404 { code: "no_profile" }` means the member hasn't finished sign-up,
/// so send them to onboarding rather than showing an error.
class HomeNoProfileException implements Exception {
  const HomeNoProfileException();
  @override
  String toString() => 'Finish setting up your profile to continue.';
}

class HomeRepository {
  HomeRepository({PublicApiClient? apiClient}) : _api = apiClient ?? PublicApiClient();
  final PublicApiClient _api;

  Future<HomeData> fetchHome() async {
    try {
      final result = await _api.get('/api/public/mobile/home');
      final home = HomeData.fromMap(result);
      _cached = home;
      return home;
    } on PublicEndpointNotExposedException {
      // 404 `no_profile` arrives as a plain 404 through PublicApiClient.
      throw const HomeNoProfileException();
    }
  }

  static HomeData? _cached;

  /// v3.6 §1: "<my profile id> is me.id from GET /home. It is not the
  /// sign-in user id." Cached after the first call this session.
  Future<HomeData> me() async => _cached ?? await fetchHome();

  /// Forget the cached member (call on sign-out).
  static void clearCache() => _cached = null;
}
