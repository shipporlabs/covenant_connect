import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../models/spark.dart';
import '../../repositories/sparks_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';

/// "Your orders" — the list behind the Sparks screen's order-count card
/// and SparkSentScreen's "View my orders" button. No screenshot was
/// supplied for this specific list, so it's a plain, consistent list
/// built from the same `spark_orders` read SparkSentScreen and the
/// marketplace summary card already use — not a separate assumption.
class SparkOrdersScreen extends StatefulWidget {
  const SparkOrdersScreen({super.key});

  @override
  State<SparkOrdersScreen> createState() => _SparkOrdersScreenState();
}

class _SparkOrdersScreenState extends State<SparkOrdersScreen> {
  final _repository = SparksRepository();
  List<SparkOrder> _orders = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final orders = await _repository.myOrders();
      if (mounted) setState(() => _orders = orders);
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppDimens.space3),
              Row(
                children: [
                  IconButton(
                      onPressed: () => context.pop(),
                      icon: const Icon(Icons.chevron_left,
                          color: AppColors.cream)),
                  Expanded(
                      child: Text('Your orders',
                          style: AppTextStyles.heading(),
                          textAlign: TextAlign.center)),
                  const SizedBox(width: 44),
                ],
              ),
              const SizedBox(height: AppDimens.space4),
              Expanded(
                child: _loading
                    ? const Center(
                        child: CircularProgressIndicator(color: AppColors.lime))
                    : _orders.isEmpty
                        ? Center(
                            child: Text('No orders yet.',
                                style: AppTextStyles.secondary()))
                        : RefreshIndicator(
                            onRefresh: _load,
                            color: AppColors.lime,
                            child: ListView.separated(
                              itemCount: _orders.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: AppDimens.space3),
                              itemBuilder: (context, i) {
                                final order = _orders[i];
                                return Container(
                                  padding:
                                      const EdgeInsets.all(AppDimens.space3),
                                  decoration: BoxDecoration(
                                    color: AppColors.cardFillDark,
                                    borderRadius: BorderRadius.circular(
                                        AppDimens.radiusCard),
                                    border: Border.all(
                                        color: AppColors.cardBorderDark,
                                        width: AppDimens.borderWidth),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                                order.sparkTitle ??
                                                    'Spark order',
                                                style:
                                                    AppTextStyles.bodyBold()),
                                            const SizedBox(height: 2),
                                            Text(order.status ?? 'Processing',
                                                style:
                                                    AppTextStyles.secondary()),
                                          ],
                                        ),
                                      ),
                                      if (order.amountMinor != null)
                                        Text(order.amountLabel,
                                            style: AppTextStyles.label(
                                                color: AppColors.lime)),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
