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
  Map<String, dynamic> _shared = {};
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
          _shared = detail.sharedAnswers;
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
          _shared = {};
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

    final firstName = (profile.name ?? 'Member').trim().split(' ').first;
    final subline = [
      profile.location,
      profile.maritalStatus,
      if (profile.isVerified) 'Verified',
    ].whereType<String>().where((e) => e.trim().isNotEmpty).join(' \u00B7 ');

    String? join(List<String?> parts) {
      final v = parts.whereType<String>().where((e) => e.trim().isNotEmpty).join(' \u00B7 ');
      return v.isEmpty ? null : v;
    }

    final children = _shared['children']?.toString();
    final facts = <(String, String?)>[
      ('Faith', join([profile.denomination, profile.faithLevel])),
      ('Timeline', profile.timeline),
      ('Children', children),
      ('Approach', profile.approach),
      ('Profession', profile.profession),
      ('Praying for', profile.goal),
    ].where((f) => (f.$2 ?? '').trim().isNotEmpty).toList();

    final about = (profile.headline ?? '').trim();
    final hasPhoto = (profile.photoUrl ?? '').isNotEmpty;
    final topInset = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Hero: the photo, or a large serif initial on an olive tile
            // when the member hasn't uploaded one (matches "16-member-profile").
            SizedBox(
              height: 270 + topInset,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: hasPhoto
                        ? MemberAvatar(storagePath: profile.photoUrl, bucket: AppConfig.bucketProfilePhotos)
                        : Container(
                            color: _tileFill,
                            alignment: Alignment.center,
                            child: Text(
                              firstName.isEmpty ? '?' : firstName[0].toUpperCase(),
                              style: AppTextStyles.displayLarge(color: _tileLetter).copyWith(fontSize: 150, height: 1),
                            ),
                          ),
                  ),
                  Positioned(
                    top: topInset + AppDimens.space1,
                    left: AppDimens.space2,
                    child: IconButton(
                      onPressed: () => context.pop(),
                      icon: const Icon(Icons.chevron_left, color: AppColors.cream, size: 28),
                    ),
                  ),
                  Positioned(
                    top: topInset + AppDimens.space3,
                    right: AppDimens.pageMargin,
                    child: GestureDetector(
                      onTap: _report,
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.all(AppDimens.space1),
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
                    style: AppTextStyles.displaySmall().copyWith(fontSize: 26),
                  ),
                  const SizedBox(height: AppDimens.space1),
                  if (subline.isNotEmpty) Text(subline, style: AppTextStyles.secondary()),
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
                      child: Text("You and this member can't connect right now.", style: AppTextStyles.secondary()),
                    ),
                  ],
                  const SizedBox(height: AppDimens.space4),
                  AppCard(
                    active: true,
                    onTap: _seekWarmIntro,
                    child: Row(
                      children: [
                        const Icon(Icons.star_border, color: AppColors.lime, size: 24),
                        const SizedBox(width: AppDimens.space3),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Seek warm intro', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                              const SizedBox(height: 2),
                              Text(
                                'A journey advisor will call you, then arrange the introduction.',
                                style: AppTextStyles.secondary(color: AppColors.cream.withOpacity(0.75)).copyWith(fontSize: 11.5),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppDimens.space3),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: PrimaryButton(
                          // `connection` from the v3.1 profile endpoint tells
                          // us up front whether a request is already pending
                          // or accepted, so the button doesn't invite a
                          // duplicate one.
                          label: _acting
                              ? 'SENDING...'
                              : _connection == 'accepted'
                                  ? 'CONNECTED'
                                  : _connection == 'pending'
                                      ? 'REQUEST SENT'
                                      : 'PRAY & CONNECT',
                          onPressed: _acting || _blocked || _connection != 'none' ? null : _prayAndConnect,
                        ),
                      ),
                      const SizedBox(width: AppDimens.space2),
                      Expanded(flex: 2, child: SecondaryButton(label: 'SAVE', onPressed: _save)),
                      const SizedBox(width: AppDimens.space2),
                      Expanded(flex: 2, child: SecondaryButton(label: 'SHARE', onPressed: _share)),
                    ],
                  ),
                  const SizedBox(height: AppDimens.space6),
                  Text('About $firstName', style: AppTextStyles.displaySmall().copyWith(fontSize: 19)),
                  if (about.isNotEmpty) ...[
                    const SizedBox(height: AppDimens.space2),
                    Text(about, style: AppTextStyles.body().copyWith(color: AppColors.muted, height: 1.45)),
                  ],
                  const SizedBox(height: AppDimens.space3),
                  for (final fact in facts) _FactRow(label: fact.$1, value: fact.$2!),
                  const SizedBox(height: AppDimens.space5),
                  Text('Gallery', style: AppTextStyles.displaySmall().copyWith(fontSize: 19)),
                  const SizedBox(height: AppDimens.space3),
                  _GalleryStrip(photos: _gallery),
                  const SizedBox(height: AppDimens.space8),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static const _tileFill = Color(0xFF262D0F);
  static const _tileLetter = Color(0xFF7A8159);
}

/// One "Faith ........ Pentecostal · Weekly" row with a hairline under it.
class _FactRow extends StatelessWidget {
  const _FactRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppDimens.space3),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: AppColors.cardBorderDark, width: AppDimens.borderWidth))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 96, child: Text(label, style: AppTextStyles.secondary())),
          Expanded(child: Text(value, textAlign: TextAlign.right, style: AppTextStyles.body())),
        ],
      ),
    );
  }
}

/// Always shows at least three tiles (olive placeholders for empty
/// slots, as in the design) and scrolls sideways past three.
class _GalleryStrip extends StatelessWidget {
  const _GalleryStrip({required this.photos});
  final List<GalleryPhoto> photos;

  @override
  Widget build(BuildContext context) {
    final count = photos.length < 3 ? 3 : photos.length;
    return SizedBox(
      height: 84,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: count,
        separatorBuilder: (_, __) => const SizedBox(width: AppDimens.space2),
        itemBuilder: (context, i) => AspectRatio(
          aspectRatio: 1.15,
          child: i < photos.length
              ? MemberAvatar(storagePath: photos[i].storagePath, borderRadius: AppDimens.radiusCard)
              : Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF1C2209),
                    borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                  ),
                ),
        ),
      ),
    );
  }
}