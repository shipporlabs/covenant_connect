import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/spark.dart';
import '../../repositories/sparks_repository.dart';
import '../../services/backend_error.dart';
import '../../services/public_api_client.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/screen_kit.dart';
import 'spark_orders_screen.dart' show SparkStatusPill;
import 'sparks_screen.dart' show SparkPicture;

/// One Spark order — v4.0 §7–§8: status, five-step progress, details,
/// the delivery block, refund, problem report, timeline, receipt, and
/// the buyer's Cancel / Report buttons (only when `actions` says so).
class SparkOrderScreen extends StatefulWidget {
  const SparkOrderScreen({super.key, required this.orderId});
  final String orderId;

  @override
  State<SparkOrderScreen> createState() => _SparkOrderScreenState();
}

class _SparkOrderScreenState extends State<SparkOrderScreen> {
  final _repository = SparksRepository();
  SparkOrderDetail? _detail;
  String? _error;
  String? _opening;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await _repository.order(widget.orderId);
      if (mounted) {
        setState(() {
          _detail = d;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = BackendError.messageFor(error));
    }
  }

  void _say(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  /// §7.2 — ask for a fresh link each tap and open it straight away.
  Future<void> _openItem(SparkDeliveryItem item) async {
    setState(() => _opening = item.id);
    try {
      final url = await _repository.openDelivery(item.id);
      final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!ok) _say("Couldn't open that. Please try again.");
    } catch (error) {
      if (!mounted) return;
      _say(error is PublicApiException ? (error.message ?? 'That delivery is not available.') : BackendError.messageFor(error));
      if (error is PublicApiException && error.statusCode == 409) _load();
    } finally {
      if (mounted) setState(() => _opening = null);
    }
  }

  Future<void> _openReceipt() async {
    // pdf_url lasts an hour — reload for a fresh one first.
    await _load();
    final url = _detail?.receipt?.pdfUrl;
    if (url == null) return;
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  Future<void> _cancel() async {
    final controller = TextEditingController();
    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: AppColors.ink,
      shape: const RoundedRectangleBorder(),
      builder: (sheet) => _SheetFrame(
        title: 'Request cancellation',
        helper: 'Tell us why so we can settle any refund with the vendor.',
        child: _ReasonForm(
          controller: controller,
          maxLength: 500,
          hint: 'My plans changed.',
          button: 'Request cancellation',
          onSubmit: (text) => Navigator.of(sheet).pop(text),
        ),
      ),
    );
    if (reason == null || reason.trim().isEmpty || !mounted) return;
    try {
      final d = await _repository.cancel(widget.orderId, reason.trim());
      if (!mounted) return;
      setState(() => _detail = d);
      _say('Cancellation requested — our team will review it.');
    } catch (error) {
      if (!mounted) return;
      _say(BackendError.messageFor(error));
      _load();
    }
  }

