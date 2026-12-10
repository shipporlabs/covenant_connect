import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/points.dart';
import '../../repositories/points_repository.dart';
import '../../repositories/spotlight_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/screen_kit.dart';

// ── Shared ──────────────────────────────────────────────────────────────

/// Loads the wallet and keeps it fresh for each Points screen.
mixin _WalletLoader<T extends StatefulWidget> on State<T> {
  final repository = PointsRepository();
  PointsWallet? wallet;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    try {
      final w = await repository.load();
      if (mounted) setState(() => wallet = w);
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Widget loadingOr(Widget Function(PointsWallet w) build) {
    final w = wallet;
    if (w == null) {
      return loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
          : Center(
              child: TextButton(
                onPressed: () {
                  setState(() => loading = true);
                  reload();
                },
                child: Text("Couldn't load your Points. Tap to retry.", style: AppTextStyles.secondary(color: AppColors.lime)),
              ),
            );
    }
    return RefreshIndicator(color: AppColors.lime, onRefresh: reload, child: build(w));
  }
}

String _pts(int n) => '${formatCount(n)} pts';

Widget _balanceLine(PointsWallet w) =>
    Text('Balance ${formatCount(w.total)} Points', style: AppTextStyles.heading(color: AppColors.lime));

/// Spends Points on [unlock], from the wallet (56) or Unlocks (58).
/// Returns true when something was unlocked.
Future<bool> runUnlock(BuildContext context, PointsRepository repository, PointsWallet wallet, PointsUnlock unlock) async {
  Future<bool?> ask(String title, String body, String yes) => showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          backgroundColor: AppColors.ink,
          shape: const RoundedRectangleBorder(),
          title: Text(title, style: AppTextStyles.heading()),
          content: Text(body, style: AppTextStyles.body(color: AppColors.muted)),
          actions: [
            TextButton(onPressed: () => Navigator.of(d).pop(false), child: Text('Not now', style: AppTextStyles.secondary())),
            TextButton(
              onPressed: () => Navigator.of(d).pop(true),
              child: Text(yes, style: AppTextStyles.bodyBold(color: AppColors.lime)),
            ),
          ],
        ),
      );

  if (wallet.total < unlock.cost) {
    final buy = await ask(
      'Not enough Points',
      '${unlock.label} costs ${unlock.cost} Points. You have ${wallet.total}.',
      'Buy Points',
    );
    if (buy == true && context.mounted) context.push('/profile/points/buy');
    return false;
  }
  if (unlock.isPhone) {
    final go = await ask(
      unlock.label,
      'Open a chat with someone you are connected with and tap Request numbers. '
          '${unlock.cost} Points are taken when you ask and refunded if they decline.',
      'Go to chats',
    );
    if (go == true && context.mounted) context.go('/chats');
    return false;
  }
  if (unlock.isSpotlight) {
    final go = await ask(
      unlock.label,
      'Open a match on the Matches tab and reveal their Spotlight there. It stays open for 30 days.',
      'Go to matches',
    );
    if (go == true && context.mounted) context.go('/matches');
    return false;
  }
  final yes = await ask(
    '${unlock.label}?',
    '${unlock.blurb == null ? '' : '${unlock.blurb}. '}This uses ${unlock.cost} of your ${wallet.total} Points.',
    'Unlock for ${unlock.cost} pts',
  );
  if (yes != true || !context.mounted) return false;
  try {
    await repository.unlock(unlock);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${unlock.label} is on.')));
    }
    return true;
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(pointsErrorMessage(error, BackendError.messageFor(error)))));
    }
    return false;
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child, this.tinted = false, this.onTap, this.padding});
  final Widget child;
  final bool tinted;
  final VoidCallback? onTap;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: padding ?? const EdgeInsets.fromLTRB(20, 18, 20, 18),
        decoration: BoxDecoration(
          color: tinted ? kTintFill : kFieldFill,
          border: Border.all(color: tinted ? kTintBorder : AppColors.cream.withOpacity(0.15)),
        ),
        child: child,
      ),
    );
  }
}

Widget _page(BuildContext context, {required String title, required Widget body}) => Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Column(
          children: [
            TitleBar(title: title, onBack: () => context.pop()),
            Expanded(child: body),
          ],
        ),
      ),
    );

const _listPadding = EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space3, AppDimens.pageMargin, AppDimens.space8);

// ── 56 Wallet ───────────────────────────────────────────────────────────

