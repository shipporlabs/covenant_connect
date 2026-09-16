import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../config/app_config.dart';
import '../../models/profile.dart';
import '../../repositories/profile_repository.dart';
import '../../repositories/spotlight_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/member_avatar.dart';
import '../../widgets/screen_header.dart';

class _Thread {
  _Thread({required this.connectionId, required this.otherProfile});
  final String connectionId;
  final Profile otherProfile;
}

/// The conversation list living under the "Chats" tab, built from every
/// *accepted* Pray & Connect request the member is part of (§3:
/// "Messaging requires an accepted Pray & Connect request in either
/// direction"). The design only shows the full conversation itself
/// (image 7); this list is the natural landing content for the tab.
class ChatListScreen extends StatefulWidget {
  const ChatListScreen({super.key});

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> {
  final _spotlightRepository = SpotlightRepository();
  final _profileRepository = ProfileRepository();

  List<_Thread> _threads = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final myProfileId = (await _profileRepository.myProfile()).id;
      final rows = await _spotlightRepository.myAcceptedConnections();

      final threads = <_Thread>[];
      for (final row in rows) {
        final requesterId = row['requester_profile_id'].toString();
        final targetId = row['target_profile_id'].toString();
        final otherId = requesterId == myProfileId ? targetId : requesterId;
        try {
          final otherProfile = await _profileRepository.profileDetails(otherId);
          threads.add(_Thread(connectionId: row['id'].toString(), otherProfile: otherProfile));
        } catch (_) {
          // Skip a thread we can't resolve rather than failing the whole
          // list — e.g. a stale row pointing at a deactivated profile.
        }
      }

      if (mounted) setState(() => _threads = threads);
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
                    : _threads.isEmpty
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
                              itemCount: _threads.length,
                              separatorBuilder: (_, __) => const SizedBox(height: AppDimens.space3),
                              itemBuilder: (context, i) {
                                final thread = _threads[i];
                                final profile = thread.otherProfile;
                                return InkWell(
                                  onTap: () => context.push('/chats/${thread.connectionId}'),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 52,
                                        height: 52,
                                        child: MemberAvatar(
                                          storagePath: profile.photoUrl,
                                          bucket: AppConfig.bucketProfilePhotos,
                                          borderRadius: 26,
                                        ),
                                      ),
                                      const SizedBox(width: AppDimens.space3),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(profile.name ?? 'Member', style: AppTextStyles.bodyBold()),
                                            const SizedBox(height: 2),
                                            Text(
                                              profile.location ?? '',
                                              style: AppTextStyles.secondary(),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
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
