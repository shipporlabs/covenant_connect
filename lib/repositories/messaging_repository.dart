import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/chat_media.dart';
import '../models/chat_message.dart';
import '../models/conversation.dart';
import '../services/public_api_client.dart';
import '../utils/phone_number_filter.dart';

/// Messaging, rebuilt against the **confirmed** v3.2 mobile API guide
/// ("Messages, message suggestions and Profile settings"), which exposes
/// a proper REST surface for all of this instead of the raw
/// `messages`/`message_reactions`/`message_reports` table access the
/// previous version of this repository used. Every rule (Pray & Connect
/// required, phone-number detection, blocks, suspensions) still runs on
/// the server — this client only does a cheap phone-number pre-check so
/// the member gets instant feedback before the round trip.
class MessagingRepository {
  MessagingRepository({PublicApiClient? apiClient}) : _api = apiClient ?? PublicApiClient();

  final PublicApiClient _api;

  SupabaseClient get _client => Supabase.instance.client;

  /// `GET /conversations` — the Chats tab's thread list. Newest first,
  /// blocked members already removed, each with the partner's profile,
  /// last message preview, unread count and whether the pair can message
  /// at all yet.
  Future<ConversationsResult> fetchConversations() async {
    final result = await _api.get('/api/public/mobile/conversations');
    return ConversationsResult.fromMap(result);
  }

  /// `GET /messages?with=&limit=&before=` — one thread, oldest to newest.
  /// Pass the previous call's `nextBefore` to page in older history;
  /// `null` means there's nothing older. Opening a thread this way also
  /// marks incoming messages read server-side — there's no separate
  /// `markRead` call to make anymore.
  Future<MessagesPage> fetchMessages({required String withProfileId, int limit = 50, String? before}) async {
    final query = {
      'with': withProfileId,
      'limit': limit.toString(),
      if (before != null) 'before': before,
    };
    final result = await _api.get('/api/public/mobile/messages', query: query);
    return MessagesPage.fromMap(result);
  }

  /// `POST /messages` — `201 { "message": {…} }` on success. The
  /// confirmed rejection shapes (`phone_detected`, `not_connected`,
  /// `blocked`, `suspended`, `empty`) all come back as a `PublicApiException`
  /// with the server's own `message` already set by [PublicApiClient] —
  /// show that directly rather than re-deriving a message from the HTTP
  /// code, since the guide's own wording is what the member should see.
  Future<ChatMessage> sendMessage({
    required String to,
    required String body,
    MessageAttachmentInput? attachment,
  }) async {
    return (await sendMessageWithMedia(to: to, body: body, attachment: attachment)).message;
  }

  /// Same as [sendMessage], also returning the updated `chat_media`
  /// allowance (v3.8 §4.3) when the message carried an attachment.
  /// A `media_limit` refusal is thrown as [ChatMediaException].
  Future<({ChatMessage message, ChatMedia? chatMedia})> sendMessageWithMedia({
    required String to,
    required String body,
    MessageAttachmentInput? attachment,
  }) async {
    if (PhoneNumberFilter.containsLikelyPhoneNumber(body)) {
      throw PhoneNumberBlockedException();
    }
    try {
      final result = await _api.post('/api/public/mobile/messages', {
        'to': to,
        'body': body,
        if (attachment != null) 'attachment': attachment.toMap(),
      });
      return (
        message: ChatMessage.fromMap(Map<String, dynamic>.from(result['message'] as Map)),
        chatMedia: ChatMedia.fromMap(result['chat_media']),
      );
    } on PublicApiException catch (e) {
      throw ChatMediaException.from(e) ?? e;
    }
  }

  /// v3.8 §4.1 `POST /chat-upload { kind: photo|voice, ext }` — a signed
  /// upload link into `chat-attachments`. Refuses up front with
  /// [ChatMediaException] when the plan limit is reached or the type
  /// isn't allowed.
  Future<ChatUploadTicket> requestUpload({required String kind, required String ext}) async {
    try {
      final result = await _api.post('/api/public/mobile/chat-upload', {'kind': kind, 'ext': ext});
      return ChatUploadTicket.fromMap(result);
    } on PublicApiException catch (e) {
      throw ChatMediaException.from(e) ?? e;
    }
  }

