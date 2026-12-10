import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../config/app_config.dart';
import '../../models/intro_exchange.dart';
import '../../models/profile.dart';
import '../../repositories/points_repository.dart';
import '../../repositories/spotlight_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/top_up_sheet.dart';
import '../../widgets/app_button.dart';
import '../../widgets/member_avatar.dart';

/// What the profile passes when opening the warm intro screens.
class WarmIntroArgs {
  const WarmIntroArgs({this.profile, this.percent});
  final Profile? profile;
  final int? percent;
}

/// Warm intro — screens 15 (request) and 16 (requested + progress),
/// mobile API v3.7 §3.
///
/// On open it loads, together: my latest request for this member, my
/// boosts (is "intro_priority" active?) and my Points. An open request
/// goes straight to the progress view; none, closed or declined shows
/// the form. "Jump the advisor queue" costs 100 Points for 14 days
/// (`buy_boost`), or reads "Top up" under 100 Points.
class WarmIntroScreen extends StatefulWidget {
  const WarmIntroScreen({super.key, required this.memberId, this.args});

  final String memberId;
  final WarmIntroArgs? args;

  @override
  State<WarmIntroScreen> createState() => _WarmIntroScreenState();
}

class _WarmIntroScreenState extends State<WarmIntroScreen> {
  final _repository = SpotlightRepository();
  final _note = TextEditingController();

  WarmIntroRequest? _request;
  Boost? _priority;
  int _points = 0;
  bool _loading = true;
  bool _sending = false;
  bool _buying = false;

  Profile? get _profile => widget.args?.profile;
  String get _first => ((_profile?.name ?? 'them').trim().split(' ').first);

