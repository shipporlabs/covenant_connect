import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../models/spark.dart';
import '../../repositories/sparks_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/screen_kit.dart';
import '../../widgets/top_up_sheet.dart' show CurrencySwitch;

/// Covenant Sparks shop — mobile API v4.0 §2. "All Sparks" then the six
/// categories (empty ones greyed), product cards in shop order, prices in
/// the member's currency (Naira by default). Reloads every time it opens.
class SparksScreen extends StatefulWidget {
  const SparksScreen({super.key});

  @override
  State<SparksScreen> createState() => _SparksScreenState();
}

class _SparksScreenState extends State<SparksScreen> {
  final _repository = SparksRepository();
  SparkShop? _shop;
  String _category = 'all';
  String _currency = 'NGN';
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _shop == null;
      _error = null;
    });
    try {
      final shop = await _repository.shop();
      if (mounted) setState(() => _shop = shop);
    } catch (error) {
      if (mounted) setState(() => _error = BackendError.messageFor(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(String path, {Object? extra}) async {
    await context.push(path, extra: extra);
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final shop = _shop;
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Column(
          children: [
            TitleBar(title: 'Covenant Sparks', onBack: () => context.pop()),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
                  : shop == null
                      ? Center(
                          child: TextButton(
                            onPressed: _load,
                            child: Text(_error ?? "Couldn't load Sparks. Tap to retry.",
                                style: AppTextStyles.secondary(color: AppColors.lime), textAlign: TextAlign.center),
                          ),
                        )
                      : RefreshIndicator(color: AppColors.lime, onRefresh: _load, child: _body(shop)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(SparkShop shop) {
    final products = _category == 'all' ? shop.products : shop.products.where((p) => p.type == _category).toList();
    final matches = shop.categories.where((c) => c.id == _category);
    final category = matches.isEmpty ? null : matches.first;
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space2, AppDimens.pageMargin, AppDimens.space8),
      children: [
        Text('Gifts, dates and guidance you can send to a connection — or keep.', style: AppTextStyles.body(color: AppColors.muted)),
        const SizedBox(height: AppDimens.space4),
        GestureDetector(
          onTap: () => _open('/community/sparks/orders'),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(color: kFieldFill, border: Border.all(color: AppColors.cream.withOpacity(0.15))),
            child: Row(
              children: [
                const Icon(Icons.receipt_long_outlined, color: AppColors.lime),
                const SizedBox(width: 12),
                Expanded(child: Text('My Sparks — sent and received', style: AppTextStyles.bodyBold())),
                const Icon(Icons.chevron_right, color: AppColors.muted),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppDimens.space4),
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: SquareChip(label: 'All Sparks', selected: _category == 'all', onTap: () => setState(() => _category = 'all')),
              ),
              for (final c in shop.categories)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Opacity(
                    opacity: c.count == 0 ? 0.4 : 1,
                    child: SquareChip(
                      label: '${c.emoji == null ? '' : '${c.emoji} '}${c.label}',
                      selected: _category == c.id,
                      onTap: () {
                        if (c.count > 0) setState(() => _category = c.id);
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppDimens.space3),
        CurrencySwitch(value: _currency, onChanged: (c) => setState(() => _currency = c)),
        if (category?.blurb != null) ...[
          const SizedBox(height: AppDimens.space3),
          Text(category!.blurb!, style: AppTextStyles.secondary()),
        ],
        const SizedBox(height: AppDimens.space4),
        if (shop.products.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppDimens.space8),
            child: Text(
              'No Sparks live yet — our vendor partners are being onboarded. Check back shortly.',
              style: AppTextStyles.body(color: AppColors.muted),
              textAlign: TextAlign.center,
            ),
          )
        else if (products.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppDimens.space8),
            child: Text('Nothing in this category yet.', style: AppTextStyles.secondary(), textAlign: TextAlign.center),
          )
        else
          for (final p in products) ...[
            SparkProductCard(product: p, currency: _currency, onTap: () => _open('/community/sparks/${p.id}', extra: p)),
            const SizedBox(height: AppDimens.space3),
          ],
      ],
    );
  }
}

/// Picture (or emoji tile), title, vendor, ready line and price.
class SparkProductCard extends StatelessWidget {
  const SparkProductCard({super.key, required this.product, required this.currency, required this.onTap});
  final SparkProduct product;
  final String currency;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = product;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(color: kFieldFill, border: Border.all(color: AppColors.cream.withOpacity(0.15))),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 112, height: 120, child: SparkPicture(imageUrl: p.imageUrl, emoji: p.emoji)),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.typeLabel.toUpperCase(), style: AppTextStyles.label(color: AppColors.lime).copyWith(fontSize: 10)),
                    const SizedBox(height: 4),
                    Text(p.title, style: AppTextStyles.heading(), maxLines: 2, overflow: TextOverflow.ellipsis),
                    if (p.vendorName != null) ...[
                      const SizedBox(height: 2),
                      Text(p.vendorName!, style: AppTextStyles.secondary(), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(p.readyLabel ?? '', style: AppTextStyles.secondary(), maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                        Text(p.priceLabel(currency), style: AppTextStyles.bodyBold(color: AppColors.cream)),
                      ],
                    ),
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

/// The product picture, or its emoji on a plain tile when there's none.
class SparkPicture extends StatelessWidget {
  const SparkPicture({super.key, this.imageUrl, this.emoji, this.emojiSize = 40});
  final String? imageUrl;
  final String? emoji;
  final double emojiSize;

  @override
  Widget build(BuildContext context) {
    final tile = Container(
      color: kTintFill,
      alignment: Alignment.center,
      child: Text(emoji ?? '✨', style: TextStyle(fontSize: emojiSize)),
    );
    final url = imageUrl;
    if (url == null) return tile;
    return Image.network(url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => tile);
  }
}
