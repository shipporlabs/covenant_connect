import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../models/spark.dart';
import '../../repositories/sparks_repository.dart';
import '../../services/backend_error.dart';
import '../../services/pending_payment_watcher.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/screen_kit.dart';
import 'sparks_screen.dart' show SparkPicture;

/// My Sparks — v4.0 §6. Bought and received, newest first. No live
/// updates: reloads on open and on pull-to-refresh.
class SparkOrdersScreen extends StatefulWidget {
  const SparkOrdersScreen({super.key});

  @override
  State<SparkOrdersScreen> createState() => _SparkOrdersScreenState();
}

class _SparkOrdersScreenState extends State<SparkOrdersScreen> {
  final _repository = SparksRepository();
  List<SparkOrder>? _orders;
  String _filter = 'All';
  String? _error;

  @override
  void initState() {
    super.initState();
    PendingPaymentWatcher.check().then((_) => _load());
  }

  Future<void> _load() async {
    try {
      final orders = await _repository.orders();
      if (mounted) {
        setState(() {
          _orders = orders;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = BackendError.messageFor(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final orders = _orders;
    final shown = orders == null
        ? const <SparkOrder>[]
        : orders.where((o) => _filter == 'All' || (_filter == 'Sent' ? o.isBuyer : !o.isBuyer)).toList();
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Column(
          children: [
            TitleBar(title: 'My Sparks', onBack: () => context.pop()),
            Expanded(
              child: orders == null
                  ? Center(
                      child: _error == null
                          ? const CircularProgressIndicator(color: AppColors.lime)
                          : TextButton(onPressed: _load, child: Text(_error!, style: AppTextStyles.secondary(color: AppColors.lime))),
                    )
                  : RefreshIndicator(
                      color: AppColors.lime,
                      onRefresh: _load,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space2, AppDimens.pageMargin, AppDimens.space8),
                        children: [
                          Wrap(
                            spacing: 10,
                            children: [
                              for (final f in const ['All', 'Sent', 'Received'])
                                SquareChip(label: f, selected: _filter == f, onTap: () => setState(() => _filter = f)),
                            ],
                          ),
                          const SizedBox(height: AppDimens.space4),
                          if (shown.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: AppDimens.space8),
                              child: Column(
                                children: [
                                  Text('No Sparks here yet.', style: AppTextStyles.secondary()),
                                  const SizedBox(height: AppDimens.space3),
                                  TextButton(
                                    onPressed: () => context.go('/community/sparks'),
                                    child: Text('Browse Sparks', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                                  ),
                                ],
                              ),
                            )
                          else
                            for (final o in shown) ...[
                              _OrderRow(
                                order: o,
                                onTap: () async {
                                  await context.push('/community/sparks/orders/${o.id}');
                                  if (mounted) _load();
                                },
                              ),
                              const SizedBox(height: AppDimens.space2),
                            ],
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OrderRow extends StatelessWidget {
  const _OrderRow({required this.order, required this.onTap});
  final SparkOrder order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final o = order;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: kFieldFill, border: Border.all(color: AppColors.cream.withOpacity(0.15))),
        child: Row(
          children: [
            SizedBox(width: 56, height: 56, child: SparkPicture(imageUrl: o.productImageUrl, emoji: o.productEmoji, emojiSize: 26)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(o.productTitle, style: AppTextStyles.bodyBold(), maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text(
                    [o.subtitle, if (o.createdAt != null) sparkDay(o.createdAt!)].join(' · '),
                    style: AppTextStyles.secondary(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  SparkStatusPill(label: o.awaitingPayment ? 'Awaiting payment' : o.statusLabel, status: o.status),
                ],
              ),
            ),
            if (o.isBuyer && o.priceLabel != null)
              Text(o.priceLabel!, style: AppTextStyles.body(color: AppColors.muted)),
          ],
        ),
      ),
    );
  }
}

/// The server's status label in a pill (never our own wording).
class SparkStatusPill extends StatelessWidget {
  const SparkStatusPill({super.key, required this.label, required this.status});
  final String label;
  final String status;

  @override
  Widget build(BuildContext context) {
    final bad = status == 'cancelled' || status == 'refunded' || status == 'failed' || status == 'disputed';
    final good = status == 'fulfilled';
    final color = bad ? AppColors.alert : (good ? AppColors.lime : AppColors.cream.withOpacity(0.8));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.6)),
      ),
      child: Text(label, style: AppTextStyles.secondary(color: color)),
    );
  }
}
