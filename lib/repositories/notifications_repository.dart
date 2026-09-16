import 'package:supabase_flutter/supabase_flutter.dart';

class AppNotification {
  AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.createdAt,
    this.read = false,
  });

  final String id;
  final String title;
  final String body;
  final DateTime createdAt;
  final bool read;

  factory AppNotification.fromMap(Map<String, dynamic> map) => AppNotification(
        id: map['id'].toString(),
        title: map['title'] as String? ?? '',
        body: map['body'] as String? ?? '',
        createdAt: DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now(),
        read: map['read'] as bool? ?? false,
      );
}

/// §7: everything here is already server-driven — the app only reads
/// the `notifications` table and toggles the switches in
/// `notification_preferences`. It never re-implements when a
/// notification should fire.
class NotificationsRepository {
  SupabaseClient get _client => Supabase.instance.client;

  Future<List<AppNotification>> fetchAll() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return [];
    final rows = await _client
        .from('notifications')
        .select()
        .eq('user_id', userId)
        .order('created_at', ascending: false);
    return (rows as List).cast<Map<String, dynamic>>().map(AppNotification.fromMap).toList();
  }

  RealtimeChannel subscribe(void Function(AppNotification notification) onInsert) {
    final userId = _client.auth.currentUser?.id;
    return _client
        .channel('notifications:$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (payload) => onInsert(AppNotification.fromMap(payload.newRecord)),
        )
        .subscribe();
  }

  Future<void> markRead(String id) async {
    await _client.from('notifications').update({'read': true}).eq('id', id);
  }

  /// Fetches the member's `notification_preferences` row as a raw map.
  /// The exact boolean columns aren't listed in the integration guide
  /// beyond "per-event email/in-app switches plus the master
  /// `email_enabled` switch and preferred `email_address`" — Settings
  /// renders whatever boolean columns actually come back rather than
  /// hard-coding names, so this keeps working once you confirm the real
  /// column list against `src/integrations/supabase/types.ts`.
  Future<Map<String, dynamic>> fetchPreferences() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return {};
    final rows = await _client.from('notification_preferences').select().eq('user_id', userId).limit(1);
    final list = rows as List;
    return list.isEmpty ? {} : Map<String, dynamic>.from(list.first as Map);
  }

  Future<void> updatePreference(String column, bool value) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw StateError('No signed-in user.');
    await _client.from('notification_preferences').update({column: value}).eq('user_id', userId);
  }
}
