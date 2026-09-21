import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../config/app_config.dart';
import '../../models/profile.dart';
import '../../repositories/media_repository.dart';
import '../../repositories/profile_repository.dart';
import '../../repositories/spotlight_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/member_avatar.dart';

/// [memberId] is the *spotlight candidate key* passed from Browse (an
/// opaque token from `spotlight_candidates()`), not a raw profile id —
/// this screen resolves it to a profile via
/// `spotlight_candidate_details` before loading the rest.
class MemberProfileScreen extends StatefulWidget {
  const MemberProfileScreen({super.key, required this.memberId});

  final String memberId;

  @override
  State<MemberProfileScreen> createState() => _MemberProfileScreenState();
}

class _MemberProfileScreenState extends State<MemberProfileScreen> {
  final _spotlightRepository = SpotlightRepository();
  final _profileRepository = ProfileRepository();
  final _mediaRepository = MediaRepository();

  Profile? _profile;
  List<GalleryPhoto> _gallery = [];
  bool _loading = true;
  bool _acting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final candidate = await _spotlightRepository.candidateDetails(widget.memberId);
      // Progressive reveal — tell the backend this candidate is being
      // viewed in full.
      unawaited(_spotlightRepository.resolveCandidate(widget.memberId));

      final profileId = candidate.profileId;
      if (profileId == null) throw StateError('Candidate has no linked profile id.');

      final profile = await _profileRepository.profileDetails(profileId);
      final gallery = await _mediaRepository.profileMediaFor(profileId);
      unawaited(_spotlightRepository.recordProfileView(profileId));

      if (mounted) {
        setState(() {
          _profile = profile;
          _gallery = gallery;
        });
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _prayAndConnect() async {
    final profile = _profile;
    if (profile == null) return;
    setState(() => _acting = true);
    try {
      await _spotlightRepository.sendConnectionRequest(profile.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Pray & Connect request sent.')),
        );
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _seekWarmIntro() async {
    final profile = _profile;
    if (profile == null) return;
    try {
      await _spotlightRepository.requestWarmIntro(profile.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('A Journey Advisor will reach out soon.')),
        );
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    }
  }

  Future<void> _save() async {
    final profile = _profile;
    if (profile == null) return;
    try {
      await _spotlightRepository.saveMatch(profile.id);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved.')));
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: AppColors.inkDeep,
        body: Center(child: CircularProgressIndicator(color: AppColors.lime)),
      );
    }

    final profile = _profile;
    if (profile == null) {
      return Scaffold(
        backgroundColor: AppColors.inkDeep,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppDimens.pageMargin),
            child: Text("Couldn't load this profile.", style: AppTextStyles.body()),
          ),
        ),
      );
    }

    final tags = <String>[
      if (profile.isVerified) 'ID verified',
      if (profile.timeline != null) profile.timeline!,
      if (profile.denomination != null) profile.denomination!,
    ];

    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 300,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: MemberAvatar(
                        storagePath: profile.photoUrl,
                        bucket: AppConfig.bucketProfilePhotos,
                      ),
                    ),
                    Positioned(
                      top: AppDimens.space2,
                      left: AppDimens.pageMargin,
                      child: IconButton(
                        onPressed: () => context.pop(),
                        icon: const Icon(Icons.chevron_left, color: AppColors.cream),
                      ),
                    ),
                    Positioned(
                      top: AppDimens.space4,
                      right: AppDimens.pageMargin,
                      child: Text('Report', style: AppTextStyles.bodyBold(color: AppColors.cream)),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: AppDimens.space4),
                    Text(
                      '${profile.name ?? 'Member'}${profile.age != null ? ', ${profile.age}' : ''}',
                      style: AppTextStyles.displaySmall(),
                    ),
                    const SizedBox(height: AppDimens.space1),
                    Text(
                      [profile.location, profile.maritalStatus].whereType<String>().join(' · '),
                      style: AppTextStyles.secondary(),
                    ),
                    const SizedBox(height: AppDimens.space3),
                    Wrap(
                      spacing: AppDimens.space2,
                      runSpacing: AppDimens.space2,
                      children: tags
                          .map((t) => AppPill(label: t, active: t.toLowerCase().contains('verified')))
                          .toList(),
                    ),
                    const SizedBox(height: AppDimens.space4),
                    AppCard(
                      active: true,
                      onTap: _seekWarmIntro,
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Seek warm intro', style: AppTextStyles.bodyBold(color: AppColors.ink)),
                                const SizedBox(height: 2),
                                Text(
                                  'An advisor calls you, then sets up the meet',
                                  style: AppTextStyles.secondary(color: AppColors.ink.withOpacity(0.7)),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            width: 34,
                            height: 34,
                            decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.lime),
                            child: const Icon(Icons.arrow_forward, size: 18, color: AppColors.ink),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppDimens.space3),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: PrimaryButton(
                            label: _acting ? 'Sending...' : 'Pray & Connect',
                            onPressed: _acting ? null : _prayAndConnect,
                          ),
                        ),
                        const SizedBox(width: AppDimens.space3),
                        Expanded(child: SecondaryButton(label: 'Save', onPressed: _save)),
                        const SizedBox(width: AppDimens.space3),
                        Expanded(
                          child: SecondaryButton(
                            label: 'Share',
                            onPressed: () => ScaffoldMessenger.of(context)
                                .showSnackBar(const SnackBar(content: Text('Share link copied.'))),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppDimens.space6),
                    if (_gallery.isNotEmpty) ...[
                      Text('GALLERY', style: AppTextStyles.label(color: AppColors.muted)),
                      const SizedBox(height: AppDimens.space3),
                      SizedBox(
                        height: 90,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _gallery.length,
                          separatorBuilder: (_, __) => const SizedBox(width: AppDimens.space2),
                          itemBuilder: (context, i) => SizedBox(
                            width: 90,
                            child: MemberAvatar(
                              storagePath: _gallery[i].storagePath,
                              borderRadius: AppDimens.radiusCard,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppDimens.space6),
                    ],
                    Text('ABOUT', style: AppTextStyles.label(color: AppColors.muted)),
                    const SizedBox(height: AppDimens.space4),
                    if (profile.profession != null) ...[
                      Text('Profession', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                      const SizedBox(height: AppDimens.space1),
                      Text(profile.profession!, style: AppTextStyles.body()),
                      const SizedBox(height: AppDimens.space4),
                    ],
                    if (profile.goal != null) ...[
                      Text('What they are praying for', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                      const SizedBox(height: AppDimens.space1),
                      Text(profile.goal!, style: AppTextStyles.body()),
                    ],
                    const SizedBox(height: AppDimens.space8),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
