import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../models/conversation.dart';
import '../../models/points.dart';
import '../../repositories/messaging_repository.dart';
import '../../repositories/points_repository.dart';
import '../../services/backend_error.dart';
import '../../services/in_app_payment.dart';
import '../../services/pending_payment_watcher.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/screen_kit.dart';
import '../../widgets/top_up_sheet.dart';

// ── Shared ──────────────────────────────────────────────────────────────

/// Loads `GET /settings/points` for each Points screen.
mixin _WalletLoader<T extends StatefulWidget> on State<T> {
  final repository = PointsRepository();
  PointsWallet? wallet;
  bool loading = true;

  int? get activityLimit => null;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    try {
      final w = await repository.load(limit: activityLimit);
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

Future<bool?> _ask(BuildContext context, String title, String body, String yes) => showDialog<bool>(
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

void _say(BuildContext context, String m) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(m)));

/// Spends Points on [unlock] from the wallet (56) or Unlocks (58),
/// following v3.9 §5–§6. Returns true when something was bought.
Future<bool> runUnlock(BuildContext context, PointsRepository repository, PointsWallet wallet, PointsUnlock unlock) async {
  if (wallet.isRunning(unlock.kind)) {
    _say(context, '${shortLabelFor(unlock.kind)} is already running — no need to buy it again.');
    return false;
  }
  if (unlock.isPhone) {
    final go = await _ask(
      context,
      unlock.label,
      'Open a chat with someone you are connected with and tap Request numbers. '
          '${unlock.cost} Points are taken when you ask and come back if they decline.',
      'Go to chats',
    );
    if (go == true && context.mounted) context.go('/chats');
    return false;
  }
  if (unlock.isSpotlight) {
    final go = await _ask(
      context,
      unlock.label,
      'Open a match on the Matches tab and reveal their Spotlight there. It stays open for 30 days.',
      'Go to matches',
    );
    if (go == true && context.mounted) context.go('/matches');
    return false;
  }

  String? partnerId;
  if (unlock.isChatUnlock) {
    partnerId = await _pickChat(context, repository);
    if (partnerId == null || !context.mounted) return false;
  }

  var balance = wallet.total;
  if (balance < unlock.cost) {
    final paid = await showTopUpSheet(context, cost: unlock.cost, what: shortLabelFor(unlock.kind));
    if (paid == null || !context.mounted) return false;
    balance = paid.walletTotal ?? balance + (paid.credits ?? 0);
    final again = await _ask(
      context,
      '${formatCount(paid.credits ?? 0)} Points added',
      '${unlock.label} now? It uses ${unlock.cost} of your ${formatCount(balance)} Points.',
      'Unlock · ${unlock.cost} Points',
    );
    if (again != true || !context.mounted) return true;
  } else {
    final yes = await _ask(
      context,
      '${unlock.label}?',
      '${unlock.blurb == null ? '' : '${unlock.blurb}\n\n'}This uses ${unlock.cost} of your ${formatCount(balance)} Points.',
      'Unlock · ${unlock.cost} Points',
    );
    if (yes != true || !context.mounted) return false;
  }

  try {
    if (partnerId != null) {
      await repository.unlockChatThread(partnerId);
    } else {
      await repository.spend(unlock.kind);
    }
    if (context.mounted) _say(context, '${shortLabelFor(unlock.kind)} is on.');
    return true;
  } catch (error) {
    if (!context.mounted) return false;
    if (isNotEnoughPoints(error)) {
      _say(context, 'You do not have enough Covenant Points. Top up to continue.');
      final paid = await showTopUpSheet(context, cost: unlock.cost, what: shortLabelFor(unlock.kind));
      return paid != null;
    }
    _say(context, error is PointsSpendException ? error.message : BackendError.messageFor(error));
    return false;
  }
}

/// Chat extras are bought for one conversation (§6.3).
Future<String?> _pickChat(BuildContext context, PointsRepository repository) async {
  List<Conversation> chats;
  Set<String> unlocked;
  try {
    final results = await Future.wait<Object>([
      MessagingRepository().fetchConversations(),
      repository.unlockedChatPartners().catchError((_) => <String>{}),
    ]);
    chats = (results[0] as ConversationsResult).conversations.where((c) => c.canMessage).toList();
    unlocked = results[1] as Set<String>;
  } catch (error) {
    if (context.mounted) BackendError.showSnackBar(context, error);
    return null;
  }
  if (!context.mounted) return null;
  if (chats.isEmpty) {
    _say(context, 'Chat extras are for a conversation. Connect with someone first.');
    return null;
  }
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    backgroundColor: AppColors.ink,
    shape: const RoundedRectangleBorder(),
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space4, AppDimens.pageMargin, AppDimens.space2),
            child: Text('Which conversation?', style: AppTextStyles.heading()),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final c in chats)
                  ListTile(
                    title: Text(c.partner.fullName ?? 'Member', style: AppTextStyles.body()),
                    trailing: unlocked.contains(c.partner.id)
                        ? Text('Unlocked', style: AppTextStyles.secondary(color: AppColors.lime))
                        : null,
                    onTap: unlocked.contains(c.partner.id) ? null : () => Navigator.of(sheet).pop(c.partner.id),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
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

Widget _rule() => Divider(height: 1, thickness: 1, color: AppColors.cream.withOpacity(0.12));

// ── 56 Wallet ───────────────────────────────────────────────────────────

class PointsWalletScreen extends StatefulWidget {
  const PointsWalletScreen({super.key});

  @override
  State<PointsWalletScreen> createState() => _PointsWalletScreenState();
}

class _PointsWalletScreenState extends State<PointsWalletScreen> with _WalletLoader {
  @override
  void initState() {
    super.initState();
    PendingPaymentWatcher.check().then((_) {
      if (mounted) reload();
    });
  }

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
          final allowance = w.allowanceLine;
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
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(formatCount(w.total), style: AppTextStyles.displayLarge().copyWith(fontSize: 52)),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text('Points', style: AppTextStyles.heading(color: AppColors.muted)),
                            ],
                          ),
                          if (breakdown != null) ...[
                            const SizedBox(height: AppDimens.space2),
                            Text(breakdown, style: AppTextStyles.body(color: AppColors.muted)),
                          ],
                          if (allowance != null) ...[
                            const SizedBox(height: 4),
                            Text(allowance, style: AppTextStyles.secondary()),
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
              Row(
                children: [
                  const Expanded(child: SectionLabel('Spend your Points')),
                  GestureDetector(
                    onTap: () => _open('/profile/points/unlocks'),
                    child: Text('Details', style: AppTextStyles.secondary(color: AppColors.lime)),
                  ),
                ],
              ),
              const SizedBox(height: AppDimens.space3),
              _rule(),
              for (final u in w.unlocks)
                _ArrowRow(
                  label: shortLabelFor(u.kind),
                  value: w.isRunning(u.kind) ? 'Active' : _pts(u.cost),
                  onTap: () async {
                    if (await runUnlock(context, repository, w, u)) reload();
                  },
                ),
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

class _BuyPointsScreenState extends State<BuyPointsScreen> with _WalletLoader {
  PointsBundle? _selected;
  String _currency = 'NGN';
  PayPhase? _phase;
  bool _starting = false;

  bool get _busy => _starting || _phase != null;

  @override
  void initState() {
    super.initState();
    PendingPaymentWatcher.check();
  }

  /// v4.1 — card sheet first, Paystack's page inside the app otherwise.
  Future<void> _pay(PointsBundle bundle) async {
    setState(() {
      _selected = bundle;
      _starting = true;
    });
    try {
      final start = await repository.startCheckout(bundle, _currency);
      if (!mounted) return;
      setState(() => _starting = false);
      final check = await payInApp(
        context,
        start: start,
        kind: 'points',
        onPhase: (p) {
          if (mounted) setState(() => _phase = p);
        },
      );
      if (!mounted) return;
      if (check.paid) {
        context.pushReplacement('/profile/points/added', extra: repository.purchaseFrom(check, bundle, _currency));
      } else if (check.failed) {
        _say(context, paymentFailedMessage);
      } else if (!check.cancelled) {
        _say(context, stillConfirmingMessage);
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) {
        setState(() {
          _starting = false;
          _phase = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return _page(
      context,
      title: 'Buy Points',
      body: loadingOr((w) {
        final bundles = w.bundles.where((b) => b.minorFor(_currency) != null).toList();
        if (bundles.isEmpty) {
          return ListView(padding: _listPadding, children: [Text('No bundles in this currency.', style: AppTextStyles.secondary())]);
        }
        final selected = bundles.any((b) => b.id == _selected?.id)
            ? _selected!
            : bundles.firstWhere((b) => b.best, orElse: () => bundles.first);
        final price = selected.minorFor(_currency) ?? 0;
        return ListView(
          padding: _listPadding,
          children: [
            Text('Points never expire. Pay once, use any time.', style: AppTextStyles.body(color: AppColors.muted)),
            const SizedBox(height: AppDimens.space4),
            CurrencySwitch(value: _currency, onChanged: _busy ? null : (c) => setState(() => _currency = c)),
            const SizedBox(height: AppDimens.space4),
            for (final b in bundles) ...[
              BundleTile(
                bundle: b,
                currency: _currency,
                large: true,
                selected: b.id == selected.id,
                onTap: _busy ? null : () => setState(() => _selected = b),
              ),
              const SizedBox(height: AppDimens.space3),
            ],
            const SizedBox(height: AppDimens.space2),
            const SectionLabel('Payment', divider: true),
            const SizedBox(height: AppDimens.space4),
            _Card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Paystack · card, transfer or USSD', style: AppTextStyles.heading()),
                  const SizedBox(height: 4),
                  Text(
                      'Secure checkout in ${_currency == 'USD' ? 'US dollars' : 'Naira'}, without leaving the app',
                      style: AppTextStyles.secondary()),
                ],
              ),
            ),
            const SizedBox(height: AppDimens.space5),
            BigPrimaryButton(
              label: _phase == PayPhase.confirming
                  ? 'Confirming your payment…'
                  : 'Pay ${formatMoney(price, _currency)} for ${formatCount(selected.points)} Points',
              busy: _busy,
              onPressed: () => _pay(selected),
            ),
            const SizedBox(height: AppDimens.space4),
            Center(child: Text('You will get a receipt by email.', style: AppTextStyles.secondary())),
          ],
        );
      }),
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
                        child: w.isRunning(u.kind)
                            ? const Icon(Icons.check, color: AppColors.lime, size: 22)
                            : Container(
                                width: 20,
                                height: 20,
                                decoration:
                                    BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppColors.lime, width: 2)),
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
                      const SizedBox(width: AppDimens.space3),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(_pts(u.cost), style: AppTextStyles.heading(color: AppColors.lime)),
                          const SizedBox(height: 4),
                          Text(w.isRunning(u.kind) ? 'Active' : 'Unlock', style: AppTextStyles.body(color: AppColors.muted)),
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
  int? get activityLimit => 100;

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
                _Card(child: Text('Nothing is running right now.', style: AppTextStyles.body(color: AppColors.muted))),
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
                      if (b.endsAt != null) ...[
                        const SizedBox(height: 2),
                        Text(formatUntil(b.endsAt!), style: AppTextStyles.secondary()),
                      ],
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
                for (final b in w.ended)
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

// ── 60 Points activity (+ usage and payments, §8–§9.1) ─────────────────

class PointsActivityScreen extends StatefulWidget {
  const PointsActivityScreen({super.key});

  @override
  State<PointsActivityScreen> createState() => _PointsActivityScreenState();
}

class _PointsActivityScreenState extends State<PointsActivityScreen> with _WalletLoader {
  String _filter = 'All';

  @override
  int? get activityLimit => 100;

  @override
  Widget build(BuildContext context) {
    return _page(
      context,
      title: 'Points activity',
      body: loadingOr((w) {
        final items = w.activity.where((a) => _filter == 'All' || (_filter == 'Earned' ? a.earned : !a.earned)).toList();
        final payments = w.payments.where((p) => !p.status.contains('pending')).toList();
        return ListView(
          padding: _listPadding,
          children: [
            _balanceLine(w),
            if (w.lifetimePurchased != null || w.lifetimeSpent != null || w.allowanceLine != null) ...[
              const SizedBox(height: AppDimens.space3),
              Row(
                children: [
                  if (w.lifetimePurchased != null) _Stat(label: 'Bought so far', value: formatCount(w.lifetimePurchased!)),
                  if (w.lifetimeSpent != null) _Stat(label: 'Spent so far', value: formatCount(w.lifetimeSpent!)),
                ],
              ),
              if (w.allowanceLine != null) ...[
                const SizedBox(height: AppDimens.space2),
                Text(w.allowanceLine!, style: AppTextStyles.secondary()),
              ],
            ],
            const SizedBox(height: AppDimens.space5),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final f in const ['All', 'Earned', 'Spent', 'Payments'])
                  SquareChip(label: f, selected: f == _filter, onTap: () => setState(() => _filter = f)),
              ],
            ),
            const SizedBox(height: AppDimens.space3),
            if (_filter == 'Payments') ...[
              if (payments.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppDimens.space6),
                  child: Text('No Points payments yet.', style: AppTextStyles.secondary()),
                )
              else
                for (final p in payments) _PaymentRow(payment: p),
              const SizedBox(height: AppDimens.space4),
              Center(
                child: Text('Points payments have no PDF receipt — the email is your receipt.',
                    style: AppTextStyles.secondary(), textAlign: TextAlign.center),
              ),
            ] else ...[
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
          ],
        );
      }),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(), style: AppTextStyles.label(color: AppColors.muted)),
          const SizedBox(height: 2),
          Text(value, style: AppTextStyles.heading()),
        ],
      ),
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({required this.item});
  final PointsActivity item;

  IconData get _icon => switch (item.kind) {
        'purchase' => Icons.add,
        'allowance' => Icons.calendar_month_outlined,
        'reward' => Icons.local_fire_department_outlined,
        'refund' => Icons.undo,
        'admin' => Icons.volunteer_activism_outlined,
        _ => item.earned ? Icons.add : Icons.remove,
      };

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
            decoration: BoxDecoration(shape: BoxShape.circle, color: plus ? kTintFill : AppColors.cream.withOpacity(0.06)),
            child: Icon(_icon, color: plus ? AppColors.lime : AppColors.muted, size: 20),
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
            '${plus ? '+' : ''}${formatCount(item.delta)}',
            style: AppTextStyles.heading(color: plus ? AppColors.lime : AppColors.cream.withOpacity(0.8)),
          ),
        ],
      ),
    );
  }
}

class _PaymentRow extends StatelessWidget {
  const _PaymentRow({required this.payment});
  final PointsPayment payment;

  @override
  Widget build(BuildContext context) {
    final p = payment;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.cream.withOpacity(0.12)))),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${formatCount(p.credits)} Points · ${formatMoney(p.amountMinor, p.currency)} · ${formatDay(p.at)}',
                    style: AppTextStyles.body()),
                if (p.failed) ...[
                  const SizedBox(height: 2),
                  Text("Payment didn't go through", style: AppTextStyles.secondary(color: AppColors.alert)),
                ],
              ],
            ),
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
      if (p.paidMinor != null) row('Paid', formatMoney(p.paidMinor!, p.currency), bold: true, last: p.receipt == null),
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
