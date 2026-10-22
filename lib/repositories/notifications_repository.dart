import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/public_api_client.dart';
import 'profile_repository.dart';

/// An in-app alert, from the real `notifications` table (v2 guide §13
/// "Safety and moderation" section — despite the name, `notifications`
/// is listed there, not under Messaging). Real columns: `id`,
/// `profile_id` (not `user_id`), `kind`, `title`, `description` (not
/// `body`), `read_at` (not a `read` boolean), `created_at`,
/// `updated_at`. [read] is derived from `read_at` for call-site
/// compatibility with the earlier boolean-flag shape.
class AppNotification {
  AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.createdAt,
    this.kind,
    this.readAt,
  });

  final String id;
  final String title;
  final String body;
  final DateTime createdAt;
  final String? kind;
  final DateTime? readAt;

  bool get read => readAt != null;

  factory AppNotification.fromMap(Map<String, dynamic> map) => AppNotification(
        id: map['id'].toString(),
        title: map['title'] as String? ?? '',
        body: (map['description'] ?? '').toString(),
        createdAt: DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now(),
        kind: map['kind'] as String?,
        readAt: DateTime.tryParse(map['read_at']?.toString() ?? ''),
      );
}

/// §11: everything here is already server-driven — the app only reads
/// the `notifications` table and toggles the switches in
/// `notification_preferences`. It never re-implements when a
/// notification should fire. Both tables key on `profiles.id`, not the
/// auth user id, so this now resolves the caller's profile id first —
/// the earlier code filtered on a `user_id` column neither table has.
class NotificationsRepository {
  NotificationsRepository({ProfileRepository? profileRepository, PublicApiClient? apiClient})
      : _profileRepository = profileRepository ?? ProfileRepository(),
        _api = apiClient ?? PublicApiClient();

  final ProfileRepository _profileRepository;
  final PublicApiClient _api;

  /// v3.3 REST list: `GET /notifications?filter=all|unread&limit=50`.
  /// Returns the notifications plus the server's `unread_count`
  /// (for the bell badge).
  Future<({List<AppNotification> items, int unreadCount})> fetchPage({bool unreadOnly = false, int limit = 50}) async {
    final result = await _api.get('/api/public/mobile/notifications',
        query: {'filter': unreadOnly ? 'unread' : 'all', 'limit': '$limit'});
    final raw = result['notifications'];
    final items = raw is List
        ? raw.whereType<Map>().map((m) => AppNotification.fromMap(Map<String, dynamic>.from(m))).toList()
        : <AppNotification>[];
    final unread = result['unread_count'];
    return (items: items, unreadCount: unread is num ? unread.toInt() : items.where((n) => !n.read).length);
  }

  /// `POST /notifications` with action `read` | `unread` | `read_all` |
  /// `unread_all` | `delete`. Always returns the new unread count so the
  /// bell badge can update without another request.
  Future<int> act(String action, {String? id}) async {
    final result = await _api.post('/api/public/mobile/notifications', {'action': action, if (id != null) 'id': id});
    final unread = result['unread_count'];
    return unread is num ? unread.toInt() : 0;
  }

  SupabaseClient get _client => Supabase.instance.client;

  Future<List<AppNotification>> fetchAll() async {
    final myProfileId = await _myProfileIdOrNull();
    if (myProfileId == null) return const [];
    final rows = await _client.from('notifications').select().eq('profile_id', myProfileId).order('created_at', ascending: false);
    return (rows as List).cast<Map<String, dynamic>>().map(AppNotification.fromMap).toList();
  }

  Future<RealtimeChannel?> subscribe(void Function(AppNotification notification) onInsert) async {
    final myProfileId = await _myProfileIdOrNull();
    if (myProfileId == null) return null;
    return _client
        .channel('notifications:$myProfileId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'profile_id',
            value: myProfileId,
          ),
          callback: (payload) => onInsert(AppNotification.fromMap(payload.newRecord)),
        )
        .subscribe();
  }

  Future<void> markRead(String id) async {
    await _client.from('notifications').update({'read_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id);
  }

  /// Fetches the member's `notification_preferences` row as a raw map.
  /// Real columns are fully confirmed in §13 (`notify_*`/`email_*`/
  /// `sms_*` switches keyed by `profile_id`) — Settings still renders
  /// whatever boolean columns come back rather than hard-coding the
  /// list, which is just as correct now and needs no further change.
  Future<Map<String, dynamic>> fetchPreferences() async {
    final myProfileId = await _myProfileIdOrNull();
    if (myProfileId == null) return {};
    final rows = await _client.from('notification_preferences').select().eq('profile_id', myProfileId).limit(1);
    final list = rows as List;
    return list.isEmpty ? {} : Map<String, dynamic>.from(list.first as Map);
  }

  Future<void> updatePreference(String column, bool value) async {
    final myProfileId = await _myProfileIdOrNull();
    if (myProfileId == null) throw StateError('No signed-in user.');
    await _client.from('notification_preferences').update({column: value}).eq('profile_id', myProfileId);
  }

  Future<String?> _myProfileIdOrNull() async {
    if (_client.auth.currentUser == null) return null;
    try {
      return (await _profileRepository.myProfile()).id;
    } catch (_) {
      return null;
    }
  }
}