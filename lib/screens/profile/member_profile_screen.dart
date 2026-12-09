import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import '../../config/app_config.dart';
import '../../models/member_profile_detail.dart';
import '../../models/profile.dart';
import '../../repositories/media_repository.dart';
import '../../repositories/profile_repository.dart';
import '../../repositories/settings_repository.dart';
import '../../repositories/spotlight_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/member_avatar.dart';

/// One member's profile — design pack v5 screens 67–71, backed by
/// `GET /profile?id=` (mobile API v3.4, "same data as the website").
///
/// - 67 overview: photo carousel, match %, "Why you match"
///   (`shared_answers`), Pray & Connect / Message.
/// - 68 About / Faith / Relationship.
/// - 69 Values & interests, with the chips the two members share
///   highlighted.
/// - 70 Photos & intro video, and tier-gated contact: Instagram/email are
///   `null` unless Silver+ or connected, phone/WhatsApp `null` unless
///   Gold+; a `null` shows a 🔒 row. `shared_phone` appears only once
///   both members agreed to swap numbers.
/// - 71 Share / Report / Block menu (top-right ⋯).
///
/// A `404` means blocked, suspended or hidden → "Member not available".
/// Opening the profile records a "viewed you" server-side, so this
/// screen never records the view itself (that would double it).
///
/// [matchPercent] comes from the match card that was tapped, when there
/// was one.
class MemberProfileScreen extends StatefulWidget {
  const MemberProfileScreen({super.key, required this.memberId, this.matchPercent});

  final String memberId;
  final int? matchPercent;

  @override
  State<MemberProfileScreen> createState() => _MemberProfileScreenState();
}

class _MemberProfileScreenState extends State<MemberProfileScreen> {
  final _spotlightRepository = SpotlightRepository();
  final _profileRepository = ProfileRepository();
  final _mediaRepository = MediaRepository();
  final _settingsRepository = SettingsRepository();
  final _pageController = PageController();