  Future<void> _report() async {
    final d = _detail;
    if (d == null) return;
    final result = await showModalBottomSheet<_ReportInput>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: AppColors.ink,
      shape: const RoundedRectangleBorder(),
      builder: (_) => _ReportSheet(reasons: d.reportReasons),
    );
    if (result == null || !mounted) return;
    _say('Sending your report…');
    try {
      final updated = await _repository.report(
        widget.orderId,
        reason: result.reason,
        detail: result.detail,
        evidence: result.files,
      );
      if (!mounted) return;
      setState(() => _detail = updated);
      _say("Dispute submitted. We'll be in touch.");
    } catch (error) {
      if (!mounted) return;
      _say(BackendError.messageFor(error));
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _detail;
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Column(
          children: [
            TitleBar(
              title: 'Your Spark',
              onBack: () => context.canPop() ? context.pop() : context.go('/community/sparks/orders'),
            ),
            Expanded(
              child: d == null
                  ? Center(
                      child: _error == null
                          ? const CircularProgressIndicator(color: AppColors.lime)
                          : TextButton(onPressed: _load, child: Text(_error!, style: AppTextStyles.secondary(color: AppColors.lime))),
                    )
                  : RefreshIndicator(color: AppColors.lime, onRefresh: _load, child: _body(d)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(SparkOrderDetail d) {
    final o = d.order;
    final refund = o.isBuyer ? o.refundLine : null;
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space2, AppDimens.pageMargin, AppDimens.space8),
      children: [
        Row(
          children: [
            SizedBox(width: 72, height: 72, child: SparkPicture(imageUrl: o.productImageUrl, emoji: o.productEmoji, emojiSize: 32)),
            const SizedBox(width: AppDimens.space3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(o.productTitle, style: AppTextStyles.displayMedium()),
                  const SizedBox(height: 2),
                  Text([o.subtitle, if (o.vendorName != null) o.vendorName!].join(' · '), style: AppTextStyles.secondary()),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppDimens.space3),
        Align(
          alignment: Alignment.centerLeft,
          child: SparkStatusPill(label: o.awaitingPayment ? 'Awaiting payment' : o.statusLabel, status: o.status),
        ),
        if (!o.awaitingPayment && !o.ended && o.steps.isNotEmpty) ...[
          const SizedBox(height: AppDimens.space4),
          _Progress(steps: o.steps),
        ],
        if (o.needsReview) ...[
          const SizedBox(height: AppDimens.space3),
          const TintNote('This order is with our team for review.'),
        ],
        if (o.status == 'reschedule_requested' && o.rescheduleDate != null) ...[
          const SizedBox(height: AppDimens.space3),
          TintNote(
            'The vendor has proposed ${sparkDateOnly(o.rescheduleDate!)}.${o.rescheduleNote == null ? '' : '\n${o.rescheduleNote}'}',
          ),
        ],
        if (refund != null) ...[
          const SizedBox(height: AppDimens.space3),
          TintNote(refund),
        ],
        if (o.staffNote != null) ...[
          const SizedBox(height: AppDimens.space3),
          TintNote(o.staffNote!),
        ],
        if (d.dispute != null) ...[
          const SizedBox(height: AppDimens.space3),
          TintNote(
            [d.dispute!.summary, if (d.dispute!.resolutionNote != null) d.dispute!.resolutionNote!].join('\n'),
          ),
        ],
        const SizedBox(height: AppDimens.space5),
        _delivery(d),
        const SizedBox(height: AppDimens.space5),
        const SectionLabel('Details', divider: true),
        _kv('Type', o.typeLabel),
        _kv('Price', o.isBuyer ? o.priceLabel : null),
        _kv('Date', o.scheduledFor == null ? null : sparkDateOnly(o.scheduledFor!)),
        _kv('Address or timing', o.isBuyer ? o.deliveryDetails : null),
        _kv('Note', o.note),
        _kv('Ordered', o.createdAt == null ? null : sparkTime(o.createdAt!)),
        _kv('Reference', o.isBuyer ? o.reference : null),
        if (o.isBuyer && d.receipt != null) ...[
          const SizedBox(height: AppDimens.space4),
          BigSecondaryButton(
            label: 'Receipt ${d.receipt!.invoiceNumber ?? ''}'.trim(),
            onPressed: d.receipt!.pdfUrl == null ? null : _openReceipt,
          ),
        ],
        if (d.timeline.isNotEmpty) ...[
          const SizedBox(height: AppDimens.space6),
          const SectionLabel('Timeline', divider: true),
          for (final t in d.timeline)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 5),
                    child: Icon(Icons.circle, size: 8, color: AppColors.lime),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t.label, style: AppTextStyles.body()),
                        if (t.at != null) Text(sparkTime(t.at!), style: AppTextStyles.secondary()),
                        if (t.note != null) Text(t.note!, style: AppTextStyles.secondary(color: AppColors.cream.withOpacity(0.8))),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
        if (o.isBuyer && (o.canCancel || o.canReport)) ...[
          const SizedBox(height: AppDimens.space6),
          if (o.canReport) BigSecondaryButton(label: 'Report a problem', onPressed: _report),
          if (o.canReport && o.canCancel) const SizedBox(height: AppDimens.space3),
          if (o.canCancel) BigSecondaryButton(label: 'Ask to cancel', onPressed: _cancel),
        ],
      ],
    );
  }

  Widget _kv(String label, String? value) {
    if (value == null || value.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.cream.withOpacity(0.1)))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 130, child: Text(label, style: AppTextStyles.secondary())),
          Expanded(child: Text(value, style: AppTextStyles.body())),
        ],
      ),
    );
  }

  Widget _delivery(SparkOrderDetail d) {
    switch (d.deliveryState) {
      case 'preparing':
        return const TintNote("The vendor is preparing your delivery. We'll email you the moment it's ready.");
      case 'ready':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionLabel('Your delivery', divider: true),
            const SizedBox(height: AppDimens.space3),
            for (final item in d.deliveryItems) ...[
              if (item.opens == null) ...[
                Text(item.label, style: AppTextStyles.heading()),
                if (item.note != null) ...[
                  const SizedBox(height: 4),
                  Text(item.note!, style: AppTextStyles.body(color: AppColors.cream.withOpacity(0.85))),
                ],
              ] else ...[
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _opening != null ? null : () => _openItem(item),
                    icon: _opening == item.id
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.lime))
                        : Icon(item.opens == 'file' ? Icons.download_outlined : Icons.open_in_new, color: AppColors.lime),
                    label: Text(item.label, style: AppTextStyles.bodyBold()),
                    style: OutlinedButton.styleFrom(
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                      side: BorderSide(color: kTintBorder),
                      shape: const RoundedRectangleBorder(),
                    ),
                  ),
                ),
                if (item.note != null) ...[
                  const SizedBox(height: 4),
                  Text(item.note!, style: AppTextStyles.secondary()),
                ],
              ],
              const SizedBox(height: AppDimens.space3),
            ],
          ],
        );
      default:
        return const SizedBox.shrink();
    }
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.steps});
  final List<SparkStep> steps;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (var i = 0; i < steps.length; i++) ...[
              Expanded(
                child: Container(height: 5, color: steps[i].done ? AppColors.lime : AppColors.cream.withOpacity(0.12)),
              ),
              if (i < steps.length - 1) const SizedBox(width: 4),
            ],
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final s in steps)
              Expanded(
                child: Text(
                  s.label,
                  style: AppTextStyles.secondary(color: s.current ? AppColors.lime : AppColors.muted).copyWith(fontSize: 10.5),
                  maxLines: 2,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _SheetFrame extends StatelessWidget {
  const _SheetFrame({required this.title, required this.helper, required this.child});
  final String title;
  final String helper;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppDimens.pageMargin,
          AppDimens.space5,
          AppDimens.pageMargin,
          AppDimens.space4 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppTextStyles.displayMedium()),
              const SizedBox(height: 4),
              Text(helper, style: AppTextStyles.secondary()),
              const SizedBox(height: AppDimens.space4),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class _ReasonForm extends StatefulWidget {
  const _ReasonForm({required this.controller, required this.maxLength, required this.hint, required this.button, required this.onSubmit});
  final TextEditingController controller;
  final int maxLength;
  final String hint;
  final String button;
  final ValueChanged<String> onSubmit;

  @override
  State<_ReasonForm> createState() => _ReasonFormState();
}

class _ReasonFormState extends State<_ReasonForm> {
  String? _error;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        BoxedField(
          label: 'Reason',
          controller: widget.controller,
          hint: widget.hint,
          minLines: 3,
          maxLines: 6,
          maxLength: widget.maxLength,
          errorText: _error,
        ),
        const SizedBox(height: AppDimens.space4),
        BigPrimaryButton(
          label: widget.button,
          onPressed: () {
            if (widget.controller.text.trim().isEmpty) {
              setState(() => _error = 'Please tell us why.');
              return;
            }
            widget.onSubmit(widget.controller.text);
          },
        ),
      ],
    );
  }
}

