import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../config/app_config.dart';
import '../../models/spark.dart';
import '../../repositories/sparks_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_card.dart';
import '../../widgets/remote_image.dart';
import '../../widgets/screen_header.dart';

/// `spark_type` has no fixed enum in the real schema (free text,
/// default `'gift'`) — these are the values seen in the guide's example
/// rows plus reasonable guesses, not a confirmed list.
const _categories = ['All', 'Gift', 'Counselling', 'Photography'];

/// Matches the "Sparks" marketplace design: search, category pills, a
/// 2-column grid of purchasable gifts/services, and a "Your orders"
/// summary card. Reached from the Community hub's "Sparks" tile
/// (/community/sparks), replacing the earlier ComingSoonScreen there.
class SparksScreen extends StatefulWidget {
  const SparksScreen({super.key});

  @override
  State<SparksScreen> createState() => _SparksScreenState();
}

class _SparksScreenState extends State<SparksScreen> {
  final _repository = SparksRepository();
  String _category = 'All';
  String _query = '';
  List<Spark> _sparks = [];
  int _orderCount = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final sparks = await _repository.fetchAll(category: _category);
      final orders = await _repository.myOrders();
      if (mounted) {
        setState(() {
          _sparks = sparks;
          _orderCount = orders.length;
        });
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _selectCategory(String category) async {
    setState(() => _category = category);
    await _load();
  }

  List<Spark> get _visible {
    if (_query.isEmpty) return _sparks;
    final q = _query.toLowerCase();
    return _sparks.where((s) => s.title.toLowerCase().contains(q)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final sparks = _visible;
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppDimens.space3),
              const ScreenHeader(title: 'Sparks', subtitle: 'Send a gift or a service, with love'),
              const SizedBox(height: AppDimens.space4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3),
                decoration: BoxDecoration(
                  color: AppColors.cardFillDark,
                  borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                  border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.search, size: 18, color: AppColors.muted),
                    const SizedBox(width: AppDimens.space2),
                    Expanded(
                      child: TextField(
                        style: AppTextStyles.body(),
                        onChanged: (v) => setState(() => _query = v),
                        decoration: InputDecoration(
                          hintText: 'Search gifts and services',
                          hintStyle: AppTextStyles.secondary(),
                          border: InputBorder.none,
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppDimens.space3),
              InkWell(
                onTap: () => context.push('/community/sparks/orders'),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppDimens.space3),
                  decoration: BoxDecoration(
                    color: AppColors.cardFillActive,
                    borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                    border: Border.all(color: AppColors.lime.withOpacity(0.4), width: AppDimens.borderWidth),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.receipt_long_outlined, color: AppColors.lime, size: 20),
                      const SizedBox(width: AppDimens.space3),
                      Expanded(child: Text('Your orders', style: AppTextStyles.bodyBold())),
                      Text('$_orderCount', style: AppTextStyles.label(color: AppColors.lime)),
                      const SizedBox(width: 4),
                      const Icon(Icons.chevron_right, color: AppColors.lime, size: 18),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppDimens.space3),
              SizedBox(
                height: 34,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _categories.length,
                  separatorBuilder: (_, __) => const SizedBox(width: AppDimens.space2),
                  itemBuilder: (context, i) {
                    final c = _categories[i];
                    return GestureDetector(
                      onTap: () => _selectCategory(c),
                      child: AppPill(label: c, filled: c == _category),
                    );
                  },
                ),
              ),
              const SizedBox(height: AppDimens.space4),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
                    : sparks.isEmpty
                        ? Center(child: Text('Nothing here yet.', style: AppTextStyles.secondary()))
                        : RefreshIndicator(
                            onRefresh: _load,
                            color: AppColors.lime,
                            child: GridView.builder(
                              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                mainAxisSpacing: AppDimens.space3,
                                crossAxisSpacing: AppDimens.space3,
                                childAspectRatio: 0.74,
                              ),
                              itemCount: sparks.length,
                              itemBuilder: (context, i) {
                                final spark = sparks[i];
                                return AppCard(
                                  padding: EdgeInsets.zero,
                                  onTap: () => context.push('/community/sparks/${spark.id}'),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      ClipRRect(
                                        borderRadius: const BorderRadius.vertical(top: Radius.circular(AppDimens.radiusCard)),
                                        child: SizedBox(
                                          height: 100,
                                          width: double.infinity,
                                          child: RemoteImage(url: spark.imageUrl, bucket: AppConfig.bucketSparkImages, seed: i),
                                        ),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.all(AppDimens.space3),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(spark.title, style: AppTextStyles.bodyBold().copyWith(fontSize: 13), maxLines: 2, overflow: TextOverflow.ellipsis),
                                            const SizedBox(height: 4),
                                            Text(spark.priceLabel, style: AppTextStyles.label(color: AppColors.lime)),
                                          ],
                                        ),
                                      ),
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
