/// Mirrors the real `messages` table (v2 guide §13 "Messaging"). There
/// is **no `connection_id`** on this table — a thread is just every row
/// where `sender_id`/`recipient_id` match the two members' `profiles.id`
/// values, in either direction (§3: "one conversation" fetch is a plain
/// OR filter on both columns, ordered by `created_at`). This replaces an
/// earlier guess at a `connection_id` foreign key back to
/// `connection_requests`.
class Message {
  Message({
    required this.id,
    required this.senderId,
    required this.recipientId,
    required this.body,
    required this.createdAt,
    this.readAt,
    this.editedAt,
  });

  final String id;

  /// `profiles.id` of whoever sent it — **not** an auth user id.
  final String senderId;

  /// `profiles.id` of the recipient.
  final String recipientId;
  final String body;
  final DateTime createdAt;
  final DateTime? readAt;
  final DateTime? editedAt;

  bool get isRead => readAt != null;
  bool get wasEdited => editedAt != null;

  /// [myProfileId] is the signed-in member's `profiles.id` — messages
  /// are compared against that, not the auth user id.
  bool isMine(String myProfileId) => senderId == myProfileId;

  factory Message.fromMap(Map<String, dynamic> map) => Message(
        id: map['id'].toString(),
        senderId: map['sender_id'].toString(),
        recipientId: map['recipient_id'].toString(),
        body: map['body'] as String? ?? '',
        createdAt: DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now(),
        readAt: map['read_at'] != null ? DateTime.tryParse(map['read_at'].toString()) : null,
        editedAt: map['edited_at'] != null ? DateTime.tryParse(map['edited_at'].toString()) : null,
      );
}
