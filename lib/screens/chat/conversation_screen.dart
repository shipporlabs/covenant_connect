import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/app_config.dart';
import '../../models/chat_media.dart';
import '../../models/chat_message.dart';
import '../../models/profile.dart';
import '../../repositories/home_repository.dart';
import '../../repositories/messaging_repository.dart';
import '../../repositories/profile_repository.dart';
import '../../services/backend_error.dart';
import '../../services/photo_processing.dart';
import '../../services/public_api_client.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/member_avatar.dart';
import '../../widgets/number_exchange_strip.dart';
import 'widgets/chat_panels.dart';
import 'widgets/voice_note_player.dart';
import 'widgets/voice_recorder_panel.dart';

enum _Panel { none, emoji, photo, recording }

/// One conversation — chat screens 22–28, mobile API v3.8.
///
/// 22–23 starters while the chat has fewer than 3 messages (a tap fills
/// the box, never sends). 24 photos and voice notes in the thread;
/// long-press to react. 25 emoji picker. 26 photo preview with what's
/// left today and the storage bar. 27 voice-note recorder (60 s). 28
/// the plan's photo/voice allowance is used up — photo and mic dim,
/// text and emoji still send. Number exchange (v3.7) stays on top.
class ConversationScreen extends StatefulWidget {
  const ConversationScreen({super.key, required this.otherProfileId});

