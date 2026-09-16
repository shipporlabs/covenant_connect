/// Mirrors the `messages` table (§2: "Text body, sender, thread
/// participants, timestamps").
///
/// The guide doesn't spell out exact column names, so this assumes a
/// `connection_id` foreign key tying a message thread back to the
/// `connection_requests` row that unlocked it — that's the most natural
/// shape given "messaging requires an accepted Pray & Connect request"
/// (§3). **Verify this against `src/integrations/supabase/types.ts`
/// once you have read access to it and adjust the column names in this
/// file + MessagingRepository together** — nothing else in the app
/// depends on the exact names, they're isolated here.
class Message {
  Message({
    required this.id,
    required this.connectionId,
    required this.senderId,
    required this.body,
    required this.createdAt,
  });

  final String id;
  final String connectionId;
  final String senderId;
  final String body;
  final DateTime createdAt;

  bool isMine(String currentUserId) => senderId == currentUserId;

  factory Message.fromMap(Map<String, dynamic> map) => Message(
        id: map['id'].toString(),
        connectionId: map['connection_id'].toString(),
        senderId: map['sender_id'].toString(),
        body: map['body'] as String? ?? '',
        createdAt: DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now(),
      );
}
