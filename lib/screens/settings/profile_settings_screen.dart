import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../models/profile.dart';
import '../../repositories/auth_repository.dart';
import '../../repositories/notifications_repository.dart';
import '../../repositories/profile_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';

/// Matches "19-profile-settings" / "13-profile-settings.svg", now that
/// those were actually readable (the earlier build of this screen never
/// saw them and was built from the visual language of the rest of the
/// app instead).
///
/// Notification toggles are still rendered dynamically from whatever
/// boolean columns `notification_preferences` actually returns, rather
/// than hard-coded switch names — the guide only describes the shape
/// ("per-event email/in-app switches plus the master `email_enabled`
/// switch") without giving exact column names (§2).
///
/// "Profile completeness" has no backend field in the guide — it's
/// computed client-side here as a rough fraction of filled-in Profile
/// fields, purely for display. Swap in a real `profile_completeness`
/// value from the backend if one ever ships.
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

  Future<void> _editPreferredAgeRange() async {
    final profile = _profile;
    final minController = TextEditingController(text: (profile?.preferredMinAge ?? 25).toString());
    final maxController = TextEditingController(text: (profile?.preferredMaxAge ?? 40).toString());
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.ink,
        title: Text('Preferred match age', style: AppTextStyles.bodyBold()),
        content: Row(
          children: [
            Expanded(
              child: TextField(
                controller: minController,
                keyboardType: TextInputType.number,
                style: AppTextStyles.body(),
                decoration: InputDecoration(labelText: 'Min', labelStyle: AppTextStyles.secondary()),
              ),
            ),
            const SizedBox(width: AppDimens.space3),
            Expanded(
              child: TextField(
                controller: maxController,
                keyboardType: TextInputType.number,
                style: AppTextStyles.body(),
                decoration: InputDecoration(labelText: 'Max', labelStyle: AppTextStyles.secondary()),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => context.pop(false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => context.pop(true),
            child: Text('Save', style: AppTextStyles.bodyBold(color: AppColors.lime)),
          ),
        ],
      ),
    );
    if (saved != true) return;
    final min = int.tryParse(minController.text);
    final max = int.tryParse(maxController.text);
    if (min == null || max == null) return;
    try {
      await _profileRepository.updateMyProfile({'preferred_min_age': min, 'preferred_max_age': max});
      await _load();
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    }
  }

  void _infoDialog(String title, String body) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.ink,
        title: Text(title, style: AppTextStyles.bodyBold()),
        content: Text(body, style: AppTextStyles.body()),
        actions: [
          TextButton(onPressed: () => context.pop(), child: Text('OK', style: AppTextStyles.bodyBold(color: AppColors.lime))),
        ],
      ),
    );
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

  double get _profileCompleteness {
    final profile = _profile;
    if (profile == null) return 0;
    final fields = <Object?>[
      profile.name,
      profile.photoUrl,
      profile.age,
      profile.gender,
      profile.location,
      profile.denomination,
      profile.maritalStatus,
      profile.goal,
      profile.timeline,
      profile.profession,
      profile.values.isNotEmpty ? true : null,
      profile.interests.isNotEmpty ? true : null,
    ];
    final filled = fields.where((f) => f != null).length;
    return filled / fields.length;
  }

  @override
  Widget build(BuildContext context) {
    final toggleEntries = _preferences.entries
        .where((e) => !_nonToggleColumns.contains(e.key) && e.value is bool)
        .toList();
    final profile = _profile;
    final completenessPct = (_profileCompleteness * 100).round();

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
                    Text('Profile & settings', style: AppTextStyles.heading().copyWith(fontSize: 18)),
                    const SizedBox(height: AppDimens.space4),
                    Row(
                      children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(color: AppColors.cardFillActive, shape: BoxShape.circle),
                          alignment: Alignment.center,
                          child: Text(
                            (profile?.name?.isNotEmpty == true ? profile!.name![0] : '?').toUpperCase(),
                            style: AppTextStyles.displaySmall(color: AppColors.lime),
                          ),
                        ),
                        const SizedBox(width: AppDimens.space4),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(profile?.name ?? 'Member', style: AppTextStyles.displaySmall().copyWith(fontSize: 16)),
                              const SizedBox(height: 2),
                              Text(
                                '${profile?.displayTier ?? 'Seeker'} member${profile?.location != null ? ' · ${profile!.location}' : ''}',
                                style: AppTextStyles.secondary(),
                              ),
                              const SizedBox(height: AppDimens.space1),
                              TextButton(
                                style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: Size.zero),
                                onPressed: () {},
                                child: Text('Edit profile', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppDimens.space4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Profile completeness', style: AppTextStyles.secondary()),
                        Text('$completenessPct%', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                      ],
                    ),
                    const SizedBox(height: AppDimens.space2),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: _profileCompleteness,
                        minHeight: 5,
                        backgroundColor: AppColors.cardBorderDark,
                        valueColor: const AlwaysStoppedAnimation(AppColors.lime),
                      ),
                    ),
                    const SizedBox(height: AppDimens.space6),
                    Text('ACCOUNT', style: AppTextStyles.label(color: AppColors.muted)),
                    const SizedBox(height: AppDimens.space3),
                    _NavRow(label: 'Plan & billing', onTap: () => context.push('/profile/membership')),
                    _NavRow(
                      label: 'Receipts and Invoices',
                      onTap: () => _infoDialog(
                        'Receipts and invoices',
                        'Your invoice history will be listed here once you have a billing history.',
                      ),
                    ),
                    const SizedBox(height: AppDimens.space6),
                    Text('MATCHING', style: AppTextStyles.label(color: AppColors.muted)),
                    const SizedBox(height: AppDimens.space3),
                    _NavRow(
                      label: 'Photos & intro video',
                      onTap: () => _infoDialog('Photos & intro video', 'Manage your gallery from your profile — this shortcut will jump there in a future update.'),
                    ),
                    _NavRow(
                      label: 'ID verification · ${profile?.isVerified == true ? 'Approved' : 'Pending'}',
                      onTap: () => _infoDialog(
                        'ID verification',
                        profile?.isVerified == true
                            ? 'Your ID has been verified.'
                            : 'Your ID verification is still pending review.',
                      ),
                    ),
                    _NavRow(
                      label: 'Preferred match age · ${profile?.preferredMinAge ?? '—'}-${profile?.preferredMaxAge ?? '—'}',
                      onTap: _editPreferredAgeRange,
                    ),
                    const SizedBox(height: AppDimens.space6),
                    if (toggleEntries.isNotEmpty) ...[
                      Text('NOTIFICATIONS', style: AppTextStyles.label(color: AppColors.muted)),
                      const SizedBox(height: AppDimens.space3),
                      for (var i = 0; i < toggleEntries.length; i++) ...[
                        _SwitchRow(
                          label: _humanizeColumn(toggleEntries[i].key),
                          value: toggleEntries[i].value as bool,
                          onChanged: (v) => _togglePreference(toggleEntries[i].key, v),
                        ),
                        if (i < toggleEntries.length - 1) Divider(height: AppDimens.space4, color: AppColors.cardBorderDark),
                      ],
                      const SizedBox(height: AppDimens.space6),
                    ],
                    Text('PRIVACY & SUPPORT', style: AppTextStyles.label(color: AppColors.muted)),
                    const SizedBox(height: AppDimens.space3),
                    _NavRow(
                      label: 'Who can see my profile',
                      onTap: () => _infoDialog(
                        'Who can see my profile',
                        'Visibility is controlled by your membership tier and matching preferences today. Dedicated privacy controls aren\'t exposed by the backend yet.',
                      ),
                    ),
                    _NavRow(
                      label: 'Blocked members',
                      onTap: () => _infoDialog(
                        'Blocked members',
                        'A "report" action exists per conversation, but there\'s no list-blocked-members endpoint in the backend yet.',
                      ),
                    ),
                    _NavRow(
                      label: 'Help & report a concern',
                      onTap: () => _infoDialog('Help & report a concern', 'Reach the team at support@covenantconnect.app.'),
                    ),
                    const SizedBox(height: AppDimens.space6),
                    TextButton(
                      style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: Size.zero, alignment: Alignment.centerLeft),
                      onPressed: _deleting ? null : _confirmDeleteAccount,
                      child: Text(
                        _deleting ? 'Submitting...' : 'Delete my account',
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

class _NavRow extends StatelessWidget {
  const _NavRow({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppDimens.space3),
        child: Row(
          children: [
            Expanded(child: Text(label, style: AppTextStyles.body())),
            const Icon(Icons.chevron_right, size: 18, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({required this.label, required this.value, required this.onChanged});
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppDimens.space2),
      child: Row(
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
      ),
    );
  }
}
