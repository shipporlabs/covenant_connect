import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../models/spark.dart';
import '../../repositories/sparks_repository.dart';
import '../../services/backend_error.dart';
import '../../services/in_app_payment.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/screen_kit.dart';
import '../../widgets/top_up_sheet.dart' show CurrencySwitch;

/// The buy form — v4.0 §3–§5, paid inside the app (v4.1). Who it's for,
/// a note, the date and address only when the product's `form` asks for
/// them, the currency, then "Pay ₦3,750".
class SendSparkScreen extends StatefulWidget {
  const SendSparkScreen({super.key, required this.sparkId, this.product, this.recipients});

  final String sparkId;
  final SparkProduct? product;
  final List<SparkRecipient>? recipients;

  @override
  State<SendSparkScreen> createState() => _SendSparkScreenState();
}

class _SendSparkScreenState extends State<SendSparkScreen> {
  final _repository = SparksRepository();
  final _note = TextEditingController();
  final _delivery = TextEditingController();

  SparkProduct? _product;
  List<SparkRecipient> _recipients = const [];
  String? _recipientId; // null = just for me
  DateTime? _date;
  String _currency = 'NGN';

  String? _dateError;
  String? _deliveryError;
  String? _recipientError;
  String? _formError;

  bool _starting = false;

  bool get _busy => _starting;

  @override
  void initState() {
    super.initState();
    _product = widget.product;
    _recipients = widget.recipients ?? const [];
    _pickCurrency();
    _reload();
  }

  void _pickCurrency() {
    final p = _product;
    if (p != null && !p.prices.containsKey(_currency) && p.currencies.isNotEmpty) _currency = p.currencies.first;
  }

  Future<void> _reload() async {
    try {
      final r = await _repository.product(widget.sparkId);
      if (!mounted) return;
      setState(() {
        _product = r.product;
        _recipients = r.recipients;
        if (_recipientId != null && !_recipients.any((x) => x.id == _recipientId)) _recipientId = null;
        _pickCurrency();
      });
    } catch (error) {
      if (mounted && _product == null) setState(() => _formError = BackendError.messageFor(error));
    }
  }

  @override
  void dispose() {
    _note.dispose();
    _delivery.dispose();
    super.dispose();
  }

