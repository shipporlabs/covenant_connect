import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../config/app_config.dart';
import '../../models/conversation.dart';
import '../../repositories/messaging_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/member_avatar.dart';
import '../../widgets/screen_header.dart';

/// The conversation list under the "Chats" tab — rebuilt against the
/// **confirmed** v3.2 mobile API guide's `GET /api/public/mobile/conversations`,
/// which replaces the earlier approach of building this list client-side
/// from `connection_requests` rows plus a `profile_details` lookup per
/// row. The server now returns the partner profile, a last-message
/// preview, an unread count and `can_message` directly — blocked members
/// are already removed.
class ChatListScreen extends StatefulWidget {
  const ChatListScreen({super.key});

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> {
  final _repository = MessagingRepository();

  List<Conversation> _conversations = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final result = await _repository.fetchConversations();
      if (mounted) setState(() => _conversations = result.conversations);
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppDimens.space3),
              const ScreenHeader(title: 'Chats', subtitle: 'Conversations open after a Pray & Connect'),
              const SizedBox(height: AppDimens.space4),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
                    : _conversations.isEmpty
                        ? Center(
                            child: Text(
                              'No conversations yet — accepted Pray & Connect requests will show up here.',
                              style: AppTextStyles.secondary(),
                              textAlign: TextAlign.center,
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: _load,
                            color: AppColors.lime,
                            child: ListView.separated(
                              itemCount: _conversations.length,
                              separatorBuilder: (_, __) => const SizedBox(height: AppDimens.space3),
                              itemBuilder: (context, i) {
                                final conversation = _conversations[i];
                                final partner = conversation.partner;
                                final lastMessage = conversation.lastMessage;
                                final hasUnread = conversation.unread > 0;
                                return InkWell(
                                  onTap: () => context.push('/chats/${partner.id}'),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 52,
                                        height: 52,
                                        child: MemberAvatar(
                                          storagePath: partner.photoUrl,
                                          bucket: AppConfig.bucketProfilePhotos,
                                          borderRadius: 26,
                                        ),
                                      ),
                                      const SizedBox(width: AppDimens.space3),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    partner.fullName ?? 'Member',
                                                    style: AppTextStyles.bodyBold(),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                if (!conversation.canMessage) ...[
                                                  Icon(Icons.lock_outline, size: 12, color: AppColors.muted),
                                                  const SizedBox(width: 4),
                                                ],
                                              ],
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              lastMessage != null
                                                  ? '${lastMessage.fromMe ? 'You: ' : ''}${lastMessage.body}'
                                                  : (conversation.canMessage ? 'Say hello' : 'Pray & Connect pending'),
                                              style: AppTextStyles.secondary(),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (hasUnread)
                                        Container(
                                          width: 20,
                                          height: 20,
                                          alignment: Alignment.center,
                                          decoration: const BoxDecoration(color: AppColors.lime, shape: BoxShape.circle),
                                          child: Text(
                                            conversation.unread > 9 ? '9+' : '${conversation.unread}',
                                            style: AppTextStyles.label(color: AppColors.ink),
                                          ),
                                        )
                                      else
                                        const Icon(Icons.chevron_right, color: AppColors.muted, size: 18),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