  static const _priorityCost = 100;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait<Object?>([
        _repository.latestWarmIntro(widget.memberId),
        _repository.myBoosts().catchError((_) => <Boost>[]),
        _repository.myPoints().catchError((_) => 0),
      ]);
      if (!mounted) return;
      final boosts = results[1] as List<Boost>;
      setState(() {
        _request = results[0] as WarmIntroRequest?;
        _priority = boosts.where((b) => b.kind == 'intro_priority').cast<Boost?>().firstWhere((_) => true, orElse: () => null);
        _points = results[2] as int;
      });
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _show(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  Future<void> _send() async {
    setState(() => _sending = true);
    try {
      final r = await _repository.requestWarmIntro(widget.memberId, note: _note.text);
      if (!mounted) return;
      setState(() => _request = r);
      _show('Warm intro requested — Our team will call you before arranging the introduction.');
    } on AlreadyRequestedException catch (e) {
      if (mounted) _show(e.toString());
      await _load();
    } catch (error) {
      if (mounted) _show(BackendError.messageFor(error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _jumpQueue() async {
    if (_points < _priorityCost) {
      // v3.9 §5: same top-up path as the number exchange, then ask again.
      final paid = await showTopUpSheet(context, cost: _priorityCost, what: 'Warm-intro priority');
      if (paid == null || !mounted) return;
      setState(() => _points = paid.walletTotal ?? _points + (paid.credits ?? 0));
      if (_points < _priorityCost) return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.ink,
        title: Text('Jump the advisor queue?', style: AppTextStyles.bodyBold()),
        content: Text(
          'Uses $_priorityCost Covenant Points. Your warm intro requests go to the front of the queue for two weeks. Points spent on priority are not refunded.',
          style: AppTextStyles.secondary(),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Use $_priorityCost Points', style: AppTextStyles.bodyBold(color: AppColors.lime))),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _buying = true);
    try {
      await PointsRepository().spend('intro_priority');
      if (mounted) _show('Your warm-intro requests now go to the front of the queue.');
      await _load();
    } catch (error) {
      if (mounted) _show(error is PointsSpendException ? error.message : pointsErrorMessage(error, BackendError.messageFor(error)));
    } finally {
      if (mounted) setState(() => _buying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final open = _request?.isOpen ?? false;
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(AppDimens.space2, AppDimens.space3, AppDimens.pageMargin, 0),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () => context.pop(),
                          icon: const Icon(Icons.chevron_left, color: AppColors.cream, size: 30),
                        ),
                        Text('WARM INTRO', style: AppTextStyles.label(color: AppColors.cream)),
                      ],
                    ),
                  ),
                  Expanded(
                    child: RefreshIndicator(
                      color: AppColors.lime,
                      onRefresh: _load,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space4, AppDimens.pageMargin, AppDimens.space6),
                        children: open ? _requested() : _form(),
                      ),
                    ),
                  ),
                  _footer(open),
                ],
              ),
      ),
    );
  }

  Widget _queueRow() {
    final p = _priority;
    final active = p != null && (p.expiresAt == null || p.expiresAt!.isAfter(DateTime.now()));
    final String trailing;
    if (active) {
      trailing = '';
    } else if (_points < _priorityCost) {
      trailing = 'TOP UP';
    } else {
      trailing = '$_priorityCost PTS';
    }
    return InkWell(
      onTap: active || _buying ? null : _jumpQueue,
      child: Container(
        padding: const EdgeInsets.all(AppDimens.space4),
        decoration: BoxDecoration(border: Border.all(color: AppColors.cardBorderDark)),
        child: Row(
          children: [
            const Icon(Icons.workspace_premium_outlined, color: AppColors.lime),
            const SizedBox(width: AppDimens.space4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(active ? 'Priority queue active' : 'Jump the advisor queue', style: AppTextStyles.body().copyWith(fontSize: 16)),
                  const SizedBox(height: 2),
                  Text(
                    active
                        ? (p?.expiresAt != null ? 'Until ${_date(p!.expiresAt!)}' : 'Your requests are at the front of the queue')
                        : 'Front of the queue for two weeks',
                    style: AppTextStyles.secondary().copyWith(fontSize: 13),
                  ),
                ],
              ),
            ),
            if (_buying)
              const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.lime))
            else if (trailing.isNotEmpty) ...[
              Text(trailing, style: AppTextStyles.label(color: AppColors.lime)),
              const Icon(Icons.chevron_right, color: AppColors.cream),
            ],
          ],
        ),
      ),
    );
  }

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  static String _date(DateTime d) {
    final l = d.toLocal();
    return '${l.day} ${_months[l.month - 1]}';
  }

  /// Screen 15.
  List<Widget> _form() {
    final p = _profile;
    final ended = _request != null && !_request!.isOpen;
    return [
      if (p != null) ...[
        _MemberHeader(profile: p, percent: widget.args?.percent),
        const SizedBox(height: AppDimens.space4),
        Divider(color: AppColors.cardBorderDark, height: 1),
        const SizedBox(height: AppDimens.space6),
      ],
      Text('Seek a warm intro to $_first', style: AppTextStyles.displayMedium().copyWith(fontSize: 30)),
      const SizedBox(height: AppDimens.space3),
      Text(
        "Our team will call you first to understand what you're praying for, then arrange a guided introduction with $_first if there is mutual interest.",
        style: AppTextStyles.body().copyWith(fontSize: 14.5, height: 1.5),
      ),
      if (ended) ...[
        const SizedBox(height: AppDimens.space3),
        Text('Your last request was ${_request!.label.toLowerCase()}. You can ask again.', style: AppTextStyles.secondary()),
      ],
      const SizedBox(height: AppDimens.space6),
      Text('HOW IT WORKS', style: AppTextStyles.label(color: AppColors.lime)),
      const SizedBox(height: AppDimens.space4),
      const _HowStep(n: 1, title: 'You send the request', body: "Add a short note if you'd like."),
      const _HowStep(n: 2, title: 'A journey advisor calls you', body: "We listen to what you're praying for."),
      const _HowStep(n: 3, title: 'We introduce you both', body: 'Only if there is mutual interest.'),
      const SizedBox(height: AppDimens.space6),
      Text('WHY WOULD YOU LIKE US TO INTRODUCE YOU? (OPTIONAL)', style: AppTextStyles.label(color: AppColors.muted).copyWith(fontSize: 10.5)),
      const SizedBox(height: AppDimens.space3),
      TextField(
        controller: _note,
        minLines: 4,
        maxLines: 6,
        maxLength: 500,
        style: AppTextStyles.body().copyWith(fontSize: 15, height: 1.5),
        cursorColor: AppColors.lime,
        decoration: InputDecoration(
          hintText: 'What stood out to you about their profile?',
          hintStyle: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 14),
          filled: true,
          fillColor: AppColors.cardFillDark,
          contentPadding: const EdgeInsets.all(AppDimens.space4),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: AppColors.cardBorderDark)),
          focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: AppColors.lime)),
        ),
      ),
      const SizedBox(height: AppDimens.space3),
      _queueRow(),
      const SizedBox(height: AppDimens.space5),
      Text('Requesting is free. Our team will call you before arranging the introduction.', style: AppTextStyles.secondary().copyWith(fontSize: 12.5)),
    ];
  }

  /// Screen 16.
  List<Widget> _requested() {
    final r = _request!;
    final steps = [
      ('Requested', 'We have your request.'),
      ('In review', 'A journey advisor is looking at it.'),
      ('Call booked', 'We agree a time to speak with you.'),
      ('Introduced', 'A guided introduction, if there is mutual interest.'),
    ];
    return [
      Row(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: const Color(0xFF1C2109), border: Border.all(color: AppColors.lime.withOpacity(0.4))),
            child: const Icon(Icons.check, color: AppColors.lime, size: 34),
          ),
          if (r.priority) ...[
            const SizedBox(width: AppDimens.space3),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3, vertical: 6),
              color: AppColors.lime,
              child: Text('PRIORITY', style: AppTextStyles.label(color: AppColors.lightForeground)),
            ),
          ],
        ],
      ),
      const SizedBox(height: AppDimens.space5),
      Text('Warm intro requested', style: AppTextStyles.displayMedium().copyWith(fontSize: 32)),
      const SizedBox(height: AppDimens.space3),
      Text('Our team will call you before arranging the introduction with $_first.', style: AppTextStyles.body().copyWith(fontSize: 14.5, height: 1.5)),
      const SizedBox(height: AppDimens.space6),
      Text('PROGRESS', style: AppTextStyles.label(color: AppColors.lime)),
      const SizedBox(height: AppDimens.space4),
      for (var i = 0; i < steps.length; i++)
        _ProgressStep(
          title: steps[i].$1,
          body: steps[i].$2,
          done: r.step >= i + 1,
          last: i == steps.length - 1,
          trailing: i == 0 && r.createdAt != null ? _when(r.createdAt!) : null,
        ),
      if ((r.note ?? '').trim().isNotEmpty) ...[
        const SizedBox(height: AppDimens.space5),
        Text('YOUR NOTE', style: AppTextStyles.label(color: AppColors.muted)),
        const SizedBox(height: AppDimens.space3),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppDimens.space4),
          decoration: BoxDecoration(color: AppColors.cardFillDark, border: Border.all(color: AppColors.cardBorderDark)),
          child: Text(r.note!.trim(), style: AppTextStyles.body().copyWith(fontSize: 15, height: 1.5)),
        ),
      ],
      const SizedBox(height: AppDimens.space4),
      _queueRow(),
    ];
  }

  static String _when(DateTime d) {
    final l = d.toLocal();
    final now = DateTime.now();
    if (l.year == now.year && l.month == now.month && l.day == now.day) return 'TODAY';
    return _date(l).toUpperCase();
  }

  Widget _footer(bool open) {
    return Container(
      decoration: BoxDecoration(border: Border(top: BorderSide(color: AppColors.cardBorderDark))),
      padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space3, AppDimens.pageMargin, AppDimens.space3),
      child: open
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                PrimaryButton(label: "BACK TO ${_first.toUpperCase()}'S PROFILE", onPressed: () => context.pop()),
                const SizedBox(height: AppDimens.space2),
                SecondaryButton(label: "TODAY'S MATCHES", onPressed: () => context.go('/matches')),
              ],
            )
          : PrimaryButton(label: _sending ? 'SENDING…' : 'REQUEST WARM INTRO', onPressed: _sending ? null : _send),
    );
  }
}