  final String otherProfileId;

  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> {
  final _messagingRepository = MessagingRepository();
  final _profileRepository = ProfileRepository();
  final _composeController = TextEditingController();
  final _composeFocus = FocusNode();
  final _scrollController = ScrollController();
  final _exchangeKey = GlobalKey<NumberExchangeStripState>();

  RealtimeChannel? _channel;
  List<ChatMessage> _messages = [];
  Profile? _otherProfile;
  String? _myProfileId;
  bool _canMessage = true;
  MessageSuggestions? _suggestions;
  ChatMedia? _chatMedia;
  String? _nextBefore;
  DateTime _linksFetchedAt = DateTime.now();
  Future<void>? _refreshing;

  bool _loading = true;
  bool _loadingEarlier = false;
  bool _sending = false;
  bool _sendingVoice = false;
  double? _photoProgress;

  _Panel _panel = _Panel.none;
  PickedChatPhoto? _photo;
  String? _selectedStarter;
  bool _showLimit = false;

  String get _partnerFirst => (_otherProfile?.name ?? 'them').trim().split(' ').first;

  /// Media buttons stay on when the allowance couldn't be read; the
  /// server still enforces the limits (v3.8 §5).
  bool get _mediaAllowed => _chatMedia?.canSend ?? true;

  @override
  void initState() {
    super.initState();
    _composeController.addListener(_onTextChanged);
    _load();
  }

  void _onTextChanged() {
    final t = _composeController.text;
    if (_selectedStarter != null && t != _selectedStarter && t.isEmpty) {
      setState(() => _selectedStarter = null);
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final myProfileId = (await HomeRepository().me()).me.id;
      final otherProfileId = widget.otherProfileId;

      final results = await Future.wait([
        _profileRepository.profileDetails(otherProfileId),
        _messagingRepository.fetchMessages(withProfileId: otherProfileId),
      ]);
      final otherProfile = results[0] as Profile;
      final page = results[1] as MessagesPage;

      _channel ??= _messagingRepository.subscribeToIncoming(myProfileId, _onLiveMessage);

      if (mounted) {
        setState(() {
          _myProfileId = myProfileId;
          _otherProfile = otherProfile;
          _messages = page.messages;
          _canMessage = page.canMessage;
          _chatMedia = page.chatMedia;
          _nextBefore = page.nextBefore;
          _linksFetchedAt = DateTime.now();
        });
      }

      // Load once when the chat opens (v3.8 §2).
      if (page.messages.length < 3) _loadSuggestions();
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onLiveMessage(ChatMessage message) {
    if (!mounted) return;
    if (message.senderId != null && message.senderId != widget.otherProfileId) return;
    if (_messages.any((m) => m.id == message.id)) return;
    setState(() => _messages = [..._messages, message]);
    // The live row has no attachment link — re-read to get it.
    if (message.needsAttachmentRefetch) _refreshMessages();
  }

  /// Re-reads the newest page: fresh 1-hour links, new reactions and
  /// read receipts. Older pages already loaded are kept.
  Future<void> _refreshMessages() {
    return _refreshing ??= () async {
      try {
        final page = await _messagingRepository.fetchMessages(withProfileId: widget.otherProfileId);
        if (!mounted) return;
        final first = page.messages.isEmpty ? null : page.messages.first.createdAt;
        final older = first == null ? <ChatMessage>[] : _messages.where((m) => m.createdAt.isBefore(first)).toList();
        setState(() {
          _messages = [...older, ...page.messages];
          _canMessage = page.canMessage;
          _chatMedia = page.chatMedia ?? _chatMedia;
          _linksFetchedAt = DateTime.now();
        });
      } catch (_) {
        // Keep what's on screen.
      } finally {
        _refreshing = null;
      }
    }();
  }

  Future<void> _loadEarlier() async {
    final before = _nextBefore;
    if (before == null || _loadingEarlier) return;
    setState(() => _loadingEarlier = true);
    try {
      final page = await _messagingRepository.fetchMessages(withProfileId: widget.otherProfileId, before: before);
      if (!mounted) return;
      final known = _messages.map((m) => m.id).toSet();
      setState(() {
        _messages = [...page.messages.where((m) => !known.contains(m.id)), ..._messages];
        _nextBefore = page.nextBefore;
      });
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loadingEarlier = false);
    }
  }

  /// The link for [attachment], refreshing the conversation first if
  /// the links are close to their 1-hour expiry.
  Future<String?> _freshUrl(MessageAttachment attachment) async {
    if (DateTime.now().difference(_linksFetchedAt) > const Duration(minutes: 50)) {
      await _refreshMessages();
      final id = attachment.id;
      if (id != null) {
        for (final m in _messages) {
          for (final a in m.attachments) {
            if (a.id == id) return a.url;
          }
        }
      }
    }
    return attachment.url;
  }

  Future<void> _loadSuggestions() async {
    try {
      final suggestions = await _messagingRepository.fetchSuggestions(widget.otherProfileId);
      if (mounted) setState(() => _suggestions = suggestions);
    } catch (_) {
      // Starters are a nice-to-have — never block the chat on them.
    }
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  bool _isPhoneError(Object error) {
    if (error is PhoneNumberBlockedException) return true;
    if (error is PublicApiException && error.errorCode == 'phone_detected') return true;
    final m = error.toString().toLowerCase();
    return m.contains('phone_detected') || m.contains("phone numbers can't be shared");
  }

  /// Shared handling for anything refused on send.
  void _handleSendError(Object error) {
    if (!mounted) return;
    if (_isPhoneError(error)) {
      // v3.7 §4.6: point the member at the number exchange strip.
      _showMessage("Phone numbers can't be shared in chat. Use the number exchange at the top of this chat.");
      _exchangeKey.currentState?.reload();
    } else if (error is ChatMediaException) {
      if (error.isLimit) {
        setState(() {
          _chatMedia = error.chatMedia ?? _blockedCopy(error.code);
          _showLimit = true;
          _panel = _Panel.none;
          _photo = null;
        });
      } else {
        _showMessage(error.message);
      }
    } else {
      BackendError.showSnackBar(context, error);
    }
  }

  ChatMedia _blockedCopy(String code) {
    final m = _chatMedia;
    return ChatMedia(
      tier: m?.tier ?? 'free',
      unlimited: false,
      usedToday: m?.usedToday,
      dailyLimit: m?.dailyLimit,
      leftToday: code == 'daily' ? 0 : m?.leftToday,
      usedMonth: m?.usedMonth,
      monthlyLimit: m?.monthlyLimit,
      leftMonth: code == 'monthly' ? 0 : m?.leftMonth,
      usedBytes: m?.usedBytes,
      storageBytes: m?.storageBytes,
      canSend: false,
      blockedReason: code,
      maxFileBytes: m?.maxFileBytes ?? 10485760,
      maxVoiceSeconds: m?.maxVoiceSeconds ?? 60,
    );
  }

  void _afterMediaSent(ChatMessage sent, ChatMedia? fresh, int bytes) {
    final media = fresh ?? _chatMedia?.afterOneSent(bytes);
    setState(() {
      _messages = [..._messages, sent];
      _chatMedia = media;
      _showLimit = media != null && !media.canSend;
    });
  }

  // ── Sending ──────────────────────────────────────────────────────────

  Future<void> _send() async {
    if (_panel == _Panel.photo && _photo != null) return _sendPhoto();
    final text = _composeController.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final sent = await _messagingRepository.sendMessage(to: widget.otherProfileId, body: text);
      _composeController.clear();
      if (mounted) {
        setState(() {
          _messages = [..._messages, sent];
          _selectedStarter = null;
        });
      }
    } catch (error) {
      _handleSendError(error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sendPhoto() async {
    final photo = _photo;
    if (photo == null || _photoProgress != null) return;
    setState(() => _photoProgress = 0);
    try {
      final result = await _messagingRepository.sendAttachment(
        to: widget.otherProfileId,
        kind: 'photo',
        ext: photo.ext,
        contentType: photo.contentType,
        bytes: photo.bytes,
        caption: _composeController.text.trim(),
        onProgress: (p) {
          if (mounted) setState(() => _photoProgress = p);
        },
      );
      if (!mounted) return;
      _composeController.clear();
      setState(() {
        _photo = null;
        _panel = _Panel.none;
        _selectedStarter = null;
      });
      _afterMediaSent(result.message, result.chatMedia, photo.bytes.length);
    } catch (error) {
      _handleSendError(error);
    } finally {
      if (mounted) setState(() => _photoProgress = null);
    }
  }

  Future<void> _sendVoice(RecordedVoiceNote note) async {
    setState(() {
      _panel = _Panel.none;
      _sendingVoice = true;
    });
    try {
      final result = await _messagingRepository.sendAttachment(
        to: widget.otherProfileId,
        kind: 'voice',
        ext: 'm4a',
        contentType: 'audio/mp4',
        bytes: note.bytes,
        durationSeconds: note.seconds,
      );
      if (mounted) _afterMediaSent(result.message, result.chatMedia, note.bytes.length);
    } catch (error) {
      _handleSendError(error);
    } finally {
      if (mounted) setState(() => _sendingVoice = false);
    }
  }

  // ── Tools ────────────────────────────────────────────────────────────

  void _toggleEmoji() {
    setState(() {
      _showLimit = false;
      _panel = _panel == _Panel.emoji ? _Panel.none : _Panel.emoji;
    });
    if (_panel == _Panel.emoji) FocusScope.of(context).unfocus();
  }

  void _insertEmoji(String e) {
    final value = _composeController.value;
    final sel = value.selection;
    final start = sel.isValid ? sel.start : value.text.length;
    final end = sel.isValid ? sel.end : value.text.length;
    final text = value.text.replaceRange(start, end, e);
    _composeController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: start + e.length),
    );
  }

  Future<void> _pickPhoto() async {
    if (!_mediaAllowed) {
      setState(() => _showLimit = true);
      return;
    }
    final XFile? file;
    try {
      file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 80,
      );
    } catch (_) {
      _showMessage("Couldn't open your photos. Allow photo access in Settings and try again.");
      return;
    }
    if (file == null || !mounted) return;

    var bytes = await file.readAsBytes();
    var name = file.name;
    var ext = name.contains('.') ? name.split('.').last.toLowerCase() : 'jpg';
    final maxBytes = _chatMedia?.maxFileBytes ?? 10485760;
    const allowed = {'jpg', 'jpeg', 'png', 'webp'};

    // HEIC and anything else becomes a JPG; oversized files are shrunk.
    if (!allowed.contains(ext) || bytes.length > maxBytes) {
      try {
        final processed = await cropAndCompress(bytes, NormalizedCrop.full, maxSide: 1600, maxBytes: 3 * 1024 * 1024);
        bytes = processed.bytes;
        ext = 'jpg';
        final dot = name.lastIndexOf('.');
        name = '${dot > 0 ? name.substring(0, dot) : name}.jpg';
      } catch (_) {
        _showMessage('Use a JPG, PNG or WebP photo.');
        return;
      }
    }
    if (bytes.length > maxBytes) {
      _showMessage('That photo is too large. Photos must be under ${formatBytes(maxBytes)}.');
      return;
    }

    if (!mounted) return;
    setState(() {
      _photo = PickedChatPhoto(bytes: Uint8List.fromList(bytes), name: name, ext: ext == 'jpeg' ? 'jpg' : ext, contentType: _mime(ext));
      _panel = _Panel.photo;
      _showLimit = false;
    });
  }

  static String _mime(String ext) => switch (ext) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        _ => 'image/jpeg',
      };

  void _startRecording() {
    if (!_mediaAllowed) {
      setState(() => _showLimit = true);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _panel = _Panel.recording;
      _showLimit = false;
      _photo = null;
    });
  }

