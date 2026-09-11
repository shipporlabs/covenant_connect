import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../data/mock_data.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/avatar_placeholder.dart';
import '../../widgets/screen_header.dart';

/// The conversation list living under the "Chats" tab. The design only
/// shows the full-screen conversation (image 7); this list is the natural
/// entry point into it so the tab has its own landing content.
class ChatListScreen extends StatelessWidget {
  const ChatListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final conversations = MockData.conversations;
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
                child: ListView.separated(
                  itemCount: conversations.length,
                  separatorBuilder: (_, __) => const SizedBox(height: AppDimens.space3),
                  itemBuilder: (context, i) {
                    final c = conversations[i];
                    return InkWell(
                      onTap: () => context.push('/chats/${c.id}'),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 52,
                            height: 52,
                            child: Stack(
                              children: [
                                AvatarPlaceholder(borderRadius: 26, seed: c.avatarSeed),
                                if (c.online)
                                  Positioned(
                                    right: 0,
                                    bottom: 0,
                                    child: Container(
                                      width: 12,
                                      height: 12,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: AppColors.lime,
                                        border: Border.all(color: AppColors.inkDeep, width: 2),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: AppDimens.space3),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(c.name, style: AppTextStyles.bodyBold()),
                                const SizedBox(height: 2),
                                Text(
                                  c.lastMessage,
                                  style: AppTextStyles.secondary(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          Text(c.time, style: AppTextStyles.secondary()),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
