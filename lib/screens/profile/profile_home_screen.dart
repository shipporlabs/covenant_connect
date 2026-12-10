import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../config/app_config.dart';
import '../../models/profile.dart';
import '../../repositories/auth_repository.dart';
import '../../repositories/profile_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_card.dart';
import '../../widgets/member_avatar.dart';

class ProfileHomeScreen extends StatefulWidget {
  const ProfileHomeScreen({super.key});

  @override
  State<ProfileHomeScreen> createState() => _ProfileHomeScreenState();
}

class _ProfileHomeScreenState extends State<ProfileHomeScreen> {
  final _authRepository = AuthRepository();
  final _profileRepository = ProfileRepository();
  Profile? _profile;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final profile = await _profileRepository.myProfile();
      if (mounted) setState(() => _profile = profile);
    } on NoProfileRowException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.toString()),
            duration: const Duration(seconds: 8),
            action: SnackBarAction(label: 'Start', onPressed: () => context.go('/questionnaire')),
          ),
        );
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _signOut() async {
    await _authRepository.signOut();
    if (mounted) context.go('/welcome');
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppDimens.space4),
              if (_loading)
                const Center(child: CircularProgressIndicator(color: AppColors.lime))
              else
                Row(
                  children: [
                    SizedBox(
                      width: 64,
                      height: 64,
                      child: MemberAvatar(
                        storagePath: profile?.photoUrl,
                        bucket: AppConfig.bucketProfilePhotos,
                        borderRadius: AppDimens.radiusCard,
                      ),
                    ),
                    const SizedBox(width: AppDimens.space4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(profile?.name ?? 'Member', style: AppTextStyles.displaySmall()),
                          const SizedBox(height: 2),
                          Text(
                            '${profile?.location ?? ''} · ${profile?.displayTier ?? 'Seeker'} member',
                            style: AppTextStyles.secondary(),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: AppDimens.space8),
              _MenuTile(
                icon: Icons.edit_outlined,
                title: 'Edit profile',
                subtitle: 'Your details, faith and what you are looking for',
                onTap: () async {
                  await context.push('/profile/settings/edit');
                  if (mounted) _load();
                },
              ),
              const SizedBox(height: AppDimens.space3),
              _MenuTile(
                icon: Icons.workspace_premium_outlined,
                title: 'Membership',
                subtitle: 'You are on ${profile?.displayTier ?? 'Seeker'}',
                onTap: () => context.push('/profile/membership'),
              ),
              const SizedBox(height: AppDimens.space3),
              _MenuTile(
                icon: Icons.stars_outlined,
                title: 'Covenant Points',
                subtitle: 'Your balance, unlocks and activity',
                onTap: () => context.push('/profile/points'),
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
                  onPressed: _signOut,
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