  void _applyStarter(String text) {
    _composeController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    setState(() => _selectedStarter = text);
  }

  Future<void> _react(ChatMessage message, String emoji) async {
    try {
      await _messagingRepository.react(message.id, emoji);
      await _refreshMessages();
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    }
  }

  Future<void> _openPhoto(MessageAttachment attachment) async {
    final url = await _freshUrl(attachment);
    if (!mounted || url == null) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => _PhotoViewer(url: url, onFailed: _refreshMessages),
    ));
  }

  @override
  void dispose() {
    if (_channel != null) Supabase.instance.client.removeChannel(_channel!);
    _composeController.dispose();
    _composeFocus.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // ── Layout ───────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: AppColors.inkDeep,
        body: Center(child: CircularProgressIndicator(color: AppColors.lime)),
      );
    }

    final profile = _otherProfile;
    final starters = _suggestions?.all ?? const <String>[];
    final showStarters = _canMessage && _messages.length < 3 && starters.isNotEmpty && _panel == _Panel.none && !_showLimit;
    final media = _chatMedia;

    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Column(
          children: [
            _Header(profile: profile, onBack: () => context.pop()),
            Divider(height: 1, thickness: 1, color: AppColors.cardBorderDark),
            if (_canMessage && profile != null)
              NumberExchangeStrip(
                key: _exchangeKey,
                partnerId: widget.otherProfileId,
                partnerName: profile.name ?? 'them',
                myProfileId: _myProfileId,
              ),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () {
                  FocusScope.of(context).unfocus();
                  if (_panel == _Panel.emoji) setState(() => _panel = _Panel.none);
                },
                child: _messages.isEmpty ? _emptyState() : _thread(profile),
              ),
            ),
            if (!_canMessage)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin, vertical: AppDimens.space2),
                child: Text(
                  "You can't message here yet — Pray & Connect has to be accepted first.",
                  style: AppTextStyles.secondary(),
                ),
              ),
            if (_sendingVoice)
              Padding(
                padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, 0, AppDimens.pageMargin, AppDimens.space2),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.lime),
                    ),
                    const SizedBox(width: 10),
                    Text('Sending voice note…', style: AppTextStyles.secondary()),
                  ],
                ),
              ),
            if (showStarters)
              StartersPanel(starters: starters, selected: _selectedStarter, onTap: _applyStarter),
            if (_showLimit && media != null && !media.canSend)
              MediaLimitPanel(media: media, onSeePlans: () => context.push('/profile/membership')),
            if (_panel == _Panel.emoji) EmojiPanel(onPick: _insertEmoji),
            if (_panel == _Panel.photo && _photo != null)
              PhotoPreviewPanel(
                photo: _photo!,
                partnerFirstName: _partnerFirst,
                chatMedia: media,
                progress: _photoProgress,
                onClose: () => setState(() {
                  _photo = null;
                  _panel = _Panel.none;
                }),
              ),
            if (_panel == _Panel.recording)
              VoiceRecorderPanel(
                maxSeconds: media?.maxVoiceSeconds ?? 60,
                onSend: _sendVoice,
                onCancel: () {
                  if (mounted) setState(() => _panel = _Panel.none);
                },
              )
            else
              _composer(media),
          ],
        ),
      ),
    );
  }

  Widget _emptyState() {
    final name = _otherProfile?.name?.trim().split(' ').first ?? 'this member';
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _canMessage ? 'You and $name are connected' : 'Chat with $name',
              style: AppTextStyles.displaySmall(),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppDimens.space3),
            Text(
              !_canMessage
                  ? 'Messages appear here once Pray & Connect is accepted.'
                  : _selectedStarter != null
                      ? 'Edit the starter if you like, then send.'
                      : 'Say hello — or pick a starter below to break the ice.',
              style: AppTextStyles.secondary(),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _thread(Profile? profile) {
    // Chronological entries with day dividers, shown reversed so the
    // newest stays at the bottom.
    final entries = <Object>[];
    DateTime? lastDay;
    for (final m in _messages) {
      final local = m.createdAt.toLocal();
      final day = DateTime(local.year, local.month, local.day);
      if (lastDay == null || day != lastDay) {
        entries.add(day);
        lastDay = day;
      }
      entries.add(m);
    }
    final lastMineIndex = _messages.lastIndexWhere((m) => m.fromMe);
    final lastMineId = lastMineIndex >= 0 ? _messages[lastMineIndex].id : null;

    final reversed = entries.reversed.toList();
    final hasEarlier = _nextBefore != null;

    return ListView.builder(
      controller: _scrollController,
      reverse: true,
      padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space3, AppDimens.pageMargin, AppDimens.space3),
      itemCount: reversed.length + (hasEarlier ? 1 : 0),
      itemBuilder: (context, i) {
        if (i == reversed.length) {
          return Center(
            child: TextButton(
              onPressed: _loadingEarlier ? null : _loadEarlier,
              child: Text(
                _loadingEarlier ? 'Loading…' : 'Load earlier messages',
                style: AppTextStyles.secondary(color: AppColors.lime),
              ),
            ),
          );
        }
        final entry = reversed[i];
        if (entry is DateTime) return _DayDivider(day: entry);
        final message = entry as ChatMessage;
        // Meta line under the last message of each run from one side.
        final newer = i > 0 ? reversed[i - 1] : null;
        final endsRun = newer is! ChatMessage || newer.fromMe != message.fromMe;
        String? meta;
        if (message.fromMe && message.id == lastMineId) {
          meta = '${message.readAt != null ? 'Seen' : 'Delivered'} · ${_clock(context, message.createdAt)}';
        } else if (!message.fromMe && endsRun) {
          meta = _clock(context, message.createdAt);
        }
        return _MessageBubble(
          key: ValueKey(message.id),
          message: message,
          partnerFirstName: _partnerFirst,
          meta: meta,
          onReact: (emoji) => _react(message, emoji),
          onOpenPhoto: _openPhoto,
          resolveUrl: _freshUrl,
          onLinkFailed: _refreshMessages,
        );
      },
    );
  }

  Widget _composer(ChatMedia? media) {
    final counter = media?.counterLabel;
    final blocked = media != null && !media.canSend;
    final sendBusy = _sending || _photoProgress != null;
    final sendEnabled = _canMessage && !sendBusy;

    return Container(
      decoration: BoxDecoration(border: Border(top: BorderSide(color: AppColors.cardBorderDark))),
      padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space3, AppDimens.pageMargin, AppDimens.space3),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Container(
                  constraints: const BoxConstraints(minHeight: 52),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  alignment: Alignment.centerLeft,
                  decoration: BoxDecoration(border: Border.all(color: AppColors.cream.withOpacity(0.25))),
                  child: TextField(
                    controller: _composeController,
                    focusNode: _composeFocus,
                    enabled: _canMessage,
                    style: AppTextStyles.body(),
                    minLines: 1,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    onTap: () {
                      if (_panel == _Panel.emoji) setState(() => _panel = _Panel.none);
                    },
                    decoration: InputDecoration(
                      hintText: !_canMessage
                          ? 'Chat opens after Pray & Connect'
                          : _panel == _Panel.photo
                              ? 'Add a caption (optional)…'
                              : 'Write a message...',
                      hintStyle: AppTextStyles.secondary(),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppDimens.space3),
              GestureDetector(
                onTap: sendEnabled ? _send : null,
                child: Container(
                  width: 58,
                  height: 52,
                  color: sendEnabled ? AppColors.lime : AppColors.lime.withOpacity(0.4),
                  alignment: Alignment.center,
                  child: sendBusy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.ink),
                        )
                      : const Icon(Icons.arrow_forward, color: AppColors.ink),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDimens.space2),
          Row(
            children: [
              _ToolButton(
                icon: Icons.sentiment_satisfied_alt_outlined,
                active: _panel == _Panel.emoji,
                enabled: _canMessage,
                onTap: _toggleEmoji,
              ),
              const SizedBox(width: 8),
              _ToolButton(
                icon: Icons.image_outlined,
                active: _panel == _Panel.photo,
                enabled: _canMessage,
                dimmed: blocked,
                onTap: _pickPhoto,
              ),
              const SizedBox(width: 8),
              _ToolButton(
                icon: Icons.mic_none,
                active: false,
                enabled: _canMessage && !_sendingVoice,
                dimmed: blocked,
                onTap: _startRecording,
              ),
              const SizedBox(width: AppDimens.space3),
              if (counter != null)
                Expanded(
                  child: Text(
                    blocked ? counter : 'Photos & voice notes · $counter',
                    textAlign: TextAlign.right,
                    maxLines: 2,
                    style: AppTextStyles.secondary(color: blocked ? const Color(0xFFE8806E) : AppColors.muted),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static String _clock(BuildContext context, DateTime t) => TimeOfDay.fromDateTime(t.toLocal()).format(context);
}

class _Header extends StatelessWidget {
  const _Header({required this.profile, required this.onBack});

  final Profile? profile;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final p = profile;
    final location = (p?.location ?? '').trim();
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppDimens.space2, AppDimens.space3, AppDimens.pageMargin, AppDimens.space3),
      child: Row(
        children: [
          IconButton(onPressed: onBack, icon: const Icon(Icons.chevron_left, color: AppColors.cream, size: 30)),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: p == null ? null : () => context.push('/matches/member/${p.id}'),
              child: Row(
                children: [
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: MemberAvatar(storagePath: p?.photoUrl, bucket: AppConfig.bucketProfilePhotos),
                  ),
                  const SizedBox(width: AppDimens.space3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p?.name ?? 'Member', style: AppTextStyles.heading(), maxLines: 1, overflow: TextOverflow.ellipsis),
                        Text(
                          location.isEmpty ? 'Connected' : 'Connected · $location',
                          style: AppTextStyles.secondary(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DayDivider extends StatelessWidget {
  const _DayDivider({required this.day});
  final DateTime day;

  String get _label {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'TODAY';
    if (diff == 1) return 'YESTERDAY';
    const months = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
    return '${day.day} ${months[day.month - 1]}${day.year == now.year ? '' : ' ${day.year}'}';
  }

  @override
  Widget build(BuildContext context) {
    final line = Expanded(child: Divider(color: AppColors.cream.withOpacity(0.15), thickness: 1));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppDimens.space3),
      child: Row(
        children: [
          line,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppDimens.space4),
            child: Text(_label, style: AppTextStyles.label(color: AppColors.muted)),
          ),
          Expanded(child: Divider(color: AppColors.cream.withOpacity(0.15), thickness: 1)),
        ],
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.icon,
    required this.active,
    required this.enabled,
    required this.onTap,
    this.dimmed = false,
  });

  final IconData icon;
  final bool active;
  final bool enabled;
  final bool dimmed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final faded = dimmed || !enabled;
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Opacity(
        opacity: faded ? 0.35 : 1,
        child: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: active ? AppColors.lime.withOpacity(0.10) : null,
            border: Border.all(color: active ? AppColors.lime : AppColors.cream.withOpacity(0.25)),
          ),
          child: Icon(icon, color: active ? AppColors.lime : AppColors.cream),
        ),
      ),
    );
  }
}

/// One message — screen 24. Mine: lime-tinted box on the right; theirs:
/// dark box on the left. Photos open full screen; voice notes play in
/// place. Long-press to react (heart, prayer, laugh, celebrate).
class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    super.key,
    required this.message,
    required this.partnerFirstName,
    required this.meta,
    required this.onReact,
    required this.onOpenPhoto,
    required this.resolveUrl,
    required this.onLinkFailed,
  });

  final ChatMessage message;
  final String partnerFirstName;
  final String? meta;
  final ValueChanged<String> onReact;
  final ValueChanged<MessageAttachment> onOpenPhoto;
  final Future<String?> Function(MessageAttachment) resolveUrl;
  final Future<void> Function() onLinkFailed;

  static const _emojiByReaction = {'heart': '❤️', 'prayer': '🙏', 'laugh': '😂', 'celebrate': '🎉'};

  void _showReactionPicker(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.ink,
      builder: (sheetContext) => SafeArea(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: _emojiByReaction.entries
              .map((e) => GestureDetector(
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      onReact(e.key);
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(AppDimens.space4),
                      child: Text(e.value, style: const TextStyle(fontSize: 28)),
                    ),
                  ))
              .toList(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mine = message.fromMe;
    final caption = message.caption;
    final maxWidth = MediaQuery.of(context).size.width * 0.76;

    final children = <Widget>[];
    for (final a in message.attachments) {
      if (a.isPhoto) {
        children.add(_PhotoTile(
          attachment: a,
          label: mine ? 'Your photo' : 'Photo from $partnerFirstName',
          onTap: () => onOpenPhoto(a),
          onFailed: onLinkFailed,
        ));
      } else if (a.isVoice) {
        children.add(Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: VoiceNotePlayer(
            seed: a.id ?? message.id,
            durationSeconds: a.durationSeconds,
            resolveUrl: () => resolveUrl(a),
            onLinkFailed: onLinkFailed,
          ),
        ));
      }
    }
    if (caption.isNotEmpty) {
      children.add(Padding(
        padding: EdgeInsets.fromLTRB(16, children.isEmpty ? 14 : 10, 16, 14),
        child: Text(caption, style: AppTextStyles.body()),
      ));
    }

    // Group reactions: 🙏 1, ❤️ 2 …
    final counts = <String, int>{};
    for (final r in message.reactions) {
      counts[r.emoji] = (counts[r.emoji] ?? 0) + 1;
    }

    return GestureDetector(
      onLongPress: () => _showReactionPicker(context),
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppDimens.space3),
        child: Column(
          crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: Container(
                padding: message.attachments.isNotEmpty && message.attachments.first.isPhoto
                    ? const EdgeInsets.all(6)
                    : EdgeInsets.zero,
                decoration: BoxDecoration(
                  color: mine ? AppColors.lime.withOpacity(0.10) : AppColors.cream.withOpacity(0.06),
                  border: Border.all(
                    color: mine ? AppColors.lime.withOpacity(0.45) : AppColors.cream.withOpacity(0.12),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: children.isEmpty
                      ? [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                            child: Text(message.body, style: AppTextStyles.body()),
                          ),
                        ]
                      : children,
                ),
              ),
            ),
            if (counts.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(
                  spacing: 6,
                  children: [
                    for (final e in counts.entries)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.cream.withOpacity(0.06),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: AppColors.cream.withOpacity(0.15)),
                        ),
                        child: Text('${_emojiByReaction[e.key] ?? e.key} ${e.value}', style: AppTextStyles.secondary(color: AppColors.cream)),
                      ),
                  ],
                ),
              ),
            if (meta != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(meta!, style: AppTextStyles.secondary()),
              ),
          ],
        ),
      ),
    );
  }
}

