import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_card.dart';

class ProfileSettingsScreen extends StatefulWidget {
  const ProfileSettingsScreen({super.key});

  @override
  State<ProfileSettingsScreen> createState() => _ProfileSettingsScreenState();
}

class _ProfileSettingsScreenState extends State<ProfileSettingsScreen> {
  bool _pushNotifications = true;
  bool _faithPromptEmails = true;
  bool _showOnlineStatus = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppDimens.space3),
              Row(
                children: [
                  IconButton(
                    onPressed: () => context.pop(),
                    icon: const Icon(Icons.chevron_left, color: AppColors.cream),
                  ),
                  Text('Settings', style: AppTextStyles.heading()),
                ],
              ),
              const SizedBox(height: AppDimens.space4),
              Text('ACCOUNT', style: AppTextStyles.label(color: AppColors.muted)),
              const SizedBox(height: AppDimens.space3),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SettingsRow(label: 'Name', value: 'Grace Adaeze'),
                    Divider(height: AppDimens.space6, color: AppColors.cardBorderDark),
                    _SettingsRow(label: 'Email', value: 'grace@example.com'),
                    Divider(height: AppDimens.space6, color: AppColors.cardBorderDark),
                    _SettingsRow(label: 'Phone', value: 'Add phone number'),
                  ],
                ),
              ),
              const SizedBox(height: AppDimens.space6),
              Text('NOTIFICATIONS', style: AppTextStyles.label(color: AppColors.muted)),
              const SizedBox(height: AppDimens.space3),
              AppCard(
                child: Column(
                  children: [
                    _SettingsSwitchRow(
                      label: 'Push notifications',
                      value: _pushNotifications,
                      onChanged: (v) => setState(() => _pushNotifications = v),
                    ),
                    Divider(height: AppDimens.space6, color: AppColors.cardBorderDark),
                    _SettingsSwitchRow(
                      label: 'Faith prompt emails',
                      value: _faithPromptEmails,
                      onChanged: (v) => setState(() => _faithPromptEmails = v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppDimens.space6),
              Text('PRIVACY', style: AppTextStyles.label(color: AppColors.muted)),
              const SizedBox(height: AppDimens.space3),
              AppCard(
                child: _SettingsSwitchRow(
                  label: 'Show online status',
                  value: _showOnlineStatus,
                  onChanged: (v) => setState(() => _showOnlineStatus = v),
                ),
              ),
              const SizedBox(height: AppDimens.space6),
              Text('ACCOUNT ACTIONS', style: AppTextStyles.label(color: AppColors.muted)),
              const SizedBox(height: AppDimens.space3),
              AppCard(
                onTap: () {},
                child: Text('Deactivate account', style: AppTextStyles.bodyBold(color: AppColors.alert)),
              ),
              const SizedBox(height: AppDimens.space6),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label, style: AppTextStyles.body())),
        Text(value, style: AppTextStyles.secondary(color: AppColors.cream)),
      ],
    );
  }
}

class _SettingsSwitchRow extends StatelessWidget {
  const _SettingsSwitchRow({required this.label, required this.value, required this.onChanged});
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label, style: AppTextStyles.body())),
        Switch(
          value: value,
          onChanged: onChanged,
          activeColor: AppColors.ink,
          activeTrackColor: AppColors.lime,
          inactiveThumbColor: AppColors.muted,
          inactiveTrackColor: AppColors.cardFillDark,
        ),
      ],
    );
  }
}
