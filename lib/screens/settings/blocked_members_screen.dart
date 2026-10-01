import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../repositories/settings_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';

/// `settings/blocked` (v3.2 mobile API guide) — this used to be a stub
/// dialog on the Profile & Settings screen explaining that no
/// list-blocked-members endpoint existed yet. It does now.
class BlockedMembersScreen extends StatefulWidget {
  const BlockedMembersScreen({super.key});

  @override
  State<BlockedMembersScreen> createState() => _BlockedMembersScreenState();
}

class _BlockedMembersScreenState extends State<BlockedMembersScreen> {
  final _repository = SettingsRepository();
  List<Map<String, dynamic>> _blocked = [];
  bool _loading = true;
  String? _unblockingId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final result = await _repository.fetchBlocked();
      // The guide doesn't pin down the exact key name for the list, so
      // this accepts either a bare `blocked` array or the whole section
      // response already being that array.
      final raw = result['blocked'] ?? result['members'] ?? result;
      final list = raw is List ? raw : const [];
      if (mounted) {
        setState(() => _blocked = list.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList());
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _unblock(Map<String, dynamic> entry) async {
    final profileId = (entry['profile_id'] ?? entry['id'])?.toString();
    if (profileId == null) return;
    setState(() => _unblockingId = profileId);
    try {
      await _repository.setBlocked(profileId, blocked: false);
      if (mounted) {
        setState(() => _blocked = _blocked.where((e) => (e['profile_id'] ?? e['id'])?.toString() != profileId).toList());
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _unblockingId = null);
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
              Row(
                children: [
                  IconButton(onPressed: () => context.pop(), icon: const Icon(Icons.chevron_left, color: AppColors.cream)),
                  Expanded(
                    child: Text('BLOCKED MEMBERS', style: AppTextStyles.heading(), textAlign: TextAlign.center),
                  ),
                  const SizedBox(width: 44),
                ],
              ),
              const SizedBox(height: AppDimens.space3),
              Text('Members you have chosen not to see or hear from.', style: AppTextStyles.secondary()),
              const SizedBox(height: AppDimens.space4),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
                    : _blocked.isEmpty
                        ? Center(child: Text("You haven't blocked anyone.", style: AppTextStyles.secondary()))
                        : ListView.separated(
                            itemCount: _blocked.length,
                            separatorBuilder: (_, __) => const SizedBox(height: AppDimens.space3),
                            itemBuilder: (context, i) {
                              final entry = _blocked[i];
                              final profileId = (entry['profile_id'] ?? entry['id'])?.toString();
                              final name = (entry['full_name'] ?? entry['name'] ?? 'Member').toString();
                              final blockedAt = entry['blocked_at']?.toString();
                              return Container(
                                padding: const EdgeInsets.all(AppDimens.space3),
                                decoration: BoxDecoration(
                                  color: AppColors.cardFillDark,
                                  borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                                  border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(color: AppColors.cardFillActive, shape: BoxShape.circle),
                                      alignment: Alignment.center,
                                      child: Text(
                                        name.isNotEmpty ? name[0].toUpperCase() : '?',
                                        style: AppTextStyles.bodyBold(color: AppColors.lime),
                                      ),
                                    ),
                                    const SizedBox(width: AppDimens.space3),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(name, style: AppTextStyles.bodyBold()),
                                          if (blockedAt != null) Text('Blocked $blockedAt', style: AppTextStyles.secondary()),
                                        ],
                                      ),
                                    ),
                                    OutlinedButton(
                                      onPressed: _unblockingId == profileId ? null : () => _unblock(entry),
                                      style: OutlinedButton.styleFrom(
                                        side: BorderSide(color: AppColors.secondaryButtonBorder),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppDimens.radiusCard)),
                                      ),
                                      child: Text(
                                        _unblockingId == profileId ? '...' : 'Unblock',
                                        style: AppTextStyles.body(),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
              ),
              Container(
                margin: const EdgeInsets.symmetric(vertical: AppDimens.space4),
                padding: const EdgeInsets.all(AppDimens.space3),
                decoration: BoxDecoration(
                  color: AppColors.cardFillActive,
                  borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                  border: Border.all(color: AppColors.lime.withOpacity(0.4), width: AppDimens.borderWidth),
                ),
                child: Text(
                  'Blocked members cannot message you, send a Pray & Connect request, like you or view your profile. '
                  'They are not told that you blocked them.',
                  style: AppTextStyles.secondary(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
