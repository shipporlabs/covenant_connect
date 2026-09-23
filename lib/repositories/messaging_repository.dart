import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/message.dart';
import '../utils/phone_number_filter.dart';
import 'profile_repository.dart';

/// Messaging (v2 guide §5 "Messaging", §13 "Messaging" tables). The
/// database triggers blocking messages without an accepted Pray &
/// Connect, and blocking phone numbers, are both server-side authorities
/// — everything client-side here is a courtesy check, never the real
/// gate.
///
/// `messages` keys directly on `sender_id`/`recipient_id` (both
/// `profiles.id`) — there is no `connection_id`, correcting an earlier
/// guess. A "thread" is simply every message between two profile ids.
class MessagingRepository {
  MessagingRepository({ProfileRepository? profileRepository})
      : _profileRepository = profileRepository ?? ProfileRepository();

  final ProfileRepository _profileRepository;

  SupabaseClient get _client => Supabase.instance.client;

  /// `can_send_message(profile_id)` — check before showing a compose box
  /// at all, so the member never gets to type a message that's
  /// guaranteed to be rejected. Confirmed in §5 "Messaging": "You may
  /// only message someone you have an accepted Pray & Connect with...
  /// `can_send_message('<their profile id>')` tells you in advance."
  /// Staff bypass this rule entirely.
  Future<bool> canSendMessage(String otherProfileId) async {
    final result = await _client.rpc('can_send_message', params: {'profile_id': otherProfileId});
    if (result is bool) return result;
    return result.toString() == 'true';
  }

  /// One conversation between me and [otherProfileId] — confirmed shape
  /// in §3: an OR filter on both directions, ordered by `created_at`.
  Future<List<Message>> fetchMessages(String otherProfileId) async {
    final myProfileId = await _profileRepository.myProfile().then((p) => p.id);
    final rows = await _client
        .from('messages')
        .select()
        .or('and(sender_id.eq.$myProfileId,recipient_id.eq.$otherProfileId),'
            'and(sender_id.eq.$otherProfileId,recipient_id.eq.$myProfileId)')
        .order('created_at');
    return (rows as List).cast<Map<String, dynamic>>().map(Message.fromMap).toList();
  }

  /// Throws [PhoneNumberBlockedException] client-side before even hitting
  /// the network if the text looks like a phone number, so the member
  /// gets an immediate, friendly explanation. The insert itself is still
  /// subject to the real server-side trigger regardless — per §5, that
  /// trigger also catches digit words, homophones, and digits spread
  /// across several messages within 60 minutes, none of which this
  /// client-side check can fully replicate, so a server rejection here
  /// is expected and should just be shown, not treated as a bug.
  Future<void> sendMessage({required String recipientProfileId, required String body}) async {
    if (PhoneNumberFilter.containsLikelyPhoneNumber(body)) {
      throw PhoneNumberBlockedException();
    }
    final myProfileId = await _profileRepository.myProfile().then((p) => p.id);
    await _client.from('messages').insert({
      'sender_id': myProfileId,
      'recipient_id': recipientProfileId,
      'body': body,
    });
  }

  /// Live updates for a single thread. Realtime `postgres_changes`
  /// filters support one equality column, and this table has no single
  /// "thread id" column to filter on — so this subscribes to inserts
  /// addressed **to me** (`recipient_id = myProfileId`) and the caller
  /// checks the sender matches the thread it cares about. Messages I
  /// send myself are appended locally by the caller right after a
  /// successful `sendMessage`, not picked up from this stream.
  RealtimeChannel subscribeToIncoming(String myProfileId, void Function(Message message) onInsert) {
    return _client
        .channel('messages:incoming:$myProfileId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'recipient_id',
            value: myProfileId,
          ),
          callback: (payload) => onInsert(Message.fromMap(payload.newRecord)),
        )
        .subscribe();
  }

  /// Marks a received message read (`read_at`) — access rule "Mark
  /// received messages read (update)".
  Future<void> markRead(String messageId) async {
    await _client.from('messages').update({'read_at': DateTime.now().toUtc().toIso8601String()}).eq('id', messageId);
  }

  /// One reaction per member per message; `message_reactions` keys on
  /// `profile_id` (not a raw auth user id, corrected from an earlier
  /// guess) and `emoji` is one of a fixed set: `heart`, `prayer`,
  /// `laugh`, `celebrate` (§13) — not freeform text.
  Future<void> react(String messageId, String emoji) async {
    final myProfileId = await _profileRepository.myProfile().then((p) => p.id);
    await _client.from('message_reactions').upsert({
      'message_id': messageId,
      'profile_id': myProfileId,
      'emoji': emoji,
    });
  }

  Future<void> removeReaction(String messageId) async {
    final myProfileId = await _profileRepository.myProfile().then((p) => p.id);
    await _client.from('message_reactions').delete().eq('message_id', messageId).eq('profile_id', myProfileId);
  }

  /// `message_reports.reporter_id` is a `profiles.id` (corrected from an
  /// earlier auth-user-id guess), and `reason` is one of a fixed set:
  /// `spam`, `harassment`, `inappropriate`, `scam`, `other` (§13).
  Future<void> report(String messageId, {required String reason, String? note}) async {
    final myProfileId = await _profileRepository.myProfile().then((p) => p.id);
    await _client.from('message_reports').insert({
      'message_id': messageId,
      'reporter_id': myProfileId,
      'reason': reason,
      if (note != null) 'note': note,
    });
  }
}

class PhoneNumberBlockedException implements Exception {
  @override
  String toString() => PhoneNumberFilter.friendlyMessage;
}