class _ReportInput {
  const _ReportInput(this.reason, this.detail, this.files);
  final String reason;
  final String detail;
  final List<({Uint8List bytes, String name, String contentType})> files;
}

/// §8.2 — a reason from `report_reasons`, optional detail (1,500) and up
/// to 5 photos of 5 MB.
class _ReportSheet extends StatefulWidget {
  const _ReportSheet({required this.reasons});
  final List<String> reasons;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  final _detail = TextEditingController();
  String? _reason;
  final List<({Uint8List bytes, String name, String contentType})> _files = [];
  String? _error;

  List<String> get _reasons => widget.reasons.isEmpty
      ? const ['Never delivered', 'Delivered late', 'Wrong item or experience', 'Damaged or poor quality', 'Vendor unresponsive', 'Other']
      : widget.reasons;

  @override
  void dispose() {
    _detail.dispose();
    super.dispose();
  }

  Future<void> _addPhotos() async {
    try {
      final picked = await ImagePicker().pickMultiImage(maxWidth: 2000, maxHeight: 2000, imageQuality: 80);
      for (final x in picked) {
        if (_files.length >= 5) break;
        final bytes = await x.readAsBytes();
        if (bytes.length > 5 * 1024 * 1024) {
          setState(() => _error = '${x.name} is over 5 MB.');
          continue;
        }
        final ext = x.name.toLowerCase().split('.').last;
        _files.add((bytes: bytes, name: x.name, contentType: ext == 'png' ? 'image/png' : (ext == 'webp' ? 'image/webp' : 'image/jpeg')));
      }
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => _error = "Couldn't open your photos.");
    }
  }

  @override
  Widget build(BuildContext context) {
    return _SheetFrame(
      title: 'Report a problem',
      helper: 'Tell us what went wrong. Our team will look into it with the vendor.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final r in _reasons) SquareChip(label: r, selected: _reason == r, onTap: () => setState(() => _reason = r)),
            ],
          ),
          const SizedBox(height: AppDimens.space4),
          BoxedField(
            label: 'What happened? (optional)',
            controller: _detail,
            hint: 'It arrived two days after the date I chose.',
            minLines: 3,
            maxLines: 6,
            maxLength: 1500,
          ),
          const SizedBox(height: AppDimens.space3),
          Row(
            children: [
              TextButton.icon(
                onPressed: _files.length >= 5 ? null : _addPhotos,
                icon: const Icon(Icons.add_photo_alternate_outlined, color: AppColors.lime),
                label: Text('Add photos (${_files.length}/5)', style: AppTextStyles.body(color: AppColors.lime)),
              ),
              if (_files.isNotEmpty)
                TextButton(
                  onPressed: () => setState(_files.clear),
                  child: Text('Clear', style: AppTextStyles.secondary()),
                ),
            ],
          ),
          if (_error != null) Text(_error!, style: AppTextStyles.secondary(color: AppColors.alert)),
          const SizedBox(height: AppDimens.space3),
          BigPrimaryButton(
            label: 'Submit report',
            onPressed: () {
              if (_reason == null) {
                setState(() => _error = 'Please choose what went wrong.');
                return;
              }
              Navigator.of(context).pop(_ReportInput(_reason!, _detail.text.trim(), List.of(_files)));
            },
          ),
        ],
      ),
    );
  }
}