class _MemberHeader extends StatelessWidget {
  const _MemberHeader({required this.profile, this.percent});
  final Profile profile;
  final int? percent;

  @override
  Widget build(BuildContext context) {
    final name = (profile.name ?? 'Member').trim().split(' ').first;
    return Row(
      children: [
        SizedBox(
          width: 72,
          height: 72,
          child: (profile.photoUrl ?? '').isNotEmpty
              ? MemberAvatar(storagePath: profile.photoUrl, bucket: AppConfig.bucketProfilePhotos)
              : Container(
                  color: const Color(0xFF242A10),
                  alignment: Alignment.center,
                  child: Text(name.isEmpty ? '?' : name[0].toUpperCase(),
                      style: AppTextStyles.displayLarge(color: const Color(0xFF6E735C)).copyWith(fontSize: 40)),
                ),
        ),
        const SizedBox(width: AppDimens.space4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$name${profile.age != null ? ', ${profile.age}' : ''}', style: AppTextStyles.displaySmall().copyWith(fontSize: 24)),
              Text(
                [profile.location, profile.denomination].whereType<String>().where((e) => e.trim().isNotEmpty).join(' · '),
                style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 13.5),
              ),
            ],
          ),
        ),
        if (percent != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3, vertical: AppDimens.space2),
            decoration: BoxDecoration(border: Border.all(color: AppColors.cream.withOpacity(0.25))),
            child: Column(
              children: [
                Text('$percent%', style: AppTextStyles.displaySmall(color: AppColors.lime).copyWith(fontSize: 22)),
                Text('MATCH', style: AppTextStyles.label(color: AppColors.cream).copyWith(fontSize: 9)),
              ],
            ),
          ),
      ],
    );
  }
}

