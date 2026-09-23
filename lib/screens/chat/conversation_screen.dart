import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/app_config.dart';
import '../../models/message.dart';
import '../../models/profile.dart';
import '../../repositories/messaging_repository.dart';
import '../../repositories/profile_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/member_avatar.dart';

/// A single conversation, matching image 7: no bottom nav (the message
/// input bar takes its place), no bubble fills — partner messages sit
/// behind a 3px (1dp) lime rule, own messages are right-aligned with no
/// rule at all.
///
/// [otherProfileId] is the other member's `profiles.id` — the v2 guide
/// confirms `messages` has no `connection_id`/thread id at all, so a
/// "conversation" is identified purely by the two members' profile ids
/// (see MessagingRepository.fetchMessages). This replaces the earlier
/// `conversationId` that pointed at a `connection_requests.id`.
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
  List<Message> _messages = [];
  Profile? _otherProfile;
  String? _myProfileId;
  bool _loading = true;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final myProfileId = (await _profileRepository.myProfile()).id;
      final otherProfileId = widget.otherProfileId;

      final otherProfile = await _profileRepository.profileDetails(otherProfileId);
      final canSend = await _messagingRepository.canSendMessage(otherProfileId);
      if (!canSend && mounted) {
        BackendError.showSnackBar(context, StateError("This chat isn't open yet."));
      }

      final messages = await _messagingRepository.fetchMessages(otherProfileId);

      // Realtime only carries messages addressed to me (see
      // MessagingRepository.subscribeToIncoming's doc comment) — filter
      // to this specific thread's sender.
      _channel = _messagingRepository.subscribeToIncoming(myProfileId, (message) {
        if (!mounted || message.senderId != otherProfileId) return;
        setState(() => _messages = [..._messages, message]);
      });

      if (mounted) {
        setState(() {
          _myProfileId = myProfileId;
          _otherProfile = otherProfile;
          _messages = messages;
        });
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final text = _composeController.text.trim();
    final myProfileId = _myProfileId;
    if (text.isEmpty || _sending || myProfileId == null) return;
    setState(() => _sending = true);
    try {
      await _messagingRepository.sendMessage(recipientProfileId: widget.otherProfileId, body: text);
      _composeController.clear();
      // Realtime only delivers messages addressed to me (see
      // MessagingRepository.subscribeToIncoming), so my own sent message
      // is appended locally rather than waited on.
      if (mounted) {
        setState(() => _messages = [
              ..._messages,
              Message(
                id: 'local-${DateTime.now().microsecondsSinceEpoch}',
                senderId: myProfileId,
                recipientId: widget.otherProfileId,
                body: text,
                createdAt: DateTime.now(),
              ),
            ]);
      }
    } catch (error) {
      // Covers both the client-side PhoneNumberBlockedException and any
      // server-side rejection (quota, trigger, RLS) — either way, the
      // guide's rule is to show the error, not guess a nicer one.
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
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
                          profile?.lastActive != null
                              ? 'Active ${_relativeTime(profile!.lastActive!)}'
                              : '',
                          style: AppTextStyles.secondary(),
                        ),
                      ],
                    ),
                  ),
                  if (profile != null)
                    TextButton(
                      onPressed: () {},
                      child: Text('View profile', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                    ),
                ],
              ),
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
                        isMine: _messages[i].senderId == _myProfileId,
                      ),
                    ),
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
                            style: AppTextStyles.body(),
                            decoration: InputDecoration(
                              hintText: 'Write a message...',
                              hintStyle: AppTextStyles.secondary(),
                              border: InputBorder.none,
                              isDense: true,
                            ),
                            onSubmitted: (_) => _send(),
                          ),
                        ),
                        GestureDetector(
                          onTap: _sending ? null : _send,
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _sending ? AppColors.lime.withOpacity(0.4) : AppColors.lime,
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

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, required this.senderName, required this.isMine});

  final Message message;
  final String senderName;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final time = TimeOfDay.fromDateTime(message.createdAt.toLocal()).format(context);

    if (isMine) {
      return Padding(
        padding: const EdgeInsets.only(bottom: AppDimens.space6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: Text(message.body, textAlign: TextAlign.right, style: AppTextStyles.body()),
            ),
            const SizedBox(height: 4),
            Text(time, style: AppTextStyles.secondary(color: AppColors.lime)),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: AppDimens.space6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(senderName, style: AppTextStyles.bodyBold()),
          const SizedBox(height: AppDimens.space1),
          Container(
            padding: const EdgeInsets.only(left: AppDimens.space3),
            decoration: const BoxDecoration(
              border: Border(left: BorderSide(color: AppColors.lime, width: AppDimens.chatRuleWidth)),
            ),
            child: Text(message.body, style: AppTextStyles.body()),
          ),
          const SizedBox(height: 4),
          Text(time, style: AppTextStyles.secondary()),
        ],
      ),
    );
  }
}