class PointsWalletScreen extends StatefulWidget {
  const PointsWalletScreen({super.key});

  @override
  State<PointsWalletScreen> createState() => _PointsWalletScreenState();
}

class _PointsWalletScreenState extends State<PointsWalletScreen> with _WalletLoader {
  Future<void> _open(String path) async {
    await context.push(path);
    if (mounted) reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: loadingOr((w) {
          final breakdown = w.breakdown;
          return ListView(
            padding: _listPadding,
            children: [
              if (context.canPop())
                Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    onPressed: () => context.pop(),
                    icon: const Icon(Icons.chevron_left, color: AppColors.cream, size: 30),
                  ),
                ),
              Text('Covenant Points', style: AppTextStyles.displayLarge()),
              const SizedBox(height: 6),
              Text('Free messaging always. Points unlock extras.', style: AppTextStyles.body(color: AppColors.muted)),
              const SizedBox(height: AppDimens.space6),
              _Card(
                tinted: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('YOUR BALANCE', style: AppTextStyles.label(color: AppColors.lime)),
                          const SizedBox(height: 4),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(formatCount(w.total), style: AppTextStyles.displayLarge().copyWith(fontSize: 52)),
                              const SizedBox(width: 8),
                              Text('Points', style: AppTextStyles.heading(color: AppColors.muted)),
                            ],
                          ),
                          if (breakdown != null) ...[
                            const SizedBox(height: AppDimens.space2),
                            Text(breakdown, style: AppTextStyles.body(color: AppColors.muted)),
                          ],
                          const SizedBox(height: AppDimens.space2),
                          Text('Bought Points never expire', style: AppTextStyles.body(color: AppColors.lime)),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: () => _open('/profile/points/buy'),
                      child: Container(
                        color: AppColors.lime,
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        child: Text('Buy Points', style: AppTextStyles.bodyBold(color: AppColors.ink)),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppDimens.space6),
              GestureDetector(
                onTap: () => _open('/profile/points/benefits'),
                child: const SectionLabel('Active right now', divider: true),
              ),
              const SizedBox(height: AppDimens.space3),
              if (w.active.isEmpty)
                Text('Nothing running. Unlock something below.', style: AppTextStyles.secondary())
              else
                for (final b in w.active) ...[
                  _Card(
                    onTap: () => _open('/profile/points/benefits'),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(b.label, style: AppTextStyles.heading()),
                              const SizedBox(height: 4),
                              Text(b.leftLabel, style: AppTextStyles.body(color: AppColors.lime)),
                            ],
                          ),
                        ),
                        if (b.cost != null) Text(_pts(b.cost!), style: AppTextStyles.body(color: AppColors.muted)),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppDimens.space2),
                ],
              const SizedBox(height: AppDimens.space5),
              const SectionLabel('Spend your Points', divider: true),
              for (final u in w.unlocks.where((u) => !u.kind.contains('boost') && !u.kind.contains('viewer')))
                _ArrowRow(
                  label: u.listLabel,
                  value: _pts(u.cost),
                  onTap: () async {
                    if (await runUnlock(context, repository, w, u)) reload();
                  },
                ),
              _ArrowRow(label: 'All unlocks', value: '', onTap: () => _open('/profile/points/unlocks')),
              const SizedBox(height: AppDimens.space6),
              Row(
                children: [
                  Expanded(child: Text('Points activity', style: AppTextStyles.heading())),
                  GestureDetector(
                    onTap: () => _open('/profile/points/activity'),
                    child: Text('See all', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                  ),
                ],
              ),
              const SizedBox(height: AppDimens.space2),
              if (w.activity.isEmpty)
                Text('No Points activity yet.', style: AppTextStyles.secondary())
              else
                for (final a in w.activity.take(3)) _ActivityRow(item: a),
            ],
          );
        }),
      ),
    );
  }
}

