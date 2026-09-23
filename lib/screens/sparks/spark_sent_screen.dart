import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../models/spark.dart';
import '../../repositories/sparks_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';

/// Confirmation reached after `SparksRepository.placeOrder` inserts a
/// real `spark_orders` row (see SendSparkScreen) — order id, amount,
/// expected/scheduled date, and "View my orders"/"Back to Sparks".
/// Re-fetches the order from `spark_orders` so a refresh/deep-link shows
/// real data rather than relying on nav-arg passing. The order is
/// `pending` at this point, not yet paid/confirmed — see
/// SparksRepository.placeOrder's doc comment.
class SparkSentScreen extends StatefulWidget {
  const SparkSentScreen({super.key, required this.orderId});
  final String orderId;

  @override
  State<SparkSentScreen> createState() => _SparkSentScreenState();
}

class _SparkSentScreenState extends State<SparkSentScreen> {
  final _repository = SparksRepository();
  SparkOrder? _order;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final order = await _repository.orderDetails(widget.orderId);
      if (mounted) setState(() => _order = order);
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = _order;
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
            : Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin, vertical: AppDimens.space4),
                child: Column(
                  children: [
                    Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppColors.lime, width: 2)),
                      alignment: Alignment.center,
                      child: const Icon(Icons.check, color: AppColors.lime, size: 40),
                    ),
                    const SizedBox(height: AppDimens.space4),
                    Text('Order placed!', style: AppTextStyles.displaySmall(), textAlign: TextAlign.center),
                    const SizedBox(height: AppDimens.space1),
                    Text('The vendor will confirm shortly', style: AppTextStyles.secondary(), textAlign: TextAlign.center),
                    const SizedBox(height: AppDimens.space5),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AppDimens.space4),
                      decoration: BoxDecoration(
                        color: AppColors.cardFillDark,
                        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                        border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _Row(label: 'Order ID', value: widget.orderId),
                          const SizedBox(height: AppDimens.space2),
                          _Row(label: 'Spark', value: order?.sparkTitle ?? '—'),
                          const SizedBox(height: AppDimens.space2),
                          _Row(label: 'Amount', value: order?.amountLabel ?? '—'),
                          const SizedBox(height: AppDimens.space2),
                          _Row(label: 'Expected', value: order?.scheduledFor ?? 'You\'ll get an update soon'),
                        ],
                      ),
                    ),
                    const Spacer(),
                    PrimaryButton(label: 'View my orders', onPressed: () => context.go('/community/sparks/orders')),
                    const SizedBox(height: AppDimens.space3),
                    SecondaryButton(label: 'Back to Sparks', onPressed: () => context.go('/community/sparks')),
                  ],
                ),
              ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: AppTextStyles.secondary()),
        Flexible(child: Text(value, style: AppTextStyles.bodyBold(), textAlign: TextAlign.right)),
      ],
    );
  }
}
