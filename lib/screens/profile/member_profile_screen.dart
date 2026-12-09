import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import '../../config/app_config.dart';
import '../../models/intro_exchange.dart';
import '../../models/member_profile_detail.dart';
import 'warm_intro_screen.dart';
import '../../repositories/home_repository.dart';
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

/// One member's profile — dashboard screens 08–10 (mobile API v3.6 §4).
///
/// 08 overview: photo, match % (passed in from the match card), name,
/// age, place · denomination, headline, quote, "Member since", "You both
/// share" chips, photos & intro video. 09 Faith & intentions and "What
/// makes them, them". 10 Their sound, Contact (tier locks and Contact
/// Exchange), Seek warm intro, Block or report. A bottom bar keeps Pray &
/// Connect and Save in reach; a compact header with the name and the
/// current section appears once the photo scrolls away.
///
/// A 404 shows "Member not available". Opening the profile records a
/// "viewed you" on the server, so the app doesn't record it again.
class MemberProfileScreen extends StatefulWidget {
  const MemberProfileScreen({super.key, required this.memberId, this.matchPercent});

  final String memberId;
  final int? matchPercent;

  @override
  State<MemberProfileScreen> createState() => _MemberProfileScreenState();
}

class _MemberProfileScreenState extends State<MemberProfileScreen> {
  final _spotlight = SpotlightRepository();
  final _profiles = ProfileRepository();
  final _settings = SettingsRepository();
  final _scroll = ScrollController();
  final _faithKey = GlobalKey();
  final _soundKey = GlobalKey();

  MemberProfileDetail? _detail;
  bool _loading = true;
  bool _unavailable = false;
  String _connection = 'none';
  bool _saved = false;
  WarmIntroRequest? _warmIntro;
  bool _acting = false;
  ConnectUsage _usage = const ConnectUsage();
  PhoneExchange? _exchange;
  String? _myProfileId;
  double _offset = 0;