class _ArrowRow extends StatelessWidget {
  const _ArrowRow({required this.label, required this.value, required this.onTap});
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 18),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.cream.withOpacity(0.12)))),
        child: Row(
          children: [
            Expanded(child: Text(label, style: AppTextStyles.heading())),
            if (value.isNotEmpty) Text(value, style: AppTextStyles.heading(color: AppColors.lime)),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}

// ── 57 Buy Points ───────────────────────────────────────────────────────

class BuyPointsScreen extends StatefulWidget {
  const BuyPointsScreen({super.key});

  @override
  State<BuyPointsScreen> createState() => _BuyPointsScreenState();
}

class _BuyPointsScreenState extends State<BuyPointsScreen> with _WalletLoader, WidgetsBindingObserver {
  PointsBundle? _selected;
  bool _starting = false;
  bool _awaitingReturn = false;
  bool _confirming = false;
  String? _previousRowKey;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _awaitingReturn) {
      _awaitingReturn = false;
      _poll();
    }
  }

  static String? _rowKey(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) return null;
    final r = rows.first;
    return '${r['id'] ?? r['reference'] ?? ''}|${r['created_at'] ?? ''}';
  }

  Future<void> _pay(PointsBundle bundle) async {
    setState(() => _starting = true);
    try {
      try {
        _previousRowKey = _rowKey((await repository.checkoutStatus()).latestPoints);
      } catch (_) {
        _previousRowKey = null;
      }
      final url = await repository.startCheckout(bundle);
      final opened = await launchUrl(Uri.parse(url), mode: LaunchMode.inAppBrowserView);
      if (!opened) throw StateError('Could not open the Paystack page.');
      _awaitingReturn = true;
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  /// Every 3 seconds for up to 60 seconds (v3 guide), until the newest
  /// Points purchase is no longer pending.
  Future<void> _poll() async {
    final bundle = _selected;
    if (bundle == null || !mounted) return;
    setState(() => _confirming = true);
    try {
      for (var i = 0; i < 20; i++) {
        if (!mounted) return;
        final status = await repository.checkoutStatus();
        final rows = status.latestPoints;
        final key = _rowKey(rows);
        final state = rows.isEmpty ? null : rows.first['status']?.toString().toLowerCase();
        if (key != null && key != _previousRowKey && state != null && state != 'pending') {
          if (state == 'paid' || state == 'success' || state == 'completed' || state == 'active') {
            final purchase = await repository.purchaseFrom(status, bundle);
            if (mounted) context.pushReplacement('/profile/points/added', extra: purchase);
          } else if (mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text("The payment didn't go through. You weren't charged for Points.")));
          }
          return;
        }
        await Future<void>.delayed(const Duration(seconds: 3));
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Still waiting for Paystack to confirm. Your Points will appear in your wallet once it does.'),
        ));
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _page(
      context,
      title: 'Buy Points',
      body: loadingOr((w) {
        final bundles = w.bundles;
        final selected = _selected ?? bundles.firstWhere((b) => b.popular, orElse: () => bundles.first);
        return ListView(
          padding: _listPadding,
          children: [
            Text('Points never expire. Pay once, use any time.', style: AppTextStyles.body(color: AppColors.muted)),
            const SizedBox(height: AppDimens.space5),
            for (final b in bundles) ...[
              _BundleCard(bundle: b, selected: b.id == selected.id, onTap: () => setState(() => _selected = b)),
              const SizedBox(height: AppDimens.space3),
            ],
            const SizedBox(height: AppDimens.space2),
            const SectionLabel('Payment', divider: true),
            const SizedBox(height: AppDimens.space4),
            _Card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Paystack · card or transfer', style: AppTextStyles.heading()),
                  const SizedBox(height: 4),
                  Text('Secure checkout in Naira', style: AppTextStyles.secondary()),
                ],
              ),
            ),
            const SizedBox(height: AppDimens.space5),
            BigPrimaryButton(
              label: _confirming
                  ? 'Confirming payment…'
                  : 'Pay ${formatNaira(selected.price, currency: selected.currency)} for ${formatCount(selected.points)} Points',
              busy: _starting || _confirming,
              onPressed: () {
                _selected = selected;
                _pay(selected);
              },
            ),
            const SizedBox(height: AppDimens.space4),
            Center(child: Text('You will get a receipt by email.', style: AppTextStyles.secondary())),
          ],
        );
      }),
    );
  }
}

class _BundleCard extends StatelessWidget {
  const _BundleCard({required this.bundle, required this.selected, required this.onTap});
  final PointsBundle bundle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tag = bundle.tagline;
    return _Card(
      tinted: selected,
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${formatCount(bundle.points)} Points', style: AppTextStyles.displayMedium()),
                if (tag != null) ...[
                  const SizedBox(height: 6),
                  Text(tag, style: AppTextStyles.body(color: bundle.popular || selected ? AppColors.lime : AppColors.muted)),
                ],
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatNaira(bundle.price, currency: bundle.currency),
                style: AppTextStyles.heading(color: selected ? AppColors.lime : AppColors.cream),
              ),
              const SizedBox(height: 6),
              Text(selected ? 'Selected' : 'Select', style: AppTextStyles.body(color: AppColors.muted)),
            ],
          ),
        ],
      ),
    );
  }
}

