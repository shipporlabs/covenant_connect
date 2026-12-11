import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import '../../models/spark.dart';
import '../../repositories/sparks_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/screen_kit.dart';
import 'sparks_screen.dart' show SparkPicture;

/// One Spark — v4.0 §2 `GET /sparks?id=` (fresh price every time).
class SparkDetailScreen extends StatefulWidget {
  const SparkDetailScreen({super.key, required this.sparkId, this.initial});

  final String sparkId;

  /// The card's product, shown while the fresh copy loads.
  final SparkProduct? initial;

  @override
  State<SparkDetailScreen> createState() => _SparkDetailScreenState();
}

class _SparkDetailScreenState extends State<SparkDetailScreen> {
  final _repository = SparksRepository();
  SparkProduct? _product;
  List<SparkRecipient> _recipients = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _product = widget.initial;
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await _repository.product(widget.sparkId);
      if (mounted) {
        setState(() {
          _product = r.product;
          _recipients = r.recipients;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = BackendError.messageFor(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _product;
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Column(
          children: [
            TitleBar(title: p?.typeLabel ?? 'Spark', onBack: () => context.pop()),
            Expanded(
              child: p == null
                  ? Center(
                      child: _loading
                          ? const CircularProgressIndicator(color: AppColors.lime)
                          : Text(_error ?? 'That Spark is no longer available.', style: AppTextStyles.secondary()),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, 0, AppDimens.pageMargin, AppDimens.space8),
                      children: [
                        AspectRatio(aspectRatio: 4 / 3, child: SparkPicture(imageUrl: p.imageUrl, emoji: p.emoji, emojiSize: 72)),
                        const SizedBox(height: AppDimens.space4),
                        Text(p.title, style: AppTextStyles.displayLarge()),
                        if (p.vendorName != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            [p.vendorName!, if (p.vendorPlace != null) p.vendorPlace!].join(' · '),
                            style: AppTextStyles.body(color: AppColors.muted),
                          ),
                        ],
                        const SizedBox(height: AppDimens.space3),
                        Wrap(
                          spacing: 12,
                          runSpacing: 6,
                          children: [
                            for (final c in p.currencies)
                              Text(formatSparkMoney(p.prices[c]!, c), style: AppTextStyles.heading(color: AppColors.lime)),
                          ],
                        ),
                        if (p.readyLabel != null) ...[
                          const SizedBox(height: 4),
                          Text(p.readyLabel!, style: AppTextStyles.secondary()),
                        ],
                        if (p.description != null) ...[
                          const SizedBox(height: AppDimens.space4),
                          Text(p.description!, style: AppTextStyles.body().copyWith(height: 1.55)),
                        ],
                        if (p.deliveryNote != null) ...[
                          const SizedBox(height: AppDimens.space4),
                          TintNote(p.deliveryNote!),
                        ],
                        if (_error != null) ...[
                          const SizedBox(height: AppDimens.space3),
                          Text(_error!, style: AppTextStyles.body(color: AppColors.alert)),
                        ],
                        const SizedBox(height: AppDimens.space6),
                        BigPrimaryButton(
                          label: 'Send or keep this Spark',
                          onPressed: _loading || p.currencies.isEmpty || _error != null
                              ? null
                              : () => context.push('/community/sparks/${p.id}/send', extra: (p, _recipients)),
                        ),
                        if (p.shareUrl != null) ...[
                          const SizedBox(height: AppDimens.space3),
                          BigSecondaryButton(
                            label: 'Share',
                            onPressed: () => Share.share('${p.title} — ${p.shareUrl}'),
                          ),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
