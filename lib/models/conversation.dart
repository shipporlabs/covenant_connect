/// `GET /api/public/mobile/conversations` (v3.2 mobile API guide) — the
/// Chats tab's thread list, server-filtered (blocked members already
/// removed) rather than built client-side from `connection_requests`
/// rows the way the earlier version of this app did.
class ConversationPartner {
  ConversationPartner({
    required this.id,
    this.fullName,
    this.photoUrl,
    this.membershipTier,
    this.isVerified = false,
    this.lastSeenAt,
  });

  final String id;
  final String? fullName;

  /// A full `https://…` URL already, same as everywhere else in the v3+
  /// guides.
  final String? photoUrl;
  final String? membershipTier;
  final bool isVerified;
  final DateTime? lastSeenAt;

  factory ConversationPartner.fromMap(Map<String, dynamic> map) => ConversationPartner(
        id: map['id'].toString(),
        fullName: map['full_name'] as String?,
        photoUrl: map['photo_url'] as String?,
        membershipTier: map['membership_tier'] as String?,
        isVerified: map['is_verified'] as bool? ?? false,
        lastSeenAt: map['last_seen_at'] != null ? DateTime.tryParse(map['last_seen_at'].toString()) : null,
      );
}

class ConversationPreview {
  ConversationPreview({required this.id, required this.body, required this.createdAt, required this.fromMe});

  final String id;
  final String body;
  final DateTime createdAt;
  final bool fromMe;

  factory ConversationPreview.fromMap(Map<String, dynamic> map) => ConversationPreview(
        id: map['id'].toString(),
        body: map['body'] as String? ?? '',
        createdAt: DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now(),
        fromMe: map['from_me'] as bool? ?? false,
      );
}

class Conversation {
  Conversation({
    required this.partner,
    this.lastMessage,
    this.unread = 0,
    this.canMessage = false,
  });

  final ConversationPartner partner;
  final ConversationPreview? lastMessage;
  final int unread;

  /// False until the Pray & Connect between the pair is accepted (always
  /// true for staff) — show the thread but disable composing rather than
  /// hiding it, matching how `member_profile_screen.dart` already treats
  /// `connection`/`can_message`.
  final bool canMessage;

  factory Conversation.fromMap(Map<String, dynamic> map) {
    final partnerMap = map['partner'];
    final lastMessageMap = map['last_message'];
    return Conversation(
      partner: ConversationPartner.fromMap(Map<String, dynamic>.from(partnerMap is Map ? partnerMap : const {})),
      lastMessage: lastMessageMap is Map ? ConversationPreview.fromMap(Map<String, dynamic>.from(lastMessageMap)) : null,
      unread: map['unread'] as int? ?? 0,
      canMessage: map['can_message'] as bool? ?? false,
    );
  }
}

class ConversationsResult {
  ConversationsResult({this.conversations = const [], this.totalUnread = 0});

  final List<Conversation> conversations;
  final int totalUnread;

  factory ConversationsResult.fromMap(Map<String, dynamic> map) => ConversationsResult(
        conversations: (map['conversations'] as List?)
                ?.whereType<Map>()
                .map((c) => Conversation.fromMap(Map<String, dynamic>.from(c)))
                .toList() ??
            const [],
        totalUnread: map['total_unread'] as int? ?? 0,
      );
}
