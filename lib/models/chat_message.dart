/// One message as returned by the **confirmed** v3.2 mobile API guide's
/// `GET /api/public/mobile/messages?with=<profileId>` — this replaces the
/// old direct `messages` table row shape (`sender_id`/`recipient_id`).
/// The REST endpoint doesn't give raw ids at all, just `from_me`, so
/// there's no `senderId`/`recipientId` here anymore — a message either
/// came from me or it didn't.
class ChatMessage {
  ChatMessage({
    required this.id,
    required this.body,
    required this.createdAt,
    required this.fromMe,
    this.attachments = const [],
    this.reactions = const [],
  });

  final String id;
  final String body;
  final DateTime createdAt;
  final bool fromMe;

  /// Each attachment's link is confirmed to be a **1-hour** signed URL —
  /// don't cache it past that, re-fetch the thread instead.
  final List<MessageAttachment> attachments;
  final List<MessageReaction> reactions;

  factory ChatMessage.fromMap(Map<String, dynamic> map) => ChatMessage(
        id: map['id'].toString(),
        body: map['body'] as String? ?? '',
        createdAt: DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now(),
        fromMe: map['from_me'] as bool? ?? false,
        attachments: (map['attachments'] as List?)
                ?.whereType<Map>()
                .map((a) => MessageAttachment.fromMap(Map<String, dynamic>.from(a)))
                .toList() ??
            const [],
        reactions: (map['reactions'] as List?)
                ?.whereType<Map>()
                .map((r) => MessageReaction.fromMap(Map<String, dynamic>.from(r)))
                .toList() ??
            const [],
      );

  /// Built from a Supabase Realtime `messages` table row — the guide
  /// doesn't mention realtime at all, but the server presumably still
  /// inserts into the same table the REST endpoints read from, so this
  /// keeps the existing live-update behavior layered on top of the new
  /// REST send/fetch path. A realtime row is always addressed *to* me
  /// (see [MessagingRepository.subscribeToIncoming]'s filter), so
  /// `fromMe` is always false here, and attachments/reactions aren't in
  /// the raw row — they'll show up once the thread is next refetched.
  factory ChatMessage.fromRealtimeRow(Map<String, dynamic> row) => ChatMessage(
        id: row['id'].toString(),
        body: row['body'] as String? ?? '',
        createdAt: DateTime.tryParse(row['created_at'].toString()) ?? DateTime.now(),
        fromMe: false,
      );
}

class MessageAttachment {
  MessageAttachment({required this.kind, required this.url});
  final String kind;
  final String url;

  bool get isPhoto => kind == 'photo';
  bool get isVideo => kind == 'video';

  factory MessageAttachment.fromMap(Map<String, dynamic> map) => MessageAttachment(
        kind: map['kind'] as String? ?? 'photo',
        url: map['url'] as String? ?? '',
      );
}

class MessageReaction {
  MessageReaction({required this.emoji, required this.mine});
  final String emoji;
  final bool mine;

  factory MessageReaction.fromMap(Map<String, dynamic> map) => MessageReaction(
        emoji: map['emoji'] as String? ?? '',
        mine: map['mine'] as bool? ?? false,
      );
}

/// `GET /api/public/mobile/messages` full response — `messages` (oldest
/// to newest), `can_message`, and `next_before` for paging older history
/// (`null` means there's nothing older to load).
class MessagesPage {
  MessagesPage({required this.messages, required this.canMessage, this.nextBefore});

  final List<ChatMessage> messages;
  final bool canMessage;
  final String? nextBefore;

  factory MessagesPage.fromMap(Map<String, dynamic> map) => MessagesPage(
        messages: (map['messages'] as List?)
                ?.whereType<Map>()
                .map((m) => ChatMessage.fromMap(Map<String, dynamic>.from(m)))
                .toList() ??
            const [],
        canMessage: map['can_message'] as bool? ?? false,
        nextBefore: map['next_before'] as String?,
      );
}

/// `GET /api/public/mobile/suggestions?with=<profileId>` — chips to show
/// above the keyboard, per the guide's own usage instructions: `personal`
/// first, then `icebreakers`, with `daily_prompt` in a small card at the
/// top. Tapping a chip only fills the text box; the member still has to
/// press Send.
class MessageSuggestions {
  MessageSuggestions({this.icebreakers = const [], this.dailyPrompt, this.personal = const []});

  final List<String> icebreakers;
  final String? dailyPrompt;
  final List<String> personal;

  bool get isEmpty => icebreakers.isEmpty && dailyPrompt == null && personal.isEmpty;

  factory MessageSuggestions.fromMap(Map<String, dynamic> map) => MessageSuggestions(
        icebreakers: (map['icebreakers'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        dailyPrompt: map['daily_prompt'] as String?,
        personal: (map['personal'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      );
}