// ── 58 Unlocks ──────────────────────────────────────────────────────────

class PointsUnlocksScreen extends StatefulWidget {
  const PointsUnlocksScreen({super.key});

  @override
  State<PointsUnlocksScreen> createState() => _PointsUnlocksScreenState();
}

class _PointsUnlocksScreenState extends State<PointsUnlocksScreen> with _WalletLoader {
  @override
  Widget build(BuildContext context) {
    return _page(
      context,
      title: 'Unlocks',
      body: loadingOr((w) => ListView(
            padding: _listPadding,
            children: [
              _balanceLine(w),
              const SizedBox(height: AppDimens.space5),
              for (final u in w.unlocks) ...[
                _Card(
                  onTap: () async {
                    if (await runUnlock(context, repository, w, u)) reload();
                  },
                  padding: const EdgeInsets.fromLTRB(16, 20, 20, 20),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: const BoxDecoration(color: kTintFill, shape: BoxShape.circle),
                        alignment: Alignment.center,
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppColors.lime, width: 2)),
                        ),
                      ),
                      const SizedBox(width: AppDimens.space4),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(u.label, style: AppTextStyles.heading()),
                            if (u.blurb != null) ...[
                              const SizedBox(height: 4),
                              Text(u.blurb!, style: AppTextStyles.secondary()),
                            ],
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(_pts(u.cost), style: AppTextStyles.heading(color: AppColors.lime)),
                          const SizedBox(height: 4),
                          Text('Unlock', style: AppTextStyles.body(color: AppColors.muted)),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppDimens.space3),
              ],
              const SizedBox(height: AppDimens.space2),
              const TintNote('Messaging is always free. Extra Pray & Connect can stack up to five times a day.'),
            ],
          )),
    );
  }
}

// ── 59 Active benefits ──────────────────────────────────────────────────

class ActiveBenefitsScreen extends StatefulWidget {
  const ActiveBenefitsScreen({super.key});

  @override
  State<ActiveBenefitsScreen> createState() => _ActiveBenefitsScreenState();
}

class _ActiveBenefitsScreenState extends State<ActiveBenefitsScreen> with _WalletLoader {
  @override
  Widget build(BuildContext context) {
    return _page(
      context,
      title: 'Active benefits',
      body: loadingOr((w) => ListView(
            padding: _listPadding,
            children: [
              Text('What your Points are doing right now.', style: AppTextStyles.body(color: AppColors.muted)),
              const SizedBox(height: AppDimens.space5),
              if (w.active.isEmpty)
                _Card(
                  child: Text('Nothing is running right now.', style: AppTextStyles.body(color: AppColors.muted)),
                ),
              for (final b in w.active) ...[
                _Card(
                  tinted: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(b.label, style: AppTextStyles.heading())),
                          if (b.cost != null) Text(_pts(b.cost!), style: AppTextStyles.body(color: AppColors.muted)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(b.leftLabel, style: AppTextStyles.body(color: AppColors.lime)),
                      const SizedBox(height: AppDimens.space3),
                      LinearProgressIndicator(
                        value: b.remainingFraction,
                        minHeight: 5,
                        color: AppColors.lime,
                        backgroundColor: AppColors.cream.withOpacity(0.12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppDimens.space3),
              ],
              if (w.ended.isNotEmpty) ...[
                const SizedBox(height: AppDimens.space2),
                const SectionLabel('Recently ended', divider: true),
                for (final b in w.ended.take(6))
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.cream.withOpacity(0.12)))),
                    child: Row(
                      children: [
                        Expanded(child: Text(b.label, style: AppTextStyles.heading())),
                        if (b.endsAt != null)
                          Text(formatDay(b.endsAt!, relative: true), style: AppTextStyles.body(color: AppColors.muted)),
                      ],
                    ),
                  ),
              ],
              const SizedBox(height: AppDimens.space3),
              _Card(
                child: Text(
                  'Boosts run for 24 hours, Spotlight reveal for 30 days and warm-intro priority for 14 days.',
                  style: AppTextStyles.body(color: AppColors.muted).copyWith(height: 1.5),
                ),
              ),
            ],
          )),
    );
  }
}

