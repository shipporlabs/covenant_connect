import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/message.dart';
import '../utils/phone_number_filter.dart';

/// Messaging (§2–§4, §7). The database trigger blocking messages without
/// an accepted Pray & Connect, and the one blocking phone numbers, are
/// both server-side authorities — everything client-side here is a
/// courtesy check, never the real gate.
class MessagingRepository {
  SupabaseClient get _client => Supabase.instance.client;

  /// `can_send_message(profile_id)` — check before showing a compose box
  /// at all, so the member never gets to type a message that's guaranteed
  /// to be rejected.
  Future<bool> canSendMessage(String profileId) async {
    final result = await _client.rpc('can_send_message', params: {'profile_id': profileId});
    if (result is bool) return result;
    return result.toString() == 'true';
  }

  Future<List<Message>> fetchMessages(String connectionId) async {
    final rows = await _client
        .from('messages')
        .select()
        .eq('connection_id', connectionId)
        .order('created_at');
    return (rows as List).cast<Map<String, dynamic>>().map(Message.fromMap).toList();
  }

  /// Throws [PhoneNumberBlockedException] client-side before even hitting
  /// the network if the text looks like a phone number, so the member
  /// gets an immediate, friendly explanation. The insert itself is still
  /// subject to the real server-side trigger regardless.
  Future<void> sendMessage({required String connectionId, required String body}) async {
    if (PhoneNumberFilter.containsLikelyPhoneNumber(body)) {
      throw PhoneNumberBlockedException();
    }
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw StateError('No signed-in user.');
    await _client.from('messages').insert({
      'connection_id': connectionId,
      'sender_id': userId,
      'body': body,
    });
  }

  /// Live updates for a single thread — messages, reactions, typing and
  /// presence all ride Realtime per §7; this covers new messages.
  RealtimeChannel subscribeToThread(String connectionId, void Function(Message message) onInsert) {
    return _client
        .channel('messages:$connectionId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'connection_id',
            value: connectionId,
          ),
          callback: (payload) => onInsert(Message.fromMap(payload.newRecord)),
        )
        .subscribe();
  }

  Future<void> react(String messageId, String emoji) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw StateError('No signed-in user.');
    // "One reaction per member per message; changing the emoji updates
    // the row" (§2) — upsert on the (message_id, user_id) pair.
    await _client.from('message_reactions').upsert({
      'message_id': messageId,
      'user_id': userId,
      'emoji': emoji,
    });
  }

  Future<void> report(String messageId, {String? reason}) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw StateError('No signed-in user.');
    await _client.from('message_reports').insert({
      'message_id': messageId,
      'reporter_id': userId,
      if (reason != null) 'reason': reason,
    });
  }
}

class PhoneNumberBlockedException implements Exception {
  @override
  String toString() => PhoneNumberFilter.friendlyMessage;
}
