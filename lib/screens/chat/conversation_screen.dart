import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/app_config.dart';
import '../../models/chat_message.dart';
import '../../models/profile.dart';
import '../../repositories/home_repository.dart';
import '../../repositories/messaging_repository.dart';
import '../../repositories/profile_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/member_avatar.dart';
import '../../widgets/number_exchange_strip.dart';

/// A single conversation, matching image 7: no bottom nav (the message
/// input bar takes its place), no bubble fills — partner messages sit
/// behind a 3px (1dp) lime rule, own messages are right-aligned with no
/// rule at all.
///
/// Rebuilt against the **confirmed** v3.2 mobile API guide's REST
/// endpoints (`GET/POST /messages`, `GET /suggestions`) instead of direct
/// `messages` table access — see `MessagingRepository`. `can_message` and
/// whether the thread needs an icebreaker nudge both come from the
/// server now, rather than a separate `can_send_message` RPC call.
///
/// [otherProfileId] is still the other member's `profiles.id` — the REST
/// endpoint is keyed the same way (`?with=<profileId>`).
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
  final _scrollController = ScrollController();

  RealtimeChannel? _channel;
  List<ChatMessage> _messages = [];
  Profile? _otherProfile;
  String? _myProfileId;
  bool _canMessage = true;
  MessageSuggestions? _suggestions;
  bool _loading = true;
  bool _sending = false;
  final _exchangeKey = GlobalKey<NumberExchangeStripState>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Per the guide's own usage note: show suggestion chips "when a
  /// thread is empty or has been quiet for 24 hours or more."
  bool get _shouldShowSuggestions {
    if (_messages.isEmpty) return true;
    return DateTime.now().difference(_messages.last.createdAt) >= const Duration(hours: 24);
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      // v3.6: my profile id is me.id from GET /home.
      final myProfileId = (await HomeRepository().me()).me.id;
      final otherProfileId = widget.otherProfileId;

      final otherProfile = await _profileRepository.profileDetails(otherProfileId);
      final page = await _messagingRepository.fetchMessages(withProfileId: otherProfileId);

      _channel = _messagingRepository.subscribeToIncoming(myProfileId, (message) {
        if (!mounted) return;
        setState(() => _messages = [..._messages, message]);
      });

      if (mounted) {
        setState(() {
          _myProfileId = myProfileId;
          _otherProfile = otherProfile;
          _messages = page.messages;
          _canMessage = page.canMessage;
        });
      }

      if (_shouldShowSuggestions) {
        _loadSuggestions();
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadSuggestions() async {
    try {
      final suggestions = await _messagingRepository.fetchSuggestions(widget.otherProfileId);
      if (mounted) setState(() => _suggestions = suggestions);
    } catch (_) {
      // Suggestions are a nice-to-have — never block the thread on them.
    }
  }

  Future<void> _send() async {
    final text = _composeController.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final sent = await _messagingRepository.sendMessage(to: widget.otherProfileId, body: text);
      _composeController.clear();
      if (mounted) {
        setState(() {
          _messages = [..._messages, sent];
          _suggestions = null;
        });
      }
    } catch (error) {
      // Covers the client-side PhoneNumberBlockedException and every
      // confirmed server rejection (phone_detected, not_connected,
      // blocked, suspended, empty) — the guide's own `message` is what
      // PublicApiException.toString() returns, so just show it.
      if (!mounted) return;
      final m = error.toString().toLowerCase();
      if (error is PhoneNumberBlockedException || m.contains('phone_detected') || m.contains("phone numbers can't be shared")) {
        // v3.7 §4.6: point the member at the number exchange strip.
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Phone numbers can't be shared in chat. Use the number exchange at the top of this chat."),
        ));
        _exchangeKey.currentState?.reload();
      } else {
        BackendError.showSnackBar(context, error);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _react(ChatMessage message, String emoji) async {
    try {
      await _messagingRepository.react(message.id, emoji);
      await _load();
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    }
  }

  void _applySuggestion(String text) {
    _composeController.text = text;
    _composeController.selection = TextSelection.collapsed(offset: text.length);
  }

  @override
  void dispose() {
    if (_channel != null) Supabase.instance.client.removeChannel(_channel!);
    _composeController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: AppColors.inkDeep,
        body: Center(child: CircularProgressIndicator(color: AppColors.lime)),
      );
    }

    final profile = _otherProfile;

    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space3, AppDimens.pageMargin, AppDimens.space3),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => context.pop(),
                    icon: const Icon(Icons.chevron_left, color: AppColors.cream),
                  ),
                  SizedBox(
                    width: 40,
                    height: 40,
                    child: MemberAvatar(
                      storagePath: profile?.photoUrl,
                      bucket: AppConfig.bucketProfilePhotos,
                      borderRadius: 20,
                    ),
                  ),
                  const SizedBox(width: AppDimens.space3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(profile?.name ?? 'Member', style: AppTextStyles.bodyBold()),
                        Text(
                          profile?.lastActive != null ? 'Active ${_relativeTime(profile!.lastActive!)}' : '',
                          style: AppTextStyles.secondary(),
                        ),
                      ],
                    ),
                  ),
                  if (profile != null)
                    TextButton(
                      onPressed: () => context.push('/matches/member/${profile.id}'),
                      child: Text('View profile', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                    ),
                ],
              ),
            ),
            // v3.7 screens 17–20: only once the two are connected.
            if (_canMessage && profile != null)
              NumberExchangeStrip(
                key: _exchangeKey,
                partnerId: widget.otherProfileId,
                partnerName: profile.name ?? 'them',
                myProfileId: _myProfileId,
              ),
            Expanded(
              child: _messages.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
                        child: Text(
                          'Say hello — messages appear here once you start talking.',
                          style: AppTextStyles.secondary(),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
                      itemCount: _messages.length,
                      itemBuilder: (context, i) => _MessageBubble(
                        message: _messages[i],
                        senderName: profile?.name ?? 'Member',
                        onReact: (emoji) => _react(_messages[i], emoji),
                      ),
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
            if (_canMessage && _suggestions != null && !_suggestions!.isEmpty) _SuggestionsBar(
              suggestions: _suggestions!,
              onTap: _applySuggestion,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, 0, AppDimens.pageMargin, AppDimens.space3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppDimens.space4, vertical: AppDimens.space3),
                    decoration: BoxDecoration(
                      color: AppColors.cardFillDark,
                      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                      border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _composeController,
                            enabled: _canMessage,
                            style: AppTextStyles.body(),
                            decoration: InputDecoration(
                              hintText: _canMessage ? 'Write a message...' : 'Chat opens after Pray & Connect',
                              hintStyle: AppTextStyles.secondary(),
                              border: InputBorder.none,
                              isDense: true,
                            ),
                            onSubmitted: (_) => _send(),
                          ),
                        ),
                        GestureDetector(
                          onTap: (_sending || !_canMessage) ? null : _send,
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: (_sending || !_canMessage) ? AppColors.lime.withOpacity(0.4) : AppColors.lime,
                            ),
                            child: const Icon(Icons.send, size: 16, color: AppColors.ink),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppDimens.space2),
                  Text('Chats open only after a Pray & Connect is accepted', style: AppTextStyles.secondary()),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _relativeTime(DateTime time) {
    final diff = DateTime.now().difference(time);
    if (diff.inMinutes < 5) return 'now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}

/// `personal` first, then `icebreakers`, with `daily_prompt` in its own
/// small card at the top — exactly the order the guide's "How to use it
/// in the app" section asks for. A tap only fills the compose box.
class _SuggestionsBar extends StatelessWidget {
  const _SuggestionsBar({required this.suggestions, required this.onTap});

  final MessageSuggestions suggestions;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final chips = [...suggestions.personal, ...suggestions.icebreakers];
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, 0, AppDimens.pageMargin, AppDimens.space2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (suggestions.dailyPrompt != null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppDimens.space3),
              decoration: BoxDecoration(
                color: AppColors.cardFillActive,
                borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                border: Border.all(color: AppColors.lime.withOpacity(0.4), width: AppDimens.borderWidth),
              ),
              child: Row(
                children: [
                  const Icon(Icons.wb_sunny_outlined, size: 14, color: AppColors.lime),
                  const SizedBox(width: AppDimens.space2),
                  Expanded(child: Text(suggestions.dailyPrompt!, style: AppTextStyles.secondary())),
                ],
              ),
            ),
            const SizedBox(height: AppDimens.space2),
          ],
          if (chips.isNotEmpty)
            SizedBox(
              height: 34,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: chips.length,
                separatorBuilder: (_, __) => const SizedBox(width: AppDimens.space2),
                itemBuilder: (context, i) => GestureDetector(
                  onTap: () => onTap(chips[i]),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.cardFillDark,
                      borderRadius: BorderRadius.circular(AppDimens.radiusPill),
                      border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 220),
                      child: Text(
                        chips[i],
                        style: AppTextStyles.secondary(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, required this.senderName, required this.onReact});

  final ChatMessage message;
  final String senderName;
  final ValueChanged<String> onReact;

  static const _emojiByReaction = {'heart': '❤️', 'prayer': '🙏', 'laugh': '😂', 'celebrate': '🎉'};

  @override
  Widget build(BuildContext context) {
    final time = TimeOfDay.fromDateTime(message.createdAt.toLocal()).format(context);
    final isMine = message.fromMe;

    final reactionRow = message.reactions.isEmpty
        ? null
        : Wrap(
            spacing: 4,
            children: message.reactions
                .map((r) => Text(_emojiByReaction[r.emoji] ?? r.emoji, style: const TextStyle(fontSize: 12)))
                .toList(),
          );

    final attachments = message.attachments.isEmpty
        ? null
        : Column(
            crossAxisAlignment: isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: message.attachments
                .map((a) => Padding(
                      padding: const EdgeInsets.only(bottom: AppDimens.space1),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                        child: a.isPhoto
                            ? Image.network(a.url, width: 160, height: 160, fit: BoxFit.cover)
                            : Container(
                                width: 160,
                                height: 90,
                                color: AppColors.cardFillDark,
                                alignment: Alignment.center,
                                child: const Icon(Icons.play_circle_outline, color: AppColors.lime),
                              ),
                      ),
                    ))
                .toList(),
          );

    void showReactionPicker() {
      showModalBottomSheet<void>(
        context: context,
        backgroundColor: AppColors.ink,
        builder: (context) => SafeArea(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: _emojiByReaction.entries
                .map((e) => GestureDetector(
                      onTap: () {
                        context.pop();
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

    if (isMine) {
      return GestureDetector(
        onLongPress: showReactionPicker,
        child: Padding(
          padding: const EdgeInsets.only(bottom: AppDimens.space6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (attachments != null) attachments,
              Align(
                alignment: Alignment.centerRight,
                child: Text(message.body, textAlign: TextAlign.right, style: AppTextStyles.body()),
              ),
              const SizedBox(height: 4),
              if (reactionRow != null) ...[reactionRow, const SizedBox(height: 4)],
              Text(time, style: AppTextStyles.secondary(color: AppColors.lime)),
            ],
          ),
        ),
      );
    }

    return GestureDetector(
      onLongPress: showReactionPicker,
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppDimens.space6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(senderName, style: AppTextStyles.bodyBold()),
            const SizedBox(height: AppDimens.space1),
            if (attachments != null) attachments,
            Container(
              padding: const EdgeInsets.only(left: AppDimens.space3),
              decoration: const BoxDecoration(
                border: Border(left: BorderSide(color: AppColors.lime, width: AppDimens.chatRuleWidth)),
              ),
              child: Text(message.body, style: AppTextStyles.body()),
            ),
            const SizedBox(height: 4),
            if (reactionRow != null) ...[reactionRow, const SizedBox(height: 4)],
            Text(time, style: AppTextStyles.secondary()),
          ],
        ),
      ),
    );
  }
}