// ── 60 Points activity ─────────────────────────────────────────────────

class PointsActivityScreen extends StatefulWidget {
  const PointsActivityScreen({super.key});

  @override
  State<PointsActivityScreen> createState() => _PointsActivityScreenState();
}

class _PointsActivityScreenState extends State<PointsActivityScreen> with _WalletLoader {
  String _filter = 'All';

  @override
  Widget build(BuildContext context) {
    return _page(
      context,
      title: 'Points activity',
      body: loadingOr((w) {
        final items = w.activity.where((a) => _filter == 'All' || (_filter == 'Earned' ? a.earned : !a.earned)).toList();
        return ListView(
          padding: _listPadding,
          children: [
            _balanceLine(w),
            const SizedBox(height: AppDimens.space5),
            Wrap(
              spacing: 10,
              children: [
                for (final f in const ['All', 'Earned', 'Spent'])
                  SquareChip(label: f, selected: f == _filter, onTap: () => setState(() => _filter = f)),
              ],
            ),
            const SizedBox(height: AppDimens.space3),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppDimens.space6),
                child: Text('Nothing here yet.', style: AppTextStyles.secondary()),
              )
            else
              for (final a in items) _ActivityRow(item: a),
            const SizedBox(height: AppDimens.space6),
            Center(
              child: Text(
                'Membership Points refresh monthly. Bought Points never expire.',
                style: AppTextStyles.secondary(),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        );
      }),
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({required this.item});
  final PointsActivity item;

  @override
  Widget build(BuildContext context) {
    final plus = item.earned;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.cream.withOpacity(0.12)))),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: plus ? kTintFill : AppColors.cream.withOpacity(0.06),
            ),
            child: Icon(plus ? Icons.add : Icons.remove, color: plus ? AppColors.lime : AppColors.muted, size: 22),
          ),
          const SizedBox(width: AppDimens.space4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.label, style: AppTextStyles.heading()),
                const SizedBox(height: 2),
                Text(formatDay(item.at), style: AppTextStyles.secondary()),
              ],
            ),
          ),
          Text(
            '${plus ? '+' : ''}${formatCount(item.amount)}',
            style: AppTextStyles.heading(color: plus ? AppColors.lime : AppColors.cream.withOpacity(0.8)),
          ),
        ],
      ),
    );
  }
}

// ── 61 Purchase confirmed ───────────────────────────────────────────────

class PointsAddedScreen extends StatelessWidget {
  const PointsAddedScreen({super.key, required this.purchase});
  final PointsPurchase purchase;

  @override
  Widget build(BuildContext context) {
    final p = purchase;
    Widget row(String label, String value, {bool bold = false, bool last = false}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          decoration: BoxDecoration(
            border: last ? null : Border(bottom: BorderSide(color: AppColors.cream.withOpacity(0.12))),
          ),
          child: Row(
            children: [
              Text(label, style: AppTextStyles.body(color: AppColors.muted)),
              const SizedBox(width: AppDimens.space3),
              Expanded(
                child: Text(
                  value,
                  textAlign: TextAlign.right,
                  style: bold ? AppTextStyles.heading() : AppTextStyles.body(color: AppColors.cream.withOpacity(0.85)),
                ),
              ),
            ],
          ),
        );

    final rows = <Widget>[
      if (p.paid != null) row('Paid', formatNaira(p.paid!, currency: p.currency), bold: true, last: p.receipt == null),
      if (p.receipt != null) row('Receipt', p.receipt!, last: true),
    ];

    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: ResultScreenBody(
          icon: const Icon(Icons.check, color: AppColors.lime, size: 64),
          title: '${formatCount(p.points)} Points added',
          body: p.newBalance != null ? 'Your new balance is ${formatCount(p.newBalance!)} Points.' : 'They are in your wallet now.',
          middle: rows.isEmpty
              ? null
              : Container(
                  decoration: BoxDecoration(color: kFieldFill, border: Border.all(color: AppColors.cream.withOpacity(0.15))),
                  child: Column(children: rows),
                ),
          note: p.email == null
              ? 'These Points never expire.'
              : 'These Points never expire.\nA receipt has been emailed to ${p.email}.',
          primaryLabel: 'Spend my Points',
          onPrimary: () => context.pushReplacement('/profile/points/unlocks'),
          secondaryLabel: 'Back to wallet',
          onSecondary: () => context.go('/profile/points'),
        ),
      ),
    );
  }
}
