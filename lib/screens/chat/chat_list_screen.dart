import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../config/app_config.dart';
import '../../models/conversation.dart';
import '../../repositories/messaging_repository.dart';
import '../../services/backend_error.dart';
import '../../services/public_api_client.dart';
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

  /// True when `/api/public/mobile/conversations` itself 404s — i.e. the
  /// endpoint isn't deployed yet, not that the member just has no
  /// conversations. Shown as its own "come back later" state with a
  /// retry button instead of the raw `PublicEndpointNotExposedException`
  /// text, which used to surface verbatim via `BackendError.showSnackBar`.
  bool _unavailable = false;

  Timer? _autoRefreshTimer;

  @override
  void initState() {
    super.initState();
    _load();
    // "Let refresh auto" — poll quietly in the background while this
    // tab is open so new messages/conversations show up without the
    // member having to remember to pull-to-refresh. Silent on failure
    // (no snackbar spam); the manual refresh button and pull-to-refresh
    // still report errors directly.
    _autoRefreshTimer = Timer.periodic(const Duration(seconds: 25), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final result = await _repository.fetchConversations();
      if (mounted) {
        setState(() {
          _conversations = result.conversations;
          _unavailable = false;
        });
      }
    } on PublicEndpointNotExposedException {
      // The endpoint isn't live on the backend yet — show a clear,
      // actionable empty-state instead of the raw "raise it as a
      // ticket" developer message, and don't spam a snackbar on every
      // silent auto-refresh retry.
      if (mounted) setState(() => _unavailable = true);
    } catch (error) {
      if (mounted && !silent) BackendError.showSnackBar(context, error);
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
              ScreenHeader(
                title: 'Chats',
                subtitle: 'Conversations open after a Pray & Connect',
                trailing: _RefreshButton(loading: _loading, onTap: () => _load()),
              ),
              const SizedBox(height: AppDimens.space4),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
                    : _unavailable
                        ? RefreshIndicator(
                            onRefresh: _load,
                            color: AppColors.lime,
                            child: ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: AppDimens.space8),
                                  child: Column(
                                    children: [
                                      const Icon(Icons.chat_bubble_outline, color: AppColors.muted, size: 32),
                                      const SizedBox(height: AppDimens.space3),
                                      Text(
                                        "Messaging isn't available right now.",
                                        style: AppTextStyles.bodyBold(),
                                        textAlign: TextAlign.center,
                                      ),
                                      const SizedBox(height: AppDimens.space2),
                                      Text(
                                        "We're having trouble reaching conversations — pull down or tap retry.",
                                        style: AppTextStyles.secondary(),
                                        textAlign: TextAlign.center,
                                      ),
                                      const SizedBox(height: AppDimens.space4),
                                      TextButton(
                                        onPressed: () => _load(),
                                        child: Text('Retry', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          )
                        : _conversations.isEmpty
                        ? RefreshIndicator(
                            onRefresh: _load,
                            color: AppColors.lime,
                            child: ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: AppDimens.space8),
                                  child: Center(
                                    child: Text(
                                      'No conversations yet — accepted Pray & Connect requests will show up here.',
                                      style: AppTextStyles.secondary(),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                ),
                              ],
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

/// A visible, always-tappable refresh affordance for the header — the
/// member asked for a manual refresh option they can see and use, not
/// just the pull-to-refresh gesture on the list below. Matches the
/// Browse screen's existing refresh-icon pattern.
class _RefreshButton extends StatelessWidget {
  const _RefreshButton({required this.loading, required this.onTap});

  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: loading ? null : onTap,
      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
      child: Padding(
        padding: const EdgeInsets.all(AppDimens.space2),
        child: loading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.lime),
              )
            : const Icon(Icons.refresh, color: AppColors.cream, size: 22),
      ),
    );
  }
}
