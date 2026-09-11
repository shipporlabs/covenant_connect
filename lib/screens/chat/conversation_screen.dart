import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../data/mock_data.dart';
import '../../models/chat_message.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/avatar_placeholder.dart';

/// A single conversation, matching image 7 exactly: no bottom nav (the
/// message input bar takes its place), no bubble fills — partner messages
/// sit behind a 3px (1dp) lime rule, own messages are right-aligned with
/// no rule at all.
class ConversationScreen extends StatelessWidget {
  const ConversationScreen({super.key, required this.conversationId});

  final String conversationId;

  @override
  Widget build(BuildContext context) {
    final conversation = MockData.conversations.firstWhere(
      (c) => c.id == conversationId,
      orElse: () => MockData.conversations.first,
    );
    final messages = MockData.conversationMessages;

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
                    child: AvatarPlaceholder(borderRadius: 20, seed: conversation.avatarSeed),
                  ),
                  const SizedBox(width: AppDimens.space3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(conversation.name, style: AppTextStyles.bodyBold()),
                        Row(
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.lime),
                            ),
                            const SizedBox(width: 4),
                            Text(conversation.online ? 'Online now' : 'Offline', style: AppTextStyles.secondary()),
                          ],
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => context.push('/browse/member/1'),
                    child: Text('View profile', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppDimens.space4),
                    decoration: BoxDecoration(
                      color: AppColors.cardFillDark,
                      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                      border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('FAITH PROMPT OF THE DAY', style: AppTextStyles.label(color: AppColors.lime)),
                        const SizedBox(height: AppDimens.space2),
                        Text('What is one prayer God recently answered for you?', style: AppTextStyles.bodyBold()),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppDimens.space6),
                  for (final message in messages) _MessageBubble(message: message, senderName: conversation.name),
                  Text('${conversation.name} is typing', style: AppTextStyles.secondary()),
                  const SizedBox(height: AppDimens.space4),
                ],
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
                            style: AppTextStyles.body(),
                            decoration: InputDecoration(
                              hintText: 'Write a message...',
                              hintStyle: AppTextStyles.secondary(),
                              border: InputBorder.none,
                              isDense: true,
                            ),
                          ),
                        ),
                        Container(
                          width: 36,
                          height: 36,
                          decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.lime),
                          child: const Icon(Icons.send, size: 16, color: AppColors.ink),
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
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, required this.senderName});

  final ChatMessage message;
  final String senderName;

  @override
  Widget build(BuildContext context) {
    final isMe = message.isMe;
    final text = message.text;
    final time = message.time;
    final read = message.read;

    if (isMe) {
      return Padding(
        padding: const EdgeInsets.only(bottom: AppDimens.space6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: Text(text, textAlign: TextAlign.right, style: AppTextStyles.body()),
            ),
            const SizedBox(height: 4),
            Text('$time · ${read ? 'Read' : 'Sent'}', style: AppTextStyles.secondary(color: AppColors.lime)),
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
            child: Text(text, style: AppTextStyles.body()),
          ),
          const SizedBox(height: 4),
          Text(time, style: AppTextStyles.secondary()),
        ],
      ),
    );
  }
}