class _PhotoTile extends StatefulWidget {
  const _PhotoTile({required this.attachment, required this.label, required this.onTap, required this.onFailed});

  final MessageAttachment attachment;
  final String label;
  final VoidCallback onTap;
  final Future<void> Function() onFailed;

  @override
  State<_PhotoTile> createState() => _PhotoTileState();
}

class _PhotoTileState extends State<_PhotoTile> {
  bool _reported = false;

  @override
  void didUpdateWidget(covariant _PhotoTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.attachment.url != widget.attachment.url) _reported = false;
  }

  Widget _placeholder({bool loading = false}) => Container(
        color: const Color(0xFF232612),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            loading
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.lime))
                : Icon(Icons.image_outlined, color: AppColors.muted.withOpacity(0.8), size: 30),
            const SizedBox(height: 8),
            Text(widget.label, style: AppTextStyles.secondary()),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      child: SizedBox(
        width: double.infinity,
        height: 200,
        child: widget.attachment.url.isEmpty
            ? _placeholder()
            : Image.network(
                widget.attachment.url,
                fit: BoxFit.cover,
                loadingBuilder: (context, child, progress) => progress == null ? child : _placeholder(loading: true),
                errorBuilder: (context, error, stack) {
                  // Likely an expired 1-hour link — refresh the thread once.
                  if (!_reported) {
                    _reported = true;
                    WidgetsBinding.instance.addPostFrameCallback((_) => widget.onFailed());
                  }
                  return _placeholder();
                },
              ),
      ),
    );
  }
}

class _PhotoViewer extends StatelessWidget {
  const _PhotoViewer({required this.url, required this.onFailed});

  final String url;
  final Future<void> Function() onFailed;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: AppColors.cream,
        elevation: 0,
      ),
      body: Center(
        child: InteractiveViewer(
          maxScale: 4,
          child: Image.network(
            url,
            fit: BoxFit.contain,
            loadingBuilder: (context, child, progress) =>
                progress == null ? child : const CircularProgressIndicator(color: AppColors.lime),
            errorBuilder: (context, error, stack) {
              WidgetsBinding.instance.addPostFrameCallback((_) => onFailed());
              return Padding(
                padding: const EdgeInsets.all(AppDimens.pageMargin),
                child: Text(
                  "This photo couldn't load. Go back and tap it again.",
                  style: AppTextStyles.secondary(),
                  textAlign: TextAlign.center,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