  Profile? _profile;
  MemberProfileDetail? _detail;
  List<GalleryPhoto> _gallery = [];
  String _connection = 'none';
  bool _canMessage = false;
  bool _blocked = false;
  bool _unavailable = false;
  bool _loading = true;
  bool _acting = false;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _unavailable = false;
    });
    try {
      final detail = await _profileRepository.fetchMobileProfile(widget.memberId).timeout(const Duration(seconds: 20));
      if (mounted) {
        setState(() {
          _detail = detail;
          _profile = detail.profile;
          _gallery = detail.media;
          _connection = detail.connection;
          _canMessage = detail.canMessage;
          _blocked = detail.blocked;
          _loading = false;
        });
      }
      return;
    } on ProfileUnavailableException {
      // v3.4: 404 = blocked, suspended or hidden. The older RPC path is
      // still tried once in case the REST route itself is missing for
      // this deployment — if RLS also returns nothing, it really is
      // unavailable.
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
          _detail = null;
          _profile = profile;
          _gallery = gallery;
          _connection = 'none';
          _canMessage = false;
          _blocked = false;
        });
      }
    } catch (_) {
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
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pray & Connect request sent.')));
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  void _message() {
    final profile = _profile;
    if (profile == null) return;
    context.push('/chats/${profile.id}');
  }

  Future<void> _seekWarmIntro() async {
    final profile = _profile;
    if (profile == null) return;
    try {
      await _spotlightRepository.requestWarmIntro(profile.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('A Journey Advisor will reach out soon.')));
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

  /// `GET /share?type=member&id=` → the native share sheet. Falls back to
  /// copying the link if the share sheet can't open.
  Future<void> _share() async {
    final profile = _profile;
    if (profile == null) return;
    try {
      final link = await _spotlightRepository.shareLink(profile.id);
      final text = [link.text, link.url].where((e) => e.trim().isNotEmpty).join('\n');
      try {
        await Share.share(text, subject: link.title);
      } catch (_) {
        await Clipboard.setData(ClipboardData(text: link.url));
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Share link copied.')));
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    }
  }

  /// Screen 71 — Share / Report / Block.
  Future<void> _openMenu() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.ink,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppDimens.radiusCard * 2)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space3, AppDimens.pageMargin, AppDimens.space3),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: AppColors.muted.withOpacity(0.5), borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: AppDimens.space3),
              _MenuRow(icon: Icons.ios_share, label: 'Share profile', onTap: () => Navigator.pop(ctx, 'share')),
              _MenuRow(icon: Icons.flag_outlined, label: 'Report', onTap: () => Navigator.pop(ctx, 'report')),
              _MenuRow(
                icon: Icons.block,
                label: _blocked ? 'Blocked' : 'Block',
                color: AppColors.alert,
                onTap: _blocked ? null : () => Navigator.pop(ctx, 'block'),
              ),
              const SizedBox(height: AppDimens.space2),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text('Cancel', style: AppTextStyles.body(color: AppColors.muted)),
              ),
            ],
          ),
        ),
      ),
    );
    switch (choice) {
      case 'share':
        await _share();
      case 'report':
        await _report();
      case 'block':
        await _block();
    }
  }

  /// `POST /settings/blocked {action: block}` after a confirm.
  Future<void> _block() async {
    final profile = _profile;
    if (profile == null) return;
    final firstName = (profile.name ?? 'this member').trim().split(' ').first;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.ink,
        title: Text('Block $firstName?', style: AppTextStyles.bodyBold()),
        content: Text(
          "They won't be able to see your profile or message you. You can unblock them in Settings.",
          style: AppTextStyles.secondary(),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Block', style: AppTextStyles.bodyBold(color: AppColors.alert)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _settingsRepository.setBlocked(profile.id, blocked: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$firstName is blocked.')));
      context.pop();
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    }
  }

  /// `POST /match-report` with an optional "also block" switch.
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
          padding: EdgeInsets.fromLTRB(
              AppDimens.pageMargin, AppDimens.space4, AppDimens.pageMargin, MediaQuery.of(ctx).viewInsets.bottom + AppDimens.space4),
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

  void _openPhoto(int index, List<GalleryPhoto> photos) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (_) => _PhotoViewer(photos: photos, initialIndex: index)),
    );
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
                Text(_unavailable ? 'Member not available' : "Couldn't load this profile.", style: AppTextStyles.displaySmall()),
                const SizedBox(height: AppDimens.space2),
                Text(
                  _unavailable
                      ? 'This profile has been hidden, suspended or blocked.'
                      : 'Check your connection and try again.',
                  style: AppTextStyles.secondary(),
                ),
                const SizedBox(height: AppDimens.space4),
                if (_unavailable)
                  SecondaryButton(label: 'Back', onPressed: () => context.pop())
                else
                  SecondaryButton(label: 'Try again', onPressed: _load),
              ],
            ),
          ),
        ),
      );
    }

    final detail = _detail;
    final firstName = (profile.name ?? 'Member').trim().split(' ').first;
    final percent = widget.matchPercent ?? detail?.percent;
    final subline = [
      profile.location,
      profile.denomination,
    ].whereType<String>().where((e) => e.trim().isNotEmpty).join(' · ');

    String? join(List<String?> parts) {
      final v = parts.whereType<String>().where((e) => e.trim().isNotEmpty).join(' · ');
      return v.isEmpty ? null : v;
    }

    List<(String, String)> facts(List<(String, String?)> rows) =>
        rows.where((f) => (f.$2 ?? '').trim().isNotEmpty).map((f) => (f.$1, f.$2!.trim())).toList();

    final aboutFacts = facts([
      ('Age', profile.age?.toString()),
      ('Location', profile.location),
      ('Profession', profile.profession),
      ('Education', profile.education),
      ('Genotype', profile.genotype),
    ]);
    final faithFacts = facts([
      ('Denomination', profile.denomination),
      ('Faith commitment', profile.faithLevel),
      ('Church role', profile.churchRole),
      ('Practices', profile.practices.isEmpty ? null : profile.practices.join(', ')),
    ]);
    final relationshipFacts = facts([
      ('Praying for', profile.goal),
      ('Timeline', profile.timeline),
      ('Love language', profile.loveLanguage),
      ('Accountability', profile.accountability),
      ('Approach', profile.approach),
      ('Marital status', profile.maritalStatus),
      ('Children', detail?.sharedAnswers['children']?.toString()),
    ]);

    final photos = _gallery.where((m) => !m.isVideo).toList();
    final videos = _gallery.where((m) => m.isVideo).toList();
    final heroPhotos = photos.isNotEmpty
        ? photos.map((p) => p.storagePath).toList()
        : [if ((profile.photoUrl ?? '').isNotEmpty) profile.photoUrl!];
    final why = detail?.whyYouMatch ?? const <(String, String)>[];
    final topInset = MediaQuery.of(context).padding.top;
    final about = (profile.headline ?? '').trim();
    final quote = (profile.quote ?? '').trim();

    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: RefreshIndicator(
        color: AppColors.lime,
        onRefresh: _load,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 67 — photo carousel.
              SizedBox(
                height: 380 + topInset,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: heroPhotos.isEmpty
                          ? Container(
                              color: _tileFill,
                              alignment: Alignment.center,
                              child: Text(
                                firstName.isEmpty ? '?' : firstName[0].toUpperCase(),
                                style: AppTextStyles.displayLarge(color: _tileLetter).copyWith(fontSize: 150, height: 1),
                              ),
                            )
                          : PageView.builder(
                              controller: _pageController,
                              itemCount: heroPhotos.length,
                              onPageChanged: (i) => setState(() => _page = i),
                              itemBuilder: (context, i) => GestureDetector(
                                onTap: photos.isEmpty ? null : () => _openPhoto(i, photos),
                                child: MemberAvatar(
                                  storagePath: heroPhotos[i],
                                  bucket: photos.isEmpty ? AppConfig.bucketProfilePhotos : AppConfig.bucketProfileMedia,
                                ),
                              ),
                            ),
                    ),
                    // Gradient so the white controls and dots read on any photo.
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.black.withOpacity(0.45), Colors.transparent, Colors.transparent, AppColors.inkDeep],
                              stops: const [0, 0.25, 0.7, 1],
                            ),
                          ),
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
                      top: topInset + AppDimens.space1,
                      right: AppDimens.space2,
                      child: IconButton(
                        tooltip: 'More',
                        onPressed: _openMenu,
                        icon: const Icon(Icons.more_horiz, color: AppColors.cream, size: 26),
                      ),
                    ),
                    if (heroPhotos.length > 1)
                      Positioned(
                        top: topInset + AppDimens.space2,
                        left: 0,
                        right: 0,
                        child: IgnorePointer(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 64),
                            child: Row(
                              children: [
                                for (var i = 0; i < heroPhotos.length; i++) ...[
                                  if (i > 0) const SizedBox(width: 4),
                                  Expanded(
                                    child: Container(
                                      height: 3,
                                      decoration: BoxDecoration(
                                        color: i == _page ? AppColors.cream : AppColors.cream.withOpacity(0.35),
                                        borderRadius: BorderRadius.circular(2),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (percent != null)
                      Positioned(
                        right: AppDimens.pageMargin,
                        bottom: AppDimens.space4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3, vertical: AppDimens.space1),
                          decoration: BoxDecoration(
                            color: AppColors.lime,
                            borderRadius: BorderRadius.circular(AppDimens.radiusPill),
                          ),
                          child: Text('$percent% match', style: AppTextStyles.bodyBold(color: AppColors.ink)),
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
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            '${profile.name ?? 'Member'}${profile.age != null ? ', ${profile.age}' : ''}',
                            style: AppTextStyles.displaySmall().copyWith(fontSize: 26),
                          ),
                        ),
                        if (profile.isVerified) ...[
                          const SizedBox(width: AppDimens.space2),
                          const Icon(Icons.verified, color: AppColors.lime, size: 20),
                        ],
                      ],
                    ),
                    const SizedBox(height: AppDimens.space1),
                    if (subline.isNotEmpty) Text(subline, style: AppTextStyles.secondary()),
                    if (about.isNotEmpty) ...[
                      const SizedBox(height: AppDimens.space2),
                      Text(about, style: AppTextStyles.body().copyWith(fontSize: 13, height: 1.4)),
                    ],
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
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: PrimaryButton(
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
                        Expanded(
                          flex: 2,
                          child: _canMessage
                              ? SecondaryButton(label: 'MESSAGE', onPressed: _message)
                              : SecondaryButton(label: 'SAVE', onPressed: _save),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppDimens.space3),
                    AppCard(
                      active: true,
                      onTap: _seekWarmIntro,
                      child: Row(
                        children: [
                          const Icon(Icons.star_border, color: AppColors.lime, size: 22),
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

                    // 67 — Why you match.
                    if (why.isNotEmpty) ...[
                      const SizedBox(height: AppDimens.space6),
                      _SectionTitle('Why you match'),
                      const SizedBox(height: AppDimens.space2),
                      for (final w in why)
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppDimens.space2),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(top: 2),
                                child: Icon(Icons.check, size: 15, color: AppColors.lime),
                              ),
                              const SizedBox(width: AppDimens.space2),
                              Expanded(
                                child: Text.rich(
                                  TextSpan(children: [
                                    TextSpan(text: '${w.$1}: ', style: AppTextStyles.bodyBold()),
                                    TextSpan(text: w.$2, style: AppTextStyles.body()),
                                  ]),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],

                    // 68 — About / Faith / Relationship.
                    if (aboutFacts.isNotEmpty || quote.isNotEmpty) ...[
                      const SizedBox(height: AppDimens.space6),
                      _SectionTitle('About $firstName'),
                      if (quote.isNotEmpty) ...[
                        const SizedBox(height: AppDimens.space2),
                        Text(
                          quote,
                          style: AppTextStyles.body(color: AppColors.muted).copyWith(fontStyle: FontStyle.italic, height: 1.45),
                        ),
                      ],
                      const SizedBox(height: AppDimens.space2),
                      for (final f in aboutFacts) _FactRow(label: f.$1, value: f.$2),
                    ],
                    if (faithFacts.isNotEmpty) ...[
                      const SizedBox(height: AppDimens.space5),
                      _SectionTitle('Faith'),
                      const SizedBox(height: AppDimens.space2),
                      for (final f in faithFacts) _FactRow(label: f.$1, value: f.$2),
                    ],
                    if (relationshipFacts.isNotEmpty) ...[
                      const SizedBox(height: AppDimens.space5),
                      _SectionTitle('Relationship'),
                      const SizedBox(height: AppDimens.space2),
                      for (final f in relationshipFacts) _FactRow(label: f.$1, value: f.$2),
                    ],

                    // 69 — Values & interests, shared ones highlighted.
                    for (final group in [
                      ('Core values', profile.values, 'core_values'),
                      ('Interests', profile.interests, 'interests'),
                      ('Traits', profile.traits, 'traits'),
                      ('Lifestyle', profile.lifestyle, 'lifestyle'),
                    ])
                      if (group.$2.isNotEmpty) ...[
                        const SizedBox(height: AppDimens.space5),
                        _SectionTitle(group.$1),
                        const SizedBox(height: AppDimens.space3),
                        _ChipGroup(values: group.$2, shared: detail?.sharedValuesFor(group.$3) ?? const {}),
                      ],
                    if (detail != null && detail.sharedAnswers.isNotEmpty) ...[
                      const SizedBox(height: AppDimens.space2),
                      Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: AppColors.cardFillActive,
                              border: Border.all(color: AppColors.lime),
                              borderRadius: BorderRadius.circular(5),
                            ),
                          ),
                          const SizedBox(width: AppDimens.space1),
                          Text('You share these', style: AppTextStyles.secondary()),
                        ],
                      ),
                    ],

                    // 70 — Photos & intro video.
                    const SizedBox(height: AppDimens.space6),
                    _SectionTitle('Photos'),
                    const SizedBox(height: AppDimens.space3),
                    _GalleryGrid(photos: photos, onOpen: (i) => _openPhoto(i, photos)),
                    if (videos.isNotEmpty) ...[
                      const SizedBox(height: AppDimens.space4),
                      _SectionTitle('Intro video'),
                      const SizedBox(height: AppDimens.space3),
                      _VideoTile(video: videos.first),
                    ],

                    // 70 — tier-gated contact.
                    const SizedBox(height: AppDimens.space6),
                    _SectionTitle('Contact'),
                    const SizedBox(height: AppDimens.space2),
                    _ContactRow(
                      icon: Icons.camera_alt_outlined,
                      label: 'Instagram',
                      value: profile.instagram,
                      lockedHint: 'Silver plan or connect to see',
                    ),
                    _ContactRow(
                      icon: Icons.mail_outline,
                      label: 'Email',
                      value: profile.contactEmail,
                      lockedHint: 'Silver plan or connect to see',
                    ),
                    _ContactRow(
                      icon: Icons.phone_outlined,
                      label: 'Phone',
                      value: profile.phone,
                      lockedHint: 'Gold plan to see',
                    ),
                    _ContactRow(
                      icon: Icons.chat_outlined,
                      label: 'WhatsApp',
                      value: profile.whatsapp,
                      lockedHint: 'Gold plan to see',
                    ),
                    if ((detail?.sharedPhone ?? '').isNotEmpty)
                      _ContactRow(
                        icon: Icons.handshake_outlined,
                        label: 'Shared number',
                        value: detail!.sharedPhone,
                        lockedHint: '',
                      ),
                    if (profile.instagram == null ||
                        profile.contactEmail == null ||
                        profile.phone == null ||
                        profile.whatsapp == null) ...[
                      const SizedBox(height: AppDimens.space3),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () => context.push('/profile/membership'),
                          icon: const Icon(Icons.lock_open, size: 16, color: AppColors.lime),
                          label: Text('Unlock contact details', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                        ),
                      ),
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

  static const _tileFill = Color(0xFF262D0F);
  static const _tileLetter = Color(0xFF7A8159);
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(text, style: AppTextStyles.displaySmall().copyWith(fontSize: 19));
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label, required this.onTap, this.color = AppColors.cream});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: AppDimens.space3),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.cardBorderDark))),
        child: Row(
          children: [
            Icon(icon, size: 20, color: onTap == null ? AppColors.muted : color),
            const SizedBox(width: AppDimens.space3),
            Text(label, style: AppTextStyles.body(color: onTap == null ? AppColors.muted : color).copyWith(fontSize: 14)),
          ],
        ),
      ),
    );
  }
}