  /// v3.8 §4.2 — a plain PUT of the file to `upload_url`, always with
  /// the real content type (a file without one is refused when sent).
  Future<void> uploadFile(
    ChatUploadTicket ticket,
    Uint8List bytes,
    String contentType, {
    void Function(double progress)? onProgress,
  }) async {
    final request = http.StreamedRequest('PUT', Uri.parse(ticket.uploadUrl))
      ..headers['Content-Type'] = contentType
      ..contentLength = bytes.length;
    final responseFuture = request.send();
    const chunk = 64 * 1024;
    for (var offset = 0; offset < bytes.length; offset += chunk) {
      final end = (offset + chunk < bytes.length) ? offset + chunk : bytes.length;
      request.sink.add(bytes.sublist(offset, end));
      onProgress?.call(end / bytes.length * 0.95);
      await Future<void>.delayed(Duration.zero);
    }
    await request.sink.close();
    final response = await responseFuture;
    final body = await response.stream.bytesToString();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw PublicApiException(response.statusCode, body,
          message: "That file couldn't be uploaded (${response.statusCode}). Please try again.");
    }
    onProgress?.call(1);
  }

  /// Ask for a link, upload, then send — the three steps of v3.8 §4.
  Future<({ChatMessage message, ChatMedia? chatMedia, ChatMedia? uploadMedia})> sendAttachment({
    required String to,
    required String kind,
    required String ext,
    required String contentType,
    required Uint8List bytes,
    String caption = '',
    int? durationSeconds,
    void Function(double progress)? onProgress,
  }) async {
    // Check the caption before spending an upload on it.
    if (caption.isNotEmpty && PhoneNumberFilter.containsLikelyPhoneNumber(caption)) {
      throw PhoneNumberBlockedException();
    }
    final ticket = await requestUpload(kind: kind, ext: ext);
    await uploadFile(ticket, bytes, contentType, onProgress: onProgress);
    final sent = await sendMessageWithMedia(
      to: to,
      body: caption,
      attachment: MessageAttachmentInput(
        kind: kind,
        storagePath: ticket.path,
        mimeType: contentType,
        sizeBytes: bytes.length,
        durationSeconds: durationSeconds,
      ),
    );
    return (message: sent.message, chatMedia: sent.chatMedia, uploadMedia: ticket.chatMedia);
  }

  /// `POST /message-react` — sending the same emoji again removes it;
  /// the response's `reaction` is `null` in that case, non-null
  /// otherwise. One of `heart`, `prayer`, `laugh`, `celebrate`.
  Future<String?> react(String messageId, String emoji) async {
    final result = await _api.post('/api/public/mobile/message-react', {
      'message_id': messageId,
      'emoji': emoji,
    });
    return result['reaction'] as String?;
  }

  /// `POST /message-report` — one of `spam`, `harassment`,
  /// `inappropriate`, `scam`, `other`.
  Future<void> report(String messageId, {required String reason, String? note}) async {
    await _api.post('/api/public/mobile/message-report', {
      'message_id': messageId,
      'reason': reason,
      if (note != null) 'note': note,
    });
  }

  /// `GET /suggestions?with=<profileId>` — see [MessageSuggestions] for
  /// how the guide says to present these (personal first, then
  /// icebreakers, daily prompt in its own card; a tap only fills the
  /// compose box, it never auto-sends).
  Future<MessageSuggestions> fetchSuggestions(String withProfileId) async {
    final result = await _api.get('/api/public/mobile/suggestions', query: {'with': withProfileId});
    return MessageSuggestions.fromMap(result);
  }

  /// Live updates for a single thread. The v3.2 guide doesn't mention a
  /// realtime channel at all — messaging is REST now — but the server
  /// presumably still inserts into the same `messages` table the old
  /// direct-access version of this app read from, so this subscription
  /// is kept as a best-effort live-update layer on top of the REST
  /// send/fetch path rather than removed outright. If incoming messages
  /// stop appearing live, this is the first thing to suspect — the
  /// server may have moved the data to a different table this filter no
  /// longer sees, in which case polling `fetchMessages` on an interval
  /// is the fallback.
  RealtimeChannel subscribeToIncoming(String myProfileId, void Function(ChatMessage message) onInsert) {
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
          callback: (payload) => onInsert(ChatMessage.fromRealtimeRow(payload.newRecord)),
        )
        .subscribe();
  }
}

/// `{ kind, storage_path, mime_type, size_bytes }` — upload the file to
/// the `chat-attachments` bucket first (in a folder named with the
/// sender's own profile id), then pass its path here.
class MessageAttachmentInput {
  MessageAttachmentInput({
    required this.kind,
    required this.storagePath,
    required this.mimeType,
    required this.sizeBytes,
    this.durationSeconds,
  });

  final String kind;
  final String storagePath;
  final String mimeType;

  /// Ignored by the server since v3.8 (it reads the stored size).
  final int sizeBytes;

  /// Voice notes: required in practice, 60 or less.
  final int? durationSeconds;

  Map<String, dynamic> toMap() => {
        'kind': kind,
        'storage_path': storagePath,
        'mime_type': mimeType,
        'size_bytes': sizeBytes,
        if (durationSeconds != null) 'duration_seconds': durationSeconds,
      };
}

/// v3.8 §4.1 success body.
class ChatUploadTicket {
  ChatUploadTicket({required this.bucket, required this.path, required this.uploadUrl, this.token, this.chatMedia});

  final String bucket;
  final String path;
  final String uploadUrl;
  final String? token;
  final ChatMedia? chatMedia;

  factory ChatUploadTicket.fromMap(Map<String, dynamic> map) => ChatUploadTicket(
        bucket: (map['bucket'] ?? 'chat-attachments').toString(),
        path: (map['path'] ?? '').toString(),
        uploadUrl: (map['upload_url'] ?? '').toString(),
        token: map['token']?.toString(),
        chatMedia: ChatMedia.fromMap(map['chat_media']),
      );
}

/// A photo or voice note refused by the server (v3.8 §4): `media_limit`
/// with `code` daily / monthly / storage / too_large / too_long / type /
/// missing, or `unsupported_type`. [message] is the server's sentence —
/// show it as is. No message was created, so the member can retry.
class ChatMediaException implements Exception {
  ChatMediaException({required this.code, required this.message, this.chatMedia});

  final String code;
  final String message;
  final ChatMedia? chatMedia;

  /// daily / monthly / storage: the plan allowance is used up (screen 28).
  bool get isLimit => code == 'daily' || code == 'monthly' || code == 'storage';

  static ChatMediaException? from(PublicApiException e) {
    final err = e.errorCode ?? '';
    if (err != 'media_limit' && err != 'unsupported_type') return null;
    return ChatMediaException(
      code: e.code ?? (err == 'unsupported_type' ? 'type' : 'daily'),
      message: e.message ?? "That file can't be sent.",
      chatMedia: ChatMedia.fromMap(e.data?['chat_media']),
    );
  }

  @override
  String toString() => message;
}

class PhoneNumberBlockedException implements Exception {
  @override
  String toString() => PhoneNumberFilter.friendlyMessage;
}
