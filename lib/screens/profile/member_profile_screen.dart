import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

/// [memberId] is a real `profiles.id` now — the v3 mobile API guide
/// confirms both `GET /api/public/mobile/matches` and
/// `.../mobile/members` return `id` directly, so there's no more opaque
/// "spotlight candidate key" or resolve-before-viewing RPC step.
///
/// This screen loads the whole thing from the confirmed single-call
/// `GET /api/public/mobile/profile?id=` endpoint (v3.1 mobile API guide,
/// "Member profile (view one person)") via
/// `ProfileRepository.fetchMobileProfile` — profile, gallery and
/// connection/permission state in one round trip. That endpoint also
/// **records the view automatically**, so the old separate
/// `profileDetails()` + `profileMediaFor()` + `recordProfileView()` calls
/// are gone; keeping the manual view-record call too would just double
/// it up.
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
  String _connection = 'none';
  bool _canMessage = false;
  bool _blocked = false;
  bool _unavailable = false;
  bool _loading = true;
  bool _acting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _unavailable = false;
    });
    try {
      final detail = await _profileRepository
          .fetchMobileProfile(widget.memberId)
          .timeout(const Duration(seconds: 20));
      if (mounted) {
        setState(() {
          _profile = detail.profile;
          _gallery = detail.media;
          _connection = detail.connection;
          _canMessage = detail.canMessage;
          _blocked = detail.blocked;
          // Previously missing: this early `return` skipped the `finally`
          // below, so `_loading` stayed true forever and the screen showed
          // only the spinner even though the profile had loaded.
          _loading = false;
        });
      }
      return;
    } on ProfileUnavailableException {
      // A 404 here is genuinely ambiguous: the v3.1 guide says it means
      // blocked/hidden/suspended, but the same status is indistinguishable
      // from this brand-new endpoint simply not being live yet for a
      // given profile. Rather than dead-ending on "isn't available" for
      // every member that trips this, fall back to the older
      // `profile_details`/`profile_media_for` RPC path below — if RLS
      // also has nothing for this id (i.e. it really is blocked/hidden),
      // that fails too and *then* we show the unavailable message.
    } catch (error) {
      if (mounted) {
        BackendError.showSnackBar(context, error);
        setState(() => _loading = false);
      }
      return;
    }

    try {
      final profile = await _profileRepository.profileDetails(widget.memberId).timeout(const Duration(seconds: 20));
      final gallery = await _mediaRepository
          .profileMediaFor(widget.memberId)
          .timeout(const Duration(seconds: 20))
          .catchError((_) => <GalleryPhoto>[]);
      unawaited(_spotlightRepository.recordProfileView(widget.memberId));
      if (mounted) {
        setState(() {
          _profile = profile;
          _gallery = gallery;
          // Not available from this fallback path — only the REST
          // endpoint above returns connection/permission state.
          _connection = 'none';
          _canMessage = false;
          _blocked = false;
        });
      }
    } catch (_) {
      // Genuinely unavailable either way now.
      if (mounted) {
        setState(() {
          _profile = null;
          _unavailable = true;
        });
      }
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
        setState(() => _connection = 'pending');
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

  /// v3.3 `GET /share?type=member&id=`. Copies the link to the clipboard.
  /// (Add the `share_plus` package and pass `title`/`text`/`url` to
  /// `Share.share` to open the native share sheet instead.)
  Future<void> _share() async {
    final profile = _profile;
    if (profile == null) return;
    try {
      final link = await _spotlightRepository.shareLink(profile.id);
      await Clipboard.setData(ClipboardData(text: link.url));
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Share link copied.')));
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    }
  }

  /// v3.3 `POST /match-report` with an optional "also block" switch.
  Future<void> _report() async {
    final profile = _profile;
    if (profile == null) return;
    final reasons = await _spotlightRepository.reportReasons();
    if (!mounted) return;
    String? reason;
    bool alsoBlock = false;
    final detail = TextEditingController();
    final submitted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.inkDeep,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space4, AppDimens.pageMargin,
              MediaQuery.of(ctx).viewInsets.bottom + AppDimens.space4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Report this member', style: AppTextStyles.displaySmall()),
              const SizedBox(height: AppDimens.space3),
              Wrap(
                spacing: AppDimens.space2,
                runSpacing: AppDimens.space2,
                children: [
                  for (final r in reasons)
                    GestureDetector(
                      onTap: () => setSheet(() => reason = r),
                      child: AppPill(label: r.replaceAll('_', ' '), active: reason == r),
                    ),
                ],
              ),
              const SizedBox(height: AppDimens.space3),
              TextField(
                controller: detail,
                maxLines: 3,
                style: AppTextStyles.body(),
                decoration: const InputDecoration(hintText: 'Add detail (optional)'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeColor: AppColors.lime,
                value: alsoBlock,
                onChanged: (v) => setSheet(() => alsoBlock = v),
                title: Text('Also block this member', style: AppTextStyles.body()),
              ),
              const SizedBox(height: AppDimens.space2),
              PrimaryButton(label: 'Submit report', onPressed: reason == null ? null : () => Navigator.pop(ctx, true)),
            ],
          ),
        ),
      ),
    );
    final text = detail.text;
    detail.dispose();
    if (submitted != true || reason == null) return;
    try {
      final blocked = await _spotlightRepository.reportMember(profile.id, reason!, detail: text, alsoBlock: alsoBlock);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(blocked ? 'Reported and blocked. Thank you.' : 'Report sent. Thank you.')),
      );
      if (blocked) context.pop();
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconButton(
                  onPressed: () => context.pop(),
                  icon: const Icon(Icons.chevron_left, color: AppColors.cream),
                ),
                const SizedBox(height: AppDimens.space4),
                Text(
                  // Per the v3.1 guide, a 404 from the profile endpoint means
                  // blocked/hidden/suspended, not a load failure — say so
                  // distinctly rather than a generic error.
                  _unavailable ? "This profile isn't available." : "Couldn't load this profile.",
                  style: AppTextStyles.body(),
                ),
                const SizedBox(height: AppDimens.space4),
                SecondaryButton(label: 'Try again', onPressed: _load),
              ],
            ),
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
                      child: GestureDetector(
                        onTap: _report,
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.all(AppDimens.space2),
                          child: Text('Report', style: AppTextStyles.bodyBold(color: AppColors.cream)),
                        ),
                      ),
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
                    if (_blocked) ...[
                      const SizedBox(height: AppDimens.space3),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(AppDimens.space3),
                        decoration: BoxDecoration(
                          color: AppColors.cardFillDark,
                          borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                          border: Border.all(color: AppColors.muted, width: AppDimens.borderWidth),
                        ),
                        child: Text(
                          "You and this member can't connect right now.",
                          style: AppTextStyles.secondary(),
                        ),
                      ),
                    ],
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
                                Text('Seek warm intro', style: AppTextStyles.bodyBold(color: AppColors.cream)),
                                const SizedBox(height: 2),
                                Text(
                                  'An advisor calls you, then sets up the meet',
                                  style: AppTextStyles.secondary(color: AppColors.cream.withOpacity(0.75)),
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
                            // `connection` from the v3.1 profile endpoint
                            // tells us up front whether a request is
                            // already pending or accepted, so the button
                            // doesn't invite a duplicate one.
                            label: _acting
                                ? 'Sending...'
                                : _connection == 'accepted'
                                    ? 'Connected'
                                    : _connection == 'pending'
                                        ? 'Request sent'
                                        : 'Pray & Connect',
                            onPressed: _acting || _blocked || _connection != 'none' ? null : _prayAndConnect,
                          ),
                        ),
                        const SizedBox(width: AppDimens.space3),
                        Expanded(child: SecondaryButton(label: 'Save', onPressed: _save)),
                        const SizedBox(width: AppDimens.space3),
                        Expanded(
                          child: SecondaryButton(
                            label: 'Share',
                            onPressed: _share,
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