/// One "Faith ........ Pentecostal" row with a hairline above it.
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
          SizedBox(width: 120, child: Text(label, style: AppTextStyles.secondary())),
          Expanded(child: Text(value, textAlign: TextAlign.right, style: AppTextStyles.body())),
        ],
      ),
    );
  }
}

/// Rounded chips; the ones in [shared] (lower-cased) get the lime
/// "active" look (screen 69).
class _ChipGroup extends StatelessWidget {
  const _ChipGroup({required this.values, required this.shared});
  final List<String> values;
  final Set<String> shared;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppDimens.space2,
      runSpacing: AppDimens.space2,
      children: [
        for (final v in values)
          Builder(builder: (context) {
            final isShared = shared.contains(v.trim().toLowerCase());
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3, vertical: AppDimens.space2),
              decoration: BoxDecoration(
                color: isShared ? AppColors.cardFillActive : AppColors.cardFillDark,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: isShared ? AppColors.lime : AppColors.cardBorderDark),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isShared) ...[
                    const Icon(Icons.check, size: 12, color: AppColors.lime),
                    const SizedBox(width: 4),
                  ],
                  Text(v, style: AppTextStyles.body(color: isShared ? AppColors.lime : AppColors.cream)),
                ],
              ),
            );
          }),
      ],
    );
  }
}

