import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/profile.dart';
import '../../repositories/auth_repository.dart';
import '../../repositories/notifications_repository.dart';
import '../../repositories/profile_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_card.dart';

/// Design reference note: the uploaded "13-profile-settings.svg" could
/// not be read (it wasn't decoded as an image and wasn't present on
/// disk), so this screen was built to match the visual language of the
/// other screens rather than traced from that file.
///
/// Notification toggles are rendered dynamically from whatever boolean
/// columns `notification_preferences` actually returns, rather than
/// hard-coded switch names — the guide only describes the shape ("per-
/// event email/in-app switches plus the master `email_enabled` switch")
/// without giving exact column names (§2). Once you have
/// `src/integrations/supabase/types.ts`, you can replace this with a
/// fixed list of switches with friendlier labels if you'd rather not
/// derive them from the column name.
class ProfileSettingsScreen extends StatefulWidget {
  const ProfileSettingsScreen({super.key});

  @override
  State<ProfileSettingsScreen> createState() => _ProfileSettingsScreenState();
}

class _ProfileSettingsScreenState extends State<ProfileSettingsScreen> {
  final _authRepository = AuthRepository();
  final _profileRepository = ProfileRepository();
  final _notificationsRepository = NotificationsRepository();

  Profile? _profile;
  Map<String, dynamic> _preferences = {};
  bool _loading = true;
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final profile = await _profileRepository.myProfile();
      final preferences = await _notificationsRepository.fetchPreferences();
      if (mounted) {
        setState(() {
          _profile = profile;
          _preferences = preferences;
        });
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _togglePreference(String column, bool value) async {
    setState(() => _preferences = {..._preferences, column: value});
    try {
      await _notificationsRepository.updatePreference(column, value);
    } catch (error) {
      // Roll back on failure and surface the backend's reason.
      setState(() => _preferences = {..._preferences, column: !value});
      if (mounted) BackendError.showSnackBar(context, error);
    }
  }

  Future<void> _confirmDeleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.ink,
        title: Text('Delete your account?', style: AppTextStyles.bodyBold()),
        content: Text(
          "This submits a deletion request to the Covenant Connect team. This can't be undone once processed.",
          style: AppTextStyles.body(),
        ),
        actions: [
          TextButton(onPressed: () => context.pop(false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => context.pop(true),
            child: Text('Delete', style: AppTextStyles.bodyBold(color: AppColors.alert)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _deleting = true);
    try {
      await _authRepository.requestAccountDeletion();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Deletion request submitted.')),
        );
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  /// Columns that describe the row rather than being a toggle switch.
  static const _nonToggleColumns = {'id', 'user_id', 'email_address', 'created_at', 'updated_at'};

  @override
  Widget build(BuildContext context) {
    final toggleEntries = _preferences.entries
        .where((e) => !_nonToggleColumns.contains(e.key) && e.value is bool)
        .toList();

    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
            : SingleChildScrollView(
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
                          _SettingsRow(label: 'Name', value: _profile?.name ?? '—'),
                          Divider(height: AppDimens.space6, color: AppColors.cardBorderDark),
                          _SettingsRow(
                            label: 'Email',
                            value: Supabase.instance.client.auth.currentUser?.email ?? '—',
                          ),
                          Divider(height: AppDimens.space6, color: AppColors.cardBorderDark),
                          _SettingsRow(label: 'Phone', value: _profile?.phone ?? 'Add phone number'),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppDimens.space6),
                    if (toggleEntries.isNotEmpty) ...[
                      Text('NOTIFICATIONS', style: AppTextStyles.label(color: AppColors.muted)),
                      const SizedBox(height: AppDimens.space3),
                      AppCard(
                        child: Column(
                          children: [
                            for (var i = 0; i < toggleEntries.length; i++) ...[
                              if (i > 0) Divider(height: AppDimens.space6, color: AppColors.cardBorderDark),
                              _SettingsSwitchRow(
                                label: _humanizeColumn(toggleEntries[i].key),
                                value: toggleEntries[i].value as bool,
                                onChanged: (v) => _togglePreference(toggleEntries[i].key, v),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: AppDimens.space6),
                    ],
                    Text('ACCOUNT ACTIONS', style: AppTextStyles.label(color: AppColors.muted)),
                    const SizedBox(height: AppDimens.space3),
                    AppCard(
                      onTap: _deleting ? null : _confirmDeleteAccount,
                      child: Text(
                        _deleting ? 'Submitting...' : 'Delete account',
                        style: AppTextStyles.bodyBold(color: AppColors.alert),
                      ),
                    ),
                    const SizedBox(height: AppDimens.space6),
                  ],
                ),
              ),
      ),
    );
  }

  static String _humanizeColumn(String column) {
    final words = column.split('_');
    return words.map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1)).join(' ');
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