  static const _heroHeight = 430.0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final o = _scroll.offset;
      if ((o > _heroHeight - 80) != (_offset > _heroHeight - 80) || (o - _offset).abs() > 40) {
        setState(() => _offset = o);
      }
    });
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _unavailable = false;
    });
    try {
      final detail = await _profiles.fetchMobileProfile(widget.memberId).timeout(const Duration(seconds: 20));
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _connection = detail.connection;
        _exchange = detail.phoneExchange == null ? null : PhoneExchange.fromRpc(detail.phoneExchange);
      });
      unawaited(_loadExtras(detail));
    } on ProfileUnavailableException {
      if (mounted) setState(() => _unavailable = true);
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Saved state, warm intro, the Pray & Connect meter and the Contact
  /// Exchange — none of these should hold up the profile itself.
  Future<void> _loadExtras(MemberProfileDetail detail) async {
    final id = detail.profile.id;
    try {
      final keys = await _spotlight.savedKeys();
      if (mounted) setState(() => _saved = keys.contains(SpotlightRepository.candidateKey(id)));
    } catch (_) {}
    try {
      final intro = await _spotlight.latestWarmIntro(id);
      if (mounted) setState(() => _warmIntro = intro);
    } catch (_) {}
    try {
      final usage = await _spotlight.fetchConnectUsage();
      if (mounted) setState(() => _usage = usage);
    } catch (_) {}
    try {
      _myProfileId = (await HomeRepository().me()).me.id;
    } catch (_) {}
    if (detail.connection == 'accepted') {
      try {
        final ex = await _spotlight.phoneExchangeFor(id);
        if (mounted) setState(() => _exchange = ex ?? _exchange);
      } catch (_) {}
    }
  }

  void _show(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _run(Future<void> Function() action, {String? success}) async {
    setState(() => _acting = true);
    try {
      await action();
      if (mounted && success != null) _show(success);
    } catch (error) {
      if (mounted) _show(BackendError.messageFor(error));
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _primary() async {
    final detail = _detail;
    if (detail == null) return;
    if (_connection == 'accepted') {
      context.push('/chats/${detail.profile.id}');
      return;
    }
    await _run(() async {
      await _spotlight.sendConnectionRequest(detail.profile.id);
      if (mounted) setState(() => _connection = 'pending');
      final usage = await _spotlight.fetchConnectUsage().catchError((_) => _usage);
      if (mounted) setState(() => _usage = usage);
    }, success: 'Pray & Connect request sent.');
  }

  Future<void> _toggleSave() async {
    final detail = _detail;
    if (detail == null) return;
    final was = _saved;
    setState(() => _saved = !was);
    try {
      if (was) {
        await _spotlight.unsaveMatch(detail.profile.id);
      } else {
        await _spotlight.saveMatch(detail.profile.id);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _saved = was);
        _show(BackendError.messageFor(error));
      }
    }
  }

  /// Seek warm intro → screens 15/16 (v3.7 §3).
  Future<void> _openWarmIntro() async {
    final detail = _detail;
    if (detail == null) return;
    await context.push(
      '/warm-intro/${detail.profile.id}',
      extra: WarmIntroArgs(profile: detail.profile, percent: widget.matchPercent ?? detail.percent),
    );
    try {
      final intro = await _spotlight.latestWarmIntro(detail.profile.id);
      if (mounted) setState(() => _warmIntro = intro);
    } catch (_) {}
  }

  void _exchangeError(Object error) {
    if (mounted) _show(pointsErrorMessage(error, BackendError.messageFor(error)));
  }

  Future<void> _reloadExchange() async {
    final detail = _detail;
    if (detail == null) return;
    final ex = await _spotlight.phoneExchangeFor(detail.profile.id);
    if (mounted) setState(() => _exchange = ex);
  }

  Future<void> _requestExchange() async {
    final detail = _detail;
    if (detail == null) return;
    setState(() => _acting = true);
    try {
      await _spotlight.requestPhoneExchange(detail.profile.id);
      if (mounted) _show('Request sent to ${(detail.profile.name ?? 'them').trim().split(' ').first}.');
      await _reloadExchange();
    } catch (error) {
      _exchangeError(error);
      await _reloadExchange().catchError((_) {});
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _respondExchange(bool accept) async {
    final id = _exchange?.id;
    if (id == null) return;
    setState(() => _acting = true);
    try {
      await _spotlight.respondPhoneExchange(id, accept: accept);
      if (mounted) _show(accept ? 'Numbers exchanged.' : 'Request declined.');
      await _reloadExchange();
      if (accept) await _load();
    } catch (error) {
      _exchangeError(error);
      await _reloadExchange().catchError((_) {});
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _withdrawExchange() async {
    final id = _exchange?.id;
    if (id == null) return;
    setState(() => _acting = true);
    try {
      await _spotlight.revokePhoneExchange(id);
      if (mounted) {
        _show('Number sharing withdrawn.');
        setState(() => _exchange = null);
      }
    } catch (error) {
      _exchangeError(error);
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _share() async {
    final detail = _detail;
    if (detail == null) return;
    try {
      final link = await _spotlight.shareLink(detail.profile.id);
      final text = [link.text, link.url].where((e) => e.trim().isNotEmpty).join('\n');
      try {
        await Share.share(text, subject: link.title);
      } catch (_) {
        await Clipboard.setData(ClipboardData(text: link.url));
        if (mounted) _show('Share link copied.');
      }
    } catch (error) {
      if (mounted) _show(BackendError.messageFor(error));
    }
  }

  Future<void> _openMenu() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.ink,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.ios_share, color: AppColors.cream),
              title: Text('Share profile', style: AppTextStyles.body()),
              onTap: () => Navigator.pop(ctx, 'share'),
            ),
            ListTile(
              leading: const Icon(Icons.flag_outlined, color: AppColors.cream),
              title: Text('Report', style: AppTextStyles.body()),
              onTap: () => Navigator.pop(ctx, 'report'),
            ),
            ListTile(
              leading: const Icon(Icons.block, color: AppColors.alert),
              title: Text('Block', style: AppTextStyles.body(color: AppColors.alert)),
              onTap: () => Navigator.pop(ctx, 'block'),
            ),
            ListTile(
              title: Text('Cancel', textAlign: TextAlign.center, style: AppTextStyles.body(color: AppColors.muted)),
              onTap: () => Navigator.pop(ctx),
            ),
          ],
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

  Future<void> _block() async {
    final p = _detail?.profile;
    if (p == null) return;
    final first = (p.name ?? 'this member').trim().split(' ').first;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.ink,
        title: Text('Block $first?', style: AppTextStyles.bodyBold()),
        content: Text("They won't be able to see your profile or message you. You can unblock them in Settings.",
            style: AppTextStyles.secondary()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Block', style: AppTextStyles.bodyBold(color: AppColors.alert))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _settings.setBlocked(p.id, blocked: true);
      if (!mounted) return;
      _show('$first is blocked.');
      context.pop();
    } catch (error) {
      if (mounted) _show(BackendError.messageFor(error));
    }
  }

  Future<void> _report() async {
    final p = _detail?.profile;
    if (p == null) return;
    final reasons = await _spotlight.reportReasons();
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
      final blocked = await _spotlight.reportMember(p.id, reason!, detail: text, alsoBlock: alsoBlock);
      if (!mounted) return;
      _show(blocked ? 'Reported and blocked. Thank you.' : 'Report sent. Thank you.');
      if (blocked) context.pop();
    } catch (error) {
      if (mounted) _show(BackendError.messageFor(error));
    }
  }

  void _openMedia(List<GalleryPhoto> items, int index) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (_) => _MediaViewer(items: items, initialIndex: index)),
    );
  }

  /// Which section the compact header names.
  String _section() {
    double? top(GlobalKey k) {
      final box = k.currentContext?.findRenderObject() as RenderBox?;
      return box?.localToGlobal(Offset.zero).dy;
    }

    final sound = top(_soundKey);
    final faith = top(_faithKey);
    if (sound != null && sound < 160) return 'Sound & contact';
    if (faith != null && faith < 160) return 'Faith & values';
    return 'Overview';
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _detail == null) {
      return const Scaffold(backgroundColor: AppColors.inkDeep, body: Center(child: CircularProgressIndicator(color: AppColors.lime)));
    }
    final detail = _detail;
    if (detail == null) return _unavailableView();

    final p = detail.profile;
    final first = (p.name ?? 'Member').trim().split(' ').first;
    final title = '$first${p.age != null ? ', ${p.age}' : ''}';
    final showCompact = _offset > _heroHeight - 80;

    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: Stack(
        children: [
          RefreshIndicator(
            color: AppColors.lime,
            onRefresh: _load,
            child: CustomScrollView(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(child: _hero(detail, title)),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space5, AppDimens.pageMargin, 120),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      ..._overview(detail),
                      KeyedSubtree(key: _faithKey, child: const SizedBox.shrink()),
                      ..._faith(detail),
                      KeyedSubtree(key: _soundKey, child: const SizedBox.shrink()),
                      ..._soundAndContact(detail, first),
                    ]),
                  ),
                ),
              ],
            ),
          ),
          // Compact header once the photo has scrolled away (09, 10).
          if (showCompact)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                color: AppColors.inkDeep,
                child: SafeArea(
                  bottom: false,
                  child: Container(
                    height: 60,
                    margin: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.cardBorderDark))),
                    child: Row(
                      children: [
                        IconButton(
                          padding: EdgeInsets.zero,
                          onPressed: () => context.pop(),
                          icon: const Icon(Icons.chevron_left, color: AppColors.cream, size: 28),
                        ),
                        Flexible(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTextStyles.displaySmall().copyWith(fontSize: 22))),
                        if (p.isVerified) ...[
                          const SizedBox(width: 8),
                          const Icon(Icons.check_circle_outline, color: AppColors.lime, size: 20),
                        ],
                        const Spacer(),
                        Text(_section(), style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 13)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          // Bottom bar: Pray & Connect / Save.
          Positioned(left: 0, right: 0, bottom: 0, child: _bottomBar(detail)),
        ],
      ),
    );
  }

  Widget _unavailableView() {
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppDimens.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconButton(onPressed: () => context.pop(), icon: const Icon(Icons.chevron_left, color: AppColors.cream)),
              const SizedBox(height: AppDimens.space4),
              Text(_unavailable ? 'Member not available' : "Couldn't load this profile.", style: AppTextStyles.displaySmall()),
              const SizedBox(height: AppDimens.space2),
              Text(
                _unavailable ? 'This profile has been hidden, put on hold or blocked.' : 'Check your connection and try again.',
                style: AppTextStyles.secondary(),
              ),
              const SizedBox(height: AppDimens.space4),
              SecondaryButton(label: _unavailable ? 'Back' : 'Try again', onPressed: _unavailable ? () => context.pop() : _load),
            ],
          ),
        ),
      ),
    );
  }

  static const _heroFill = Color(0xFF242A10);
  static const _letter = Color(0xFF6E735C);

  Widget _hero(MemberProfileDetail d, String title) {
    final p = d.profile;
    final photos = d.media.where((m) => !m.isVideo).toList();
    final heroSource = photos.isNotEmpty ? photos.first.storagePath : p.photoUrl;
    final percent = widget.matchPercent ?? d.percent;
    final topInset = MediaQuery.of(context).padding.top;
    final first = (p.name ?? '?').trim();
    return SizedBox(
      height: _heroHeight + topInset,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if ((heroSource ?? '').isNotEmpty)
            GestureDetector(
              onTap: photos.isEmpty ? null : () => _openMedia(d.media, 0),
              child: MemberAvatar(
                storagePath: heroSource,
                bucket: photos.isNotEmpty ? AppConfig.bucketProfileMedia : AppConfig.bucketProfilePhotos,
              ),
            )
          else
            Container(
              color: _heroFill,
              alignment: const Alignment(0, -0.2),
              child: Text(first.isEmpty ? '?' : first[0].toUpperCase(), style: AppTextStyles.displayLarge(color: _letter).copyWith(fontSize: 200, height: 1)),
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x66000000), Colors.transparent, Colors.transparent, Color(0xCC111407)],
                stops: [0, 0.2, 0.6, 1],
              ),
            ),
          ),
          Positioned(
            top: topInset + AppDimens.space2,
            left: AppDimens.space2,
            child: IconButton(onPressed: () => context.pop(), icon: const Icon(Icons.chevron_left, color: AppColors.cream, size: 30)),
          ),
          Positioned(
            top: topInset + AppDimens.space2,
            right: AppDimens.space2,
            child: IconButton(onPressed: _openMenu, icon: const Icon(Icons.more_horiz, color: AppColors.cream, size: 30)),
          ),
          if (percent != null)
            Positioned(
              right: AppDimens.pageMargin,
              bottom: 120,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: AppDimens.space4, vertical: AppDimens.space3),
                decoration: BoxDecoration(color: Colors.black.withOpacity(0.85), border: Border.all(color: AppColors.cream.withOpacity(0.2))),
                child: Column(
                  children: [
                    Text('$percent%', style: AppTextStyles.displaySmall(color: AppColors.lime).copyWith(fontSize: 28)),
                    Text('MATCH', style: AppTextStyles.label(color: AppColors.cream).copyWith(fontSize: 9.5)),
                  ],
                ),
              ),
            ),
          Positioned(
            left: AppDimens.pageMargin,
            right: AppDimens.pageMargin,
            bottom: AppDimens.space5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(child: Text(title, style: AppTextStyles.displayMedium().copyWith(fontSize: 38))),
                    if (p.isVerified) ...[
                      const SizedBox(width: 10),
                      const Icon(Icons.check_circle_outline, color: AppColors.lime, size: 24),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.location_on_outlined, size: 18, color: AppColors.lime),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        [p.location, p.denomination].whereType<String>().where((e) => e.trim().isNotEmpty).join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.body().copyWith(fontSize: 14.5),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

  List<Widget> _overview(MemberProfileDetail d) {
    final p = d.profile;
    final headline = (p.headline ?? '').trim();
    final quote = (p.quote ?? '').trim();
    final shared = d.sharedList.take(8).toList();
    final media = d.media;
    return [
      if (headline.isNotEmpty) ...[
        Text(headline, style: AppTextStyles.body().copyWith(fontSize: 15, height: 1.45)),
        const SizedBox(height: AppDimens.space4),
      ],
      if (quote.isNotEmpty) ...[
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 2, color: AppColors.lime.withOpacity(0.5)),
              const SizedBox(width: AppDimens.space4),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text('“$quote”', style: AppTextStyles.body().copyWith(fontSize: 15, height: 1.5)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppDimens.space5),
      ],
      if (p.createdAt != null) ...[
        Text('MEMBER SINCE ${_months[p.createdAt!.month - 1].toUpperCase()} ${p.createdAt!.year}', style: AppTextStyles.label(color: AppColors.muted)),
        const SizedBox(height: AppDimens.space5),
      ],
      if (shared.isNotEmpty) ...[
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppDimens.space5),
          decoration: BoxDecoration(color: AppColors.cardFillDark, border: Border.all(color: AppColors.cardBorderDark)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.auto_awesome_outlined, size: 18, color: AppColors.lime),
                  const SizedBox(width: AppDimens.space2),
                  Text('YOU BOTH SHARE', style: AppTextStyles.label(color: AppColors.lime)),
                ],
              ),
              const SizedBox(height: AppDimens.space4),
              Wrap(
                spacing: AppDimens.space2,
                runSpacing: AppDimens.space2,
                children: [for (final s in shared) _Chip(label: s, highlighted: true)],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppDimens.space6),
      ],
      Row(
        children: [
          Expanded(child: Text('PHOTOS & INTRO VIDEO', style: AppTextStyles.label(color: AppColors.muted))),
          if (media.length > 3)
            GestureDetector(
              onTap: () => _openMedia(media, 0),
              child: Text('See all ${media.length}', style: AppTextStyles.bodyBold(color: AppColors.lime)),
            ),
        ],
      ),
      const SizedBox(height: AppDimens.space3),
      Row(
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(width: AppDimens.space2),
            Expanded(
              child: AspectRatio(
                aspectRatio: 1,
                child: i < media.length
                    ? GestureDetector(
                        onTap: () => _openMedia(media, i),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            media[i].isVideo
                                ? Container(color: _heroFill)
                                : MemberAvatar(storagePath: media[i].storagePath),
                            if (media[i].isVideo)
                              const Center(child: Icon(Icons.play_circle_outline, color: AppColors.lime, size: 44)),
                          ],
                        ),
                      )
                    : Container(
                        color: _heroFill,
                        alignment: Alignment.center,
                        child: Text(((p.name ?? '?').trim().isEmpty ? '?' : (p.name ?? '?').trim()[0]).toUpperCase(),
                            style: AppTextStyles.displayLarge(color: _letter).copyWith(fontSize: 54)),
                      ),
              ),
            ),
          ],
        ],
      ),
      const SizedBox(height: AppDimens.space8),
      Center(child: Text('Scroll for faith, values and sound', style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 13))),
      const Center(child: Icon(Icons.keyboard_arrow_down, color: AppColors.muted)),
      const SizedBox(height: AppDimens.space6),
    ];
  }

  List<Widget> _faith(MemberProfileDetail d) {
    final p = d.profile;
    final rows = <(String, String?)>[
      ('FAITH JOURNEY', p.faithLevel),
      ('CHURCH INVOLVEMENT', p.churchRole),
      ('ACCOUNTABILITY', p.accountability),
      ('HERE FOR', p.goal),
      ('MARRIAGE TIMELINE', p.timeline),
      ('DATING APPROACH', p.approach),
      ('LOVE LANGUAGE', p.loveLanguage),
      ('PROFESSION', p.profession),
      ('EDUCATION', p.education),
      ('MARITAL STATUS', p.maritalStatus),
      ('GENOTYPE', p.genotype),
    ].where((r) => (r.$2 ?? '').trim().isNotEmpty).map((r) => (r.$1, r.$2!.trim())).toList();
    final sharedLower = d.sharedList.map((e) => e.toLowerCase()).toSet();
    final groups = <(String, List<String>)>[
      ('CORE VALUES', p.values),
      ('FAITH PRACTICES', p.practices),
      ('INTERESTS', p.interests),
      ('PERSONALITY', p.traits),
      ('LIFESTYLE', p.lifestyle),
    ].where((g) => g.$2.isNotEmpty).toList();
    return [
      Divider(color: AppColors.cardBorderDark, height: 1),
      if (rows.isNotEmpty) ...[
        const SizedBox(height: AppDimens.space6),
        Text('Faith & intentions', style: AppTextStyles.displaySmall().copyWith(fontSize: 26)),
        const SizedBox(height: AppDimens.space5),
        LayoutBuilder(builder: (context, c) {
          final w = (c.maxWidth - AppDimens.space4) / 2;
          return Wrap(
            spacing: AppDimens.space4,
            runSpacing: AppDimens.space5,
            children: [
              for (final r in rows)
                SizedBox(
                  width: w,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.$1, style: AppTextStyles.label(color: AppColors.muted).copyWith(fontSize: 10)),
                      const SizedBox(height: 4),
                      Text(r.$2, style: AppTextStyles.body().copyWith(fontSize: 15.5)),
                    ],
                  ),
                ),
            ],
          );
        }),
        const SizedBox(height: AppDimens.space6),
        Divider(color: AppColors.cardBorderDark, height: 1),
      ],
      if (groups.isNotEmpty) ...[
        const SizedBox(height: AppDimens.space6),
        Text('What makes them, them', style: AppTextStyles.displaySmall().copyWith(fontSize: 26)),
        for (final g in groups) ...[
          const SizedBox(height: AppDimens.space5),
          Text(g.$1, style: AppTextStyles.label(color: AppColors.muted).copyWith(fontSize: 10)),
          const SizedBox(height: AppDimens.space3),
          Wrap(
            spacing: AppDimens.space2,
            runSpacing: AppDimens.space2,
            children: [for (final v in g.$2) _Chip(label: v, highlighted: sharedLower.contains(v.toLowerCase()))],
          ),
        ],
        const SizedBox(height: AppDimens.space6),
      ],
    ];
  }

  List<Widget> _soundAndContact(MemberProfileDetail d, String first) {
    final p = d.profile;
    final hasSound = p.soundGenres.isNotEmpty ||
        p.soundArtists.isNotEmpty ||
        (p.soundSignature ?? '').trim().isNotEmpty ||
        (p.soundMood ?? '').trim().isNotEmpty;
    return [
      if (hasSound) ...[
        Divider(color: AppColors.cardBorderDark, height: 1),
        const SizedBox(height: AppDimens.space6),
        Text('Their sound', style: AppTextStyles.displaySmall().copyWith(fontSize: 26)),
        if (p.soundGenres.isNotEmpty) ...[
          const SizedBox(height: AppDimens.space4),
          Text('WORSHIP GENRES', style: AppTextStyles.label(color: AppColors.muted).copyWith(fontSize: 10)),
          const SizedBox(height: AppDimens.space3),
          Wrap(spacing: AppDimens.space2, runSpacing: AppDimens.space2, children: [for (final g in p.soundGenres) _Chip(label: g)]),
        ],
        if (p.soundArtists.isNotEmpty) ...[
          const SizedBox(height: AppDimens.space5),
          Text('ARTISTS ON REPEAT', style: AppTextStyles.label(color: AppColors.muted).copyWith(fontSize: 10)),
          const SizedBox(height: AppDimens.space3),
          Wrap(spacing: AppDimens.space2, runSpacing: AppDimens.space2, children: [for (final a in p.soundArtists) _Chip(label: a)]),
        ],
        if ((p.soundSignature ?? '').trim().isNotEmpty || (p.soundMood ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: AppDimens.space5),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if ((p.soundSignature ?? '').trim().isNotEmpty)
                Expanded(child: _Fact(label: 'SIGNATURE SONG', value: '“${p.soundSignature!.trim()}”')),
              if ((p.soundMood ?? '').trim().isNotEmpty) Expanded(child: _Fact(label: 'LISTENS FOR', value: p.soundMood!.trim())),
            ],
          ),
        ],
        const SizedBox(height: AppDimens.space6),
      ],
      Divider(color: AppColors.cardBorderDark, height: 1),
      const SizedBox(height: AppDimens.space6),
      Text('Contact', style: AppTextStyles.displaySmall().copyWith(fontSize: 26)),
      const SizedBox(height: AppDimens.space4),
      ..._contactRows(d),
      _exchangeCard(d),
      const SizedBox(height: AppDimens.space4),
      GestureDetector(
        onTap: _openWarmIntro,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppDimens.space5),
          decoration: BoxDecoration(color: const Color(0xFF15190A), border: Border.all(color: AppColors.lime, width: 1.5)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.star_border, color: AppColors.lime, size: 28),
              const SizedBox(width: AppDimens.space4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text((_warmIntro?.isOpen ?? false) ? 'Warm intro requested · ${_warmIntro!.label}' : 'Seek warm intro',
                        style: AppTextStyles.bodyBold(color: AppColors.lime).copyWith(fontSize: 19)),
                    const SizedBox(height: 4),
                    Text(
                      'A journey advisor will call you, then arrange the introduction.',
                      style: AppTextStyles.body(color: AppColors.lime.withOpacity(0.85)).copyWith(fontSize: 13.5, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: AppDimens.space6),
      GestureDetector(
        onTap: _openMenu,
        child: Text(
          'Block or report $first',
          style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 14, decoration: TextDecoration.underline),
        ),
      ),
    ];
  }

  List<Widget> _contactRows(MemberProfileDetail d) {
    final p = d.profile;
    Widget lockRow(String text) => Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: AppDimens.space2),
          padding: const EdgeInsets.all(AppDimens.space3),
          decoration: BoxDecoration(border: Border.all(color: AppColors.cardBorderDark)),
          child: Row(
            children: [
              const Icon(Icons.lock_outline, size: 16, color: AppColors.muted),
              const SizedBox(width: AppDimens.space3),
              Expanded(child: Text(text, style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 13))),
              TextButton(
                onPressed: () => context.push('/profile/membership'),
                child: Text('Upgrade', style: AppTextStyles.bodyBold(color: AppColors.lime)),
              ),
            ],
          ),
        );
    Widget valueRow(String label, String value) => Padding(
          padding: const EdgeInsets.only(bottom: AppDimens.space3),
          child: _Fact(label: label, value: value, selectable: true),
        );
    final shared = d.sharedPhone ?? p.sharedPhone;
    return [
      if (!d.contactUnlocked)
        lockRow('Instagram and email unlock on Silver and above.')
      else ...[
        if ((p.instagram ?? '').isNotEmpty) valueRow('INSTAGRAM', p.instagram!),
        if ((p.contactEmail ?? '').isNotEmpty) valueRow('EMAIL', p.contactEmail!),
      ],
      if (!d.phoneUnlocked)
        lockRow('Phone and WhatsApp numbers are available to Gold and Platinum members.')
      else ...[
        if ((p.phone ?? '').isNotEmpty) valueRow('PHONE', p.phone!),
        if ((p.whatsapp ?? '').isNotEmpty) valueRow('WHATSAPP', p.whatsapp!),
      ],
      if ((shared ?? '').isNotEmpty) valueRow('SHARED NUMBER', shared!),
      const SizedBox(height: AppDimens.space2),
    ];
  }

  /// v3.6 §4.5 Contact Exchange card.
  Widget _exchangeCard(MemberProfileDetail d) {
    final ex = _exchange;
    final status = ex?.status;
    final askedByMe = ex != null && ex.askedBy(_myProfileId);
    final theirPhone = ex?.theirPhone ?? ex?.theirWhatsapp;

    Widget action;
    if (status == 'accepted') {
      action = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            (theirPhone ?? d.sharedPhone ?? '').isNotEmpty ? 'Numbers shared: ${theirPhone ?? d.sharedPhone}' : 'Numbers shared (not on file).',
            style: AppTextStyles.bodyBold(color: AppColors.lime),
          ),
          TextButton(
            onPressed: _acting ? null : _withdrawExchange,
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            child: Text('Withdraw', style: AppTextStyles.body(color: AppColors.muted)),
          ),
        ],
      );
    } else if (status == 'pending' && askedByMe) {
      action = Text('Waiting for a reply. Your points come back if they decline.', style: AppTextStyles.body(color: AppColors.muted));
    } else if (status == 'pending') {
      action = Row(
        children: [
          Expanded(child: PrimaryButton(label: 'ACCEPT', onPressed: _acting ? null : () => _respondExchange(true))),
          const SizedBox(width: AppDimens.space2),
          Expanded(child: SecondaryButton(label: 'DECLINE', onPressed: _acting ? null : () => _respondExchange(false))),
        ],
      );
    } else if (_connection == 'accepted') {
      action = SizedBox(
        width: double.infinity,
        height: 48,
        child: OutlinedButton(
          onPressed: _acting ? null : _requestExchange,
          style: OutlinedButton.styleFrom(
            backgroundColor: const Color(0xFF15190A),
            side: const BorderSide(color: AppColors.lime),
            shape: const RoundedRectangleBorder(),
          ),
          child: Text('REQUEST CONTACT EXCHANGE · 60 PTS', style: AppTextStyles.bodyBold(color: AppColors.lime)),
        ),
      );
    } else {
      action = Text('Available once your Pray & Connect request is accepted.', style: AppTextStyles.secondary().copyWith(fontSize: 12.5));
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppDimens.space5),
      decoration: BoxDecoration(color: AppColors.cardFillDark, border: Border.all(color: AppColors.cardBorderDark)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.lock_outline, color: AppColors.lime, size: 22),
              const SizedBox(width: AppDimens.space3),
              Text('Contact Exchange', style: AppTextStyles.bodyBold().copyWith(fontSize: 18)),
            ],
          ),
          const SizedBox(height: AppDimens.space3),
          Text(
            'Phone, WhatsApp and email are shared only through Contact Exchange, once you both agree.',
            style: AppTextStyles.body(color: AppColors.cream.withOpacity(0.8)).copyWith(fontSize: 14, height: 1.45),
          ),
          const SizedBox(height: AppDimens.space4),
          action,
        ],
      ),
    );
  }

  Widget _bottomBar(MemberProfileDetail d) {
    final String label;
    final bool enabled;
    if (d.blocked) {
      label = 'UNAVAILABLE';
      enabled = false;
    } else if (_connection == 'accepted') {
      label = 'MESSAGE';
      enabled = true;
    } else if (_connection == 'pending') {
      label = 'REQUEST SENT';
      enabled = false;
    } else if (_usage.exhausted) {
      label = 'DAILY LIMIT REACHED';
      enabled = false;
    } else {
      label = _acting ? 'SENDING…' : 'PRAY & CONNECT';
      enabled = !_acting;
    }
    return Container(
      decoration: BoxDecoration(color: AppColors.inkDeep, border: Border(top: BorderSide(color: AppColors.cardBorderDark))),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space3, AppDimens.pageMargin, AppDimens.space3),
          child: Row(
            children: [
              Expanded(flex: 2, child: PrimaryButton(label: label, onPressed: enabled ? _primary : null)),
              const SizedBox(width: AppDimens.space3),
              Expanded(child: SecondaryButton(label: _saved ? 'SAVED' : 'SAVE', onPressed: _toggleSave)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, this.highlighted = false});
  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppDimens.space4, vertical: AppDimens.space3),
      decoration: BoxDecoration(
        border: Border.all(color: highlighted ? AppColors.lime.withOpacity(0.6) : AppColors.cream.withOpacity(0.3)),
      ),
      child: Text(label, style: AppTextStyles.body(color: highlighted ? AppColors.lime : AppColors.cream).copyWith(fontSize: 14.5)),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value, this.selectable = false});
  final String label;
  final String value;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.body().copyWith(fontSize: 15.5);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTextStyles.label(color: AppColors.muted).copyWith(fontSize: 10)),
        const SizedBox(height: 4),
        selectable ? SelectableText(value, style: style) : Text(value, style: style),
      ],
    );
  }
}

/// Full-screen swipeable photos (videos show a placeholder; playback
/// needs the video_player package).
class _MediaViewer extends StatefulWidget {
  const _MediaViewer({required this.items, required this.initialIndex});
  final List<GalleryPhoto> items;
  final int initialIndex;

  @override
  State<_MediaViewer> createState() => _MediaViewerState();
}

class _MediaViewerState extends State<_MediaViewer> {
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
            itemCount: widget.items.length,
            itemBuilder: (context, i) {
              final item = widget.items[i];
              if (item.isVideo) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.play_circle_outline, color: AppColors.lime, size: 64),
                      const SizedBox(height: AppDimens.space3),
                      Text('Intro videos play on covenantconnect.app for now.', style: AppTextStyles.body(color: AppColors.muted)),
                    ],
                  ),
                );
              }
              return InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: Center(child: AspectRatio(aspectRatio: 4 / 5, child: MemberAvatar(storagePath: item.storagePath))),
              );
            },
          ),
          SafeArea(
            child: IconButton(onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close, color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
