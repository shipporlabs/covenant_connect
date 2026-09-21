import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../config/app_config.dart';
import '../../models/spark.dart';
import '../../repositories/sparks_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/member_avatar.dart';

/// A single Spark's detail page: image, vendor row, description,
/// price/delivery/ready-in info, and "Send this Spark". Reached at
/// /community/sparks/:id.
class SparkDetailScreen extends StatefulWidget {
  const SparkDetailScreen({super.key, required this.sparkId});
  final String sparkId;

  @override
  State<SparkDetailScreen> createState() => _SparkDetailScreenState();
}

class _SparkDetailScreenState extends State<SparkDetailScreen> {
  final _repository = SparksRepository();
  Spark? _spark;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final spark = await _repository.sparkDetails(widget.sparkId);
      if (mounted) setState(() => _spark = spark);
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final spark = _spark;
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
            : spark == null
                ? Center(child: Text('Not found.', style: AppTextStyles.secondary()))
                : Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: AppDimens.space2, vertical: AppDimens.space2),
                        child: Row(
                          children: [
                            IconButton(onPressed: () => context.pop(), icon: const Icon(Icons.chevron_left, color: AppColors.cream)),
                            const Spacer(),
                            IconButton(onPressed: () {}, icon: const Icon(Icons.favorite_border, color: AppColors.cream)),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                              child: SizedBox(
                                height: 190,
                                width: double.infinity,
                                child: MemberAvatar(storagePath: spark.coverStoragePath, bucket: AppConfig.bucketEventMedia),
                              ),
                            ),
                            const SizedBox(height: AppDimens.space4),
                            Text(spark.category.toUpperCase(), style: AppTextStyles.label(color: AppColors.lime)),
                            const SizedBox(height: 4),
                            Text(spark.title, style: AppTextStyles.displaySmall().copyWith(fontSize: 20)),
                            const SizedBox(height: AppDimens.space2),
                            Text(spark.priceLabel, style: AppTextStyles.bodyBold().copyWith(color: AppColors.lime, fontSize: 18)),
                            const SizedBox(height: AppDimens.space4),
                            if ((spark.description ?? '').isNotEmpty) ...[
                              Text(spark.description!, style: AppTextStyles.body()),
                              const SizedBox(height: AppDimens.space4),
                            ],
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
                                  _InfoRow(icon: Icons.payments_outlined, label: 'Price', value: spark.priceLabel),
                                  const SizedBox(height: AppDimens.space2),
                                  _InfoRow(icon: Icons.local_shipping_outlined, label: 'Delivery', value: spark.deliveryLabel ?? 'Digital / in-app'),
                                  const SizedBox(height: AppDimens.space2),
                                  _InfoRow(icon: Icons.schedule, label: 'Ready in', value: spark.readyInLabel ?? '1-2 days'),
                                ],
                              ),
                            ),
                            const SizedBox(height: AppDimens.space4),
                            if ((spark.vendorName ?? '').isNotEmpty)
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(AppDimens.space3),
                                decoration: BoxDecoration(
                                  color: AppColors.cardFillDark,
                                  borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                                  border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                                ),
                                child: Row(
                                  children: [
                                    const SizedBox(width: 40, height: 40, child: MemberAvatar(storagePath: null, borderRadius: 20)),
                                    const SizedBox(width: AppDimens.space3),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('Vendor', style: AppTextStyles.secondary()),
                                          Text(spark.vendorName!, style: AppTextStyles.bodyBold()),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            const SizedBox(height: AppDimens.space5),
                            PrimaryButton(label: 'Send this Spark', onPressed: () => context.push('/community/sparks/${spark.id}/send')),
                            const SizedBox(height: AppDimens.space3),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                TextButton(onPressed: () {}, child: Text('Share', style: AppTextStyles.secondary())),
                                Text('  ·  ', style: AppTextStyles.secondary()),
                                TextButton(onPressed: () {}, child: Text('Save for later', style: AppTextStyles.secondary())),
                              ],
                            ),
                            const SizedBox(height: AppDimens.space4),
                          ],
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: AppColors.lime),
        const SizedBox(width: AppDimens.space2),
        Expanded(child: Text(label, style: AppTextStyles.secondary())),
        Text(value, style: AppTextStyles.bodyBold().copyWith(fontSize: 13)),
      ],
    );
  }
}