/// Three-across photo grid; placeholders fill out the first row.
class _GalleryGrid extends StatelessWidget {
  const _GalleryGrid({required this.photos, required this.onOpen});
  final List<GalleryPhoto> photos;
  final ValueChanged<int> onOpen;

  @override
  Widget build(BuildContext context) {
    final count = photos.length < 3 ? 3 : photos.length;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: AppDimens.space2,
        crossAxisSpacing: AppDimens.space2,
        childAspectRatio: 0.8,
      ),
      itemCount: count,
      itemBuilder: (context, i) => i < photos.length
          ? GestureDetector(
              onTap: () => onOpen(i),
              child: MemberAvatar(storagePath: photos[i].storagePath, borderRadius: AppDimens.radiusCard),
            )
          : Container(
              decoration: BoxDecoration(color: const Color(0xFF1C2209), borderRadius: BorderRadius.circular(AppDimens.radiusCard)),
            ),
    );
  }
}

/// The intro video as a poster tile. Playback needs the `video_player`
/// package, which this app doesn't include yet — the tile shows that the
/// member has a video and how long it is.
class _VideoTile extends StatelessWidget {
  const _VideoTile({required this.video});
  final GalleryPhoto video;

  @override
  Widget build(BuildContext context) {
    final secs = video.durationSeconds;
    return GestureDetector(
      onTap: () => ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Intro videos play on covenantconnect.app for now.')),
      ),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF1C2209),
            borderRadius: BorderRadius.circular(AppDimens.radiusCard),
            border: Border.all(color: AppColors.cardBorderDark),
          ),
          child: Stack(
            children: [
              const Center(child: Icon(Icons.play_circle_outline, color: AppColors.lime, size: 48)),
              if (secs != null)
                Positioned(
                  right: AppDimens.space2,
                  bottom: AppDimens.space2,
                  child: Text(
                    '${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}',
                    style: AppTextStyles.label(),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A contact detail, or a 🔒 row with the plan that unlocks it when the
/// server returned `null`.
class _ContactRow extends StatelessWidget {
  const _ContactRow({required this.icon, required this.label, required this.value, required this.lockedHint});
  final IconData icon;
  final String label;
  final String? value;
  final String lockedHint;

  @override
  Widget build(BuildContext context) {
    final v = (value ?? '').trim();
    final locked = v.isEmpty;
    return InkWell(
      onLongPress: locked
          ? null
          : () async {
              await Clipboard.setData(ClipboardData(text: v));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$label copied.')));
              }
            },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: AppDimens.space3),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: AppColors.cardBorderDark))),
        child: Row(
          children: [
            Icon(icon, size: 18, color: AppColors.muted),
            const SizedBox(width: AppDimens.space3),
            SizedBox(width: 100, child: Text(label, style: AppTextStyles.secondary())),
            Expanded(
              child: locked
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Flexible(
                          child: Text(
                            lockedHint,
                            textAlign: TextAlign.right,
                            style: AppTextStyles.secondary(),
                          ),
                        ),
                        const SizedBox(width: AppDimens.space1),
                        const Text('\u{1F512}', style: TextStyle(fontSize: 13)),
                      ],
                    )
                  : SelectableText(v, textAlign: TextAlign.right, style: AppTextStyles.body()),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full-screen swipeable photo viewer with pinch-zoom.
class _PhotoViewer extends StatefulWidget {
  const _PhotoViewer({required this.photos, required this.initialIndex});
  final List<GalleryPhoto> photos;
  final int initialIndex;

  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer> {
  late final PageController _controller = PageController(initialPage: widget.initialIndex);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          PageView.builder(
            controller: _controller,
            itemCount: widget.photos.length,
            itemBuilder: (context, i) => InteractiveViewer(
              minScale: 1,
              maxScale: 4,
              child: Center(
                child: AspectRatio(
                  aspectRatio: 4 / 5,
                  child: MemberAvatar(storagePath: widget.photos[i].storagePath),
                ),
              ),
            ),
          ),
          SafeArea(
            child: IconButton(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}