  String? get _ymd {
    final d = _date;
    if (d == null) return null;
    return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  Future<void> _chooseDate() async {
    final today = watToday();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? today,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.dark(primary: AppColors.lime, onPrimary: AppColors.ink, surface: AppColors.ink),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        _date = picked;
        _dateError = null;
      });
    }
  }

  bool _validate(SparkProduct p) {
    final f = p.form;
    setState(() {
      _dateError = f.showsDate && f.requiresDate && _date == null
          ? (p.fulfilmentType == 'session' ? 'Please choose a preferred session date.' : 'Please choose a date.')
          : null;
      _deliveryError = f.showsDelivery && f.requiresDelivery && _delivery.text.trim().isEmpty
          ? 'Please add ${(f.deliveryLabel ?? 'the details').toLowerCase()}.'
          : null;
      _recipientError = null;
      _formError = null;
    });
    return _dateError == null && _deliveryError == null;
  }

  Future<void> _pay() async {
    final p = _product;
    if (p == null || _busy) return;
    FocusScope.of(context).unfocus();
    if (!_validate(p)) return;
    setState(() => _starting = true);
    try {
      final start = await _repository.checkout(
        productId: p.id,
        currency: _currency,
        recipientProfileId: _recipientId,
        note: _note.text.trim(),
        scheduledFor: p.form.showsDate ? _ymd : null,
        deliveryDetails: p.form.showsDelivery ? _delivery.text.trim() : null,
      );
      if (!mounted) return;
      setState(() => _starting = false);
      final orderId = start.order?['id']?.toString();
      final check = await payInApp(
        context,
        start: start,
        kind: 'spark',
        summary: PaySummary(
          title: p.title,
          subtitle: _recipientId == null
              ? 'Just for me'
              : '→ ${_recipients.where((r) => r.id == _recipientId).map((r) => r.name).firstOrNullName ?? 'a connection'}',
          amountLabel: p.prices[_currency] == null ? null : formatSparkMoney(p.prices[_currency]!, _currency),
        ),
      );
      if (!mounted) return;
      if (check.paid) {
        // v4.0 §5: open the order.
        context.pushReplacement('/community/sparks/orders/${check.orderId ?? orderId}');
      } else if (check.failed) {
        setState(() => _formError = paymentFailedMessage);
      } else if (!check.cancelled) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("We're still confirming your payment. Your Spark will appear in My Sparks as soon as it's confirmed."),
        ));
        context.pushReplacement('/community/sparks/orders');
      }
    } on SparkCheckoutException catch (e) {
      if (!mounted) return;
      setState(() {
        switch (e.field) {
          case 'date':
            _dateError = e.message;
          case 'delivery':
            _deliveryError = e.message;
          case 'recipient':
            _recipientError = e.message;
          default:
            _formError = e.message;
        }
      });
      if (e.field == 'recipient') _reload();
      if (e.goBack) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
        context.go('/community/sparks');
      } else if (e.otherCurrency && p.currencies.length > 1) {
        setState(() => _currency = p.currencies.firstWhere((c) => c != _currency, orElse: () => _currency));
      } else if (e.toProfile) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e.message),
          action: SnackBarAction(label: 'Profile', onPressed: () => context.push('/profile/settings/edit')),
        ));
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) {
        setState(() => _starting = false);
      }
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
            TitleBar(title: 'Send a Spark', onBack: () => context.pop()),
            Expanded(
              child: p == null
                  ? Center(
                      child: _formError == null
                          ? const CircularProgressIndicator(color: AppColors.lime)
                          : Text(_formError!, style: AppTextStyles.secondary()),
                    )
                  : _form(p),
            ),
          ],
        ),
      ),
    );
  }

  Widget _form(SparkProduct p) {
    final f = p.form;
    final price = p.prices[_currency];
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space2, AppDimens.pageMargin, AppDimens.space8),
      children: [
        Text(p.title, style: AppTextStyles.displayMedium()),
        if (p.vendorName != null) Text(p.vendorName!, style: AppTextStyles.secondary()),
        const SizedBox(height: AppDimens.space5),
        Text('Who is it for?', style: AppTextStyles.bodyBold(color: AppColors.muted)),
        const SizedBox(height: AppDimens.space2),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            SquareChip(label: 'Just for me', selected: _recipientId == null, onTap: () => setState(() => _recipientId = null)),
            for (final r in _recipients)
              SquareChip(label: r.name, selected: _recipientId == r.id, onTap: () => setState(() => _recipientId = r.id)),
          ],
        ),
        if (_recipients.isEmpty) ...[
          const SizedBox(height: 6),
          Text('You can send a Spark to anyone you have an accepted Pray & Connect with.', style: AppTextStyles.secondary()),
        ],
        if (_recipientError != null) ...[
          const SizedBox(height: 6),
          Text(_recipientError!, style: AppTextStyles.secondary(color: AppColors.alert)),
        ],
        const SizedBox(height: AppDimens.space5),
        BoxedField(
          label: 'Your note (optional)',
          controller: _note,
          hint: 'Praying for you this week.',
          minLines: 3,
          maxLines: 6,
          maxLength: f.noteMax,
        ),
        if (f.showsDate) ...[
          const SizedBox(height: AppDimens.space5),
          Text('${f.dateLabel ?? 'Date'}${f.requiresDate ? '' : ' (optional)'}', style: AppTextStyles.bodyBold(color: AppColors.muted)),
          const SizedBox(height: AppDimens.space2),
          GestureDetector(
            onTap: _chooseDate,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              decoration: BoxDecoration(
                color: kFieldFill,
                border: Border.all(color: _dateError != null ? AppColors.alert : AppColors.cream.withOpacity(0.15)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _ymd == null ? 'Choose a date' : sparkDateOnly(_ymd!),
                      style: AppTextStyles.body(color: _ymd == null ? AppColors.muted : AppColors.cream),
                    ),
                  ),
                  const Icon(Icons.calendar_today_outlined, color: AppColors.lime, size: 20),
                ],
              ),
            ),
          ),
          if (_dateError != null) ...[
            const SizedBox(height: 6),
            Text(_dateError!, style: AppTextStyles.secondary(color: AppColors.alert)),
          ],
        ],
        if (f.showsDelivery) ...[
          const SizedBox(height: AppDimens.space5),
          BoxedField(
            label: '${f.deliveryLabel ?? 'Details'}${f.requiresDelivery ? '' : ' (optional)'}',
            controller: _delivery,
            hint: f.deliveryHint,
            minLines: 2,
            maxLines: 5,
            maxLength: f.deliveryMax,
            errorText: _deliveryError,
            onChanged: (_) {
              if (_deliveryError != null) setState(() => _deliveryError = null);
            },
          ),
        ],
        if (p.isDigital) ...[
          const SizedBox(height: AppDimens.space5),
          const TintNote("This is a digital Spark. You'll get it on your order as soon as payment clears."),
        ],
        if (p.currencies.length > 1) ...[
          const SizedBox(height: AppDimens.space5),
          Text('Pay in', style: AppTextStyles.bodyBold(color: AppColors.muted)),
          const SizedBox(height: AppDimens.space2),
          CurrencySwitch(value: _currency, onChanged: _busy ? null : (c) => setState(() => _currency = c)),
        ],
        if (_formError != null) ...[
          const SizedBox(height: AppDimens.space4),
          Text(_formError!, style: AppTextStyles.body(color: AppColors.alert)),
        ],
        const SizedBox(height: AppDimens.space6),
        BigPrimaryButton(
          label: price == null
                  ? 'Not available in this currency'
                  : 'Pay ${formatSparkMoney(price, _currency)}',
          busy: _busy,
          onPressed: price == null ? null : _pay,
        ),
        const SizedBox(height: AppDimens.space3),
        Center(
          child: Text(
            'Payment is held against the order and released to the vendor on delivery.',
            style: AppTextStyles.secondary(),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}

extension on Iterable<String> {
  String? get firstOrNullName => isEmpty ? null : first;
}
