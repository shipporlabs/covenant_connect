import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_card.dart';
import '../../widgets/avatar_placeholder.dart';

/// Design reference note: the uploaded "13-profile-settings.svg" could not
/// be read (it wasn't decoded as an image and wasn't present on disk), so
/// this screen and ProfileSettingsScreen were built to match the visual
/// language of the other 10 screens rather than traced from that file.
/// Swap in the real layout once you can share it as a PNG/JPG.
class ProfileHomeScreen extends StatelessWidget {
  const ProfileHomeScreen({super.key});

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
              const SizedBox(height: AppDimens.space4),
              Row(
                children: [
                  SizedBox(width: 64, height: 64, child: AvatarPlaceholder(borderRadius: AppDimens.radiusCard)),
                  const SizedBox(width: AppDimens.space4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Grace Adaeze', style: AppTextStyles.displaySmall()),
                        const SizedBox(height: 2),
                        Text('Lagos, Nigeria · Silver member', style: AppTextStyles.secondary()),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppDimens.space8),
              _MenuTile(
                icon: Icons.workspace_premium_outlined,
                title: 'Membership',
                subtitle: 'You are on Silver',
                onTap: () => context.push('/profile/membership'),
              ),
              const SizedBox(height: AppDimens.space3),
              _MenuTile(
                icon: Icons.settings_outlined,
                title: 'Settings',
                subtitle: 'Account, notifications, privacy',
                onTap: () => context.push('/profile/settings'),
              ),
              const SizedBox(height: AppDimens.space3),
              _MenuTile(
                icon: Icons.quiz_outlined,
                title: 'Spotlight answers',
                subtitle: 'Edit your questionnaire responses',
                onTap: () => context.push('/questionnaire'),
              ),
              const SizedBox(height: AppDimens.space3),
              _MenuTile(
                icon: Icons.help_outline,
                title: 'Help & support',
                subtitle: 'FAQs, contact the team',
                onTap: () {},
              ),
              const Spacer(),
              Center(
                child: TextButton(
                  onPressed: () => context.go('/welcome'),
                  child: Text('Sign out', style: AppTextStyles.bodyBold(color: AppColors.alert)),
                ),
              ),
              const SizedBox(height: AppDimens.space4),
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({required this.icon, required this.title, required this.subtitle, required this.onTap});

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      child: Row(
        children: [
          Icon(icon, color: AppColors.lime, size: 22),
          const SizedBox(width: AppDimens.space3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTextStyles.bodyBold()),
                const SizedBox(height: 2),
                Text(subtitle, style: AppTextStyles.secondary()),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: AppColors.muted, size: 20),
        ],
      ),
    );
  }
}
