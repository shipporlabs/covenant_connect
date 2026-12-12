import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/spark.dart' show formatSparkMoney, sparkDay;
import '../../repositories/settings_repository.dart';
import '../../services/backend_error.dart';
import '../../services/public_api_client.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';

/// `settings/billing` (v3.2 mobile API guide) — "tier, subscription,
/// invoices (with 1-hour `pdf_url`)". This replaces the earlier
/// "Receipts and Invoices" row on Profile & Settings, which was a stub
/// dialog promising a future list because no backend endpoint existed.
///
/// `pdf_url` is confirmed to be a **1-hour** signed link — this screen
/// fetches it fresh on each download tap rather than caching it, since a
/// link opened later in the session could already be dead.
class ReceiptsScreen extends StatefulWidget {
  const ReceiptsScreen({super.key});

  @override
  State<ReceiptsScreen> createState() => _ReceiptsScreenState();
}

class _ReceiptsScreenState extends State<ReceiptsScreen> {
  final _repository = SettingsRepository();
  final _api = PublicApiClient();
  List<Map<String, dynamic>> _invoices = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// v4.2 §9: `GET /invoices` (membership and Sparks together); falls
  /// back to the older `settings/billing` view.
  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      Map<String, dynamic> result;
      try {
        result = await _api.get('/api/public/mobile/invoices');
      } catch (_) {
        result = await _repository.fetchBilling();
      }
      final raw = result['invoices'];
      final list = raw is List ? raw : const [];
      if (mounted) {
        setState(() => _invoices = list.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList());
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// `pdf_url` lasts an hour and is null for a few seconds after payment:
  /// fetch the receipt again (`?id=`) just before opening it.
  Future<void> _openPdf(Map<String, dynamic> invoice) async {
    final id = invoice['id']?.toString();
    String? url = invoice['pdf_url'] as String?;
    if (id != null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Preparing your receipt…')));
      for (var i = 0; i < 5; i++) {
        try {
          final r = await _api.get('/api/public/mobile/invoices', query: {'id': id});
          final fresh = r['invoice'];
          url = fresh is Map ? fresh['pdf_url'] as String? : null;
          if (url != null) break;
        } catch (_) {
          break;
        }
        await Future<void>.delayed(const Duration(seconds: 3));
      }
      if (mounted) ScaffoldMessenger.of(context).hideCurrentSnackBar();
    }
    if (url == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Your receipt is still being prepared. Please try again in a moment.')),
        );
      }
      return;
    }
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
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
                  IconButton(onPressed: () => context.pop(), icon: const Icon(Icons.chevron_left, color: AppColors.cream)),
                  Expanded(child: Text('RECEIPTS', style: AppTextStyles.heading(), textAlign: TextAlign.center)),
                  const SizedBox(width: 44),
                ],
              ),
              const SizedBox(height: AppDimens.space3),
              Text('Every payment on your account.', style: AppTextStyles.secondary()),
              const SizedBox(height: AppDimens.space4),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
                    : _invoices.isEmpty
                        ? Center(child: Text('No payments yet.', style: AppTextStyles.secondary()))
                        : ListView.separated(
                            itemCount: _invoices.length,
                            separatorBuilder: (_, __) => const SizedBox(height: AppDimens.space3),
                            itemBuilder: (context, i) {
                              final invoice = _invoices[i];
                              final reference = (invoice['invoice_number'] ?? invoice['reference'] ?? invoice['id'] ?? '').toString();
                              final label = (invoice['label'] ?? invoice['description'] ?? 'Payment').toString();
                              final minor = invoice['amount_minor'];
                              final currency = (invoice['currency'] ?? 'NGN').toString();
                              final amount = minor is num
                                  ? formatSparkMoney(minor.toInt(), currency)
                                  : (invoice['amount_label'] ?? invoice['amount'] ?? '').toString();
                              final issued = DateTime.tryParse((invoice['issued_at'] ?? invoice['paid_at'] ?? invoice['created_at'] ?? '').toString());
                              final date = issued == null ? '' : sparkDay(issued);
                              final status = (invoice['status'] ?? '').toString();
                              // v4.0 §9: a Sparks receipt opens its order.
                              final sparkOrderId = invoice['kind'] == 'spark' ? invoice['spark_order_id']?.toString() : null;
                              return GestureDetector(
                                onTap: sparkOrderId == null ? null : () => context.push('/community/sparks/orders/$sparkOrderId'),
                                child: Container(
                                padding: const EdgeInsets.all(AppDimens.space3),
                                decoration: BoxDecoration(
                                  color: AppColors.cardFillDark,
                                  borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                                  border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          if (reference.isNotEmpty)
                                            Text(reference, style: AppTextStyles.secondary(color: AppColors.muted)),
                                          const SizedBox(height: 2),
                                          Text(label, style: AppTextStyles.bodyBold()),
                                          const SizedBox(height: 2),
                                          if (date.isNotEmpty) Text(date, style: AppTextStyles.secondary()),
                                        ],
                                      ),
                                    ),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        GestureDetector(
                                          onTap: () => _openPdf(invoice),
                                          child: Text('Download PDF', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                                        ),
                                        const SizedBox(height: 4),
                                        if (amount.isNotEmpty) Text(amount, style: AppTextStyles.bodyBold()),
                                        if (status.isNotEmpty) Text(status, style: AppTextStyles.secondary()),
                                        if (sparkOrderId != null) Text('View order', style: AppTextStyles.secondary(color: AppColors.lime)),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              );
                            },
                          ),
              ),
              const SizedBox(height: AppDimens.space3),
              Center(child: Text('Receipts are also emailed to you.', style: AppTextStyles.secondary())),
              const SizedBox(height: AppDimens.space4),
            ],
          ),
        ),
      ),
    );
  }
}