class _HowStep extends StatelessWidget {
  const _HowStep({required this.n, required this.title, required this.body});
  final int n;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppDimens.space5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(border: Border.all(color: AppColors.lime.withOpacity(0.6))),
            child: Text('$n', style: AppTextStyles.displaySmall(color: AppColors.lime).copyWith(fontSize: 18)),
          ),
          const SizedBox(width: AppDimens.space4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTextStyles.body().copyWith(fontSize: 16)),
                const SizedBox(height: 2),
                Text(body, style: AppTextStyles.secondary().copyWith(fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressStep extends StatelessWidget {
  const _ProgressStep({required this.title, required this.body, required this.done, required this.last, this.trailing});
  final String title;
  final String body;
  final bool done;
  final bool last;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: done ? AppColors.lime : null,
                    border: Border.all(color: done ? AppColors.lime : AppColors.cream.withOpacity(0.35), width: 1.5),
                  ),
                  child: done ? const Icon(Icons.check, size: 16, color: AppColors.lightForeground) : null,
                ),
                if (!last) Expanded(child: Container(width: 1.5, color: AppColors.cream.withOpacity(0.25))),
              ],
            ),
          ),
          const SizedBox(width: AppDimens.space4),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : AppDimens.space5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTextStyles.body(color: done ? AppColors.cream : AppColors.cream.withOpacity(0.85)).copyWith(fontSize: 16)),
                  const SizedBox(height: 2),
                  Text(body, style: AppTextStyles.secondary().copyWith(fontSize: 13)),
                ],
              ),
            ),
          ),
          if (trailing != null) Text(trailing!, style: AppTextStyles.label(color: AppColors.lime)),
        ],
      ),
    );
  }
}
