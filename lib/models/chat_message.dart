import 'chat_media.dart';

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
    this.readAt,
    this.senderId,
  });

  final String id;
  final String body;
  final DateTime createdAt;
  final bool fromMe;
  final DateTime? readAt;

  /// Present on realtime rows (and GET /messages since v3.8) — used to
  /// ignore live messages from other conversations.
  final String? senderId;

  /// v3.8 §3: a message with an attachment and no caption carries a
  /// placeholder body (📷 Photo / 🎤 Voice note, 🎙 Voice note from the
  /// website). Show only the photo or player then.
  static bool isPlaceholderBody(String body) {
    final b = body.trim();
    return b == '📷 Photo' || b == '🎤 Voice note' || b == '🎙 Voice note' || b == '🎙️ Voice note';
  }

  /// The text to show under/next to an attachment, or '' for none.
  String get caption => attachments.isNotEmpty && isPlaceholderBody(body) ? '' : body;

  /// A live message whose attachment link isn't in the realtime row.
  bool get needsAttachmentRefetch => attachments.isEmpty && isPlaceholderBody(body);

  /// Each attachment's link is confirmed to be a **1-hour** signed URL —
  /// don't cache it past that, re-fetch the thread instead.
  final List<MessageAttachment> attachments;
  final List<MessageReaction> reactions;

  factory ChatMessage.fromMap(Map<String, dynamic> map) => ChatMessage(
        id: map['id'].toString(),
        body: map['body'] as String? ?? '',
        createdAt: DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now(),
        fromMe: map['from_me'] as bool? ?? false,
        senderId: map['sender_id']?.toString(),
        readAt: map['read_at'] == null ? null : DateTime.tryParse(map['read_at'].toString()),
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
        senderId: row['sender_id']?.toString(),
      );
}

class MessageAttachment {
  MessageAttachment({
    required this.kind,
    required this.url,
    this.id,
    this.mimeType,
    this.sizeBytes,
    this.durationSeconds,
  });
  final String kind;

  /// Signed link, good for 1 hour. Don't store it.
  final String url;
  final String? id;
  final String? mimeType;
  final int? sizeBytes;
  final int? durationSeconds;

  bool get isPhoto => kind == 'photo';
  bool get isVoice => kind == 'voice' || kind == 'audio';
  bool get isVideo => kind == 'video';

  factory MessageAttachment.fromMap(Map<String, dynamic> map) => MessageAttachment(
        kind: map['kind'] as String? ?? 'photo',
        url: map['url'] as String? ?? '',
        id: map['id']?.toString(),
        mimeType: map['mime_type']?.toString(),
        sizeBytes: (map['size_bytes'] as num?)?.toInt(),
        durationSeconds: (map['duration_seconds'] as num?)?.round(),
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
  MessagesPage({required this.messages, required this.canMessage, this.nextBefore, this.chatMedia});

  final List<ChatMessage> messages;
  final bool canMessage;
  final String? nextBefore;

  /// v3.8 §5 — null if the allowance couldn't be read; leave the
  /// buttons on then (the server still enforces the limits).
  final ChatMedia? chatMedia;

  factory MessagesPage.fromMap(Map<String, dynamic> map) => MessagesPage(
        messages: (map['messages'] as List?)
                ?.whereType<Map>()
                .map((m) => ChatMessage.fromMap(Map<String, dynamic>.from(m)))
                .toList() ??
            const [],
        canMessage: map['can_message'] as bool? ?? false,
        nextBefore: map['next_before'] as String?,
        chatMedia: ChatMedia.fromMap(map['chat_media']),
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

  /// Screens 22–23: personal first, then icebreakers, then today's prompt.
  List<String> get all => [
        ...personal,
        ...icebreakers,
        if ((dailyPrompt ?? '').trim().isNotEmpty) dailyPrompt!,
      ];

  factory MessageSuggestions.fromMap(Map<String, dynamic> map) => MessageSuggestions(
        icebreakers: (map['icebreakers'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        dailyPrompt: map['daily_prompt'] as String?,
        personal: (map['personal'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      );
}
