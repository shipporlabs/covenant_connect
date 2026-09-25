import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../config/app_config.dart';
import '../../models/profile.dart';
import '../../models/spark.dart';
import '../../repositories/profile_repository.dart';
import '../../repositories/spotlight_repository.dart';
import '../../repositories/sparks_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/member_avatar.dart';

/// "Send this Spark" step 1 of 2: pick a recipient from the member's
/// accepted connections, an optional note, a delivery address, and a
/// price breakdown, then "Continue to payment". Row-level security
/// explicitly allows a member to insert their own `spark_orders` row
/// (unlike membership/Points checkout, which must go through the
/// backend), so this now inserts the order directly via
/// `SparksRepository.placeOrder` rather than calling a public checkout
/// endpoint the guide never mentions for Sparks. That call only creates
/// the order as `pending` — it does not collect payment; see
/// `placeOrder`'s doc comment for what's still unconfirmed about that
/// step.
class SendSparkScreen extends StatefulWidget {
  const SendSparkScreen({super.key, required this.sparkId});
  final String sparkId;

  @override
  State<SendSparkScreen> createState() => _SendSparkScreenState();
}

class _SendSparkScreenState extends State<SendSparkScreen> {
  final _sparksRepository = SparksRepository();
  final _spotlightRepository = SpotlightRepository();
  final _profileRepository = ProfileRepository();

  final _noteController = TextEditingController();
  final _addressController = TextEditingController();

  Spark? _spark;
  List<Profile> _recipients = [];
  String? _selectedProfileId;
  bool _loading = true;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _noteController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final spark = await _sparksRepository.sparkDetails(widget.sparkId);
      final myProfileId = (await _profileRepository.myProfile()).id;
      final rows = await _spotlightRepository.myAcceptedConnections();
      final recipients = <Profile>[];
      for (final row in rows) {
        final requesterId = row['requester_id'].toString();
        final addresseeId = row['addressee_id'].toString();
        final otherId = requesterId == myProfileId ? addresseeId : requesterId;
        try {
          recipients.add(await _profileRepository.profileDetails(otherId));
        } catch (_) {
          // Skip a connection we can't resolve rather than failing the
          // whole recipient list.
        }
      }
      if (mounted) {
        setState(() {
          _spark = spark;
          _recipients = recipients;
        });
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _continueToPayment() async {
    final spark = _spark;
    if (spark == null || _selectedProfileId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pick who this Spark is for first.')));
      return;
    }
    setState(() => _submitting = true);
    try {
      final amountMinor = ((spark.priceNgn ?? 0) * 100).round();
      final orderId = await _sparksRepository.placeOrder(
        serviceId: spark.id,
        vendorId: spark.vendorId,
        recipientProfileId: _selectedProfileId,
        note: _noteController.text.trim(),
        deliveryDetails: _addressController.text.trim(),
        amountMinor: amountMinor,
      );
      if (mounted) context.push('/community/sparks/sent/$orderId');
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _submitting = false);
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
                        padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin, vertical: AppDimens.space3),
                        child: Row(
                          children: [
                            IconButton(onPressed: () => context.pop(), icon: const Icon(Icons.chevron_left, color: AppColors.cream)),
                            Expanded(
                              child: Column(
                                children: [
                                  Text('SEND THIS SPARK', style: AppTextStyles.heading()),
                                  Text('Step 1 of 2', style: AppTextStyles.secondary()),
                                ],
                              ),
                            ),
                            const SizedBox(width: 44),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
                          children: [
                            Container(
                              padding: const EdgeInsets.all(AppDimens.space3),
                              decoration: BoxDecoration(
                                color: AppColors.cardFillDark,
                                borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                                border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                              ),
                              child: Row(
                                children: [
                                  Expanded(child: Text(spark.title, style: AppTextStyles.bodyBold())),
                                  Text(spark.priceLabel, style: AppTextStyles.label(color: AppColors.lime)),
                                ],
                              ),
                            ),
                            const SizedBox(height: AppDimens.space5),
                            Text('Who is this for?', style: AppTextStyles.bodyBold()),
                            const SizedBox(height: AppDimens.space2),
                            if (_recipients.isEmpty)
                              Text('No connections yet — Pray & Connect with someone first.', style: AppTextStyles.secondary())
                            else
                              for (final profile in _recipients) ...[
                                RadioListTile<String>(
                                  value: profile.id,
                                  groupValue: _selectedProfileId,
                                  onChanged: (v) => setState(() => _selectedProfileId = v),
                                  activeColor: AppColors.lime,
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(profile.name ?? 'A member', style: AppTextStyles.body()),
                                  secondary: SizedBox(
                                    width: 36,
                                    height: 36,
                                    child: MemberAvatar(storagePath: profile.photoUrl, bucket: AppConfig.bucketProfilePhotos, borderRadius: 18),
                                  ),
                                ),
                              ],
                            const SizedBox(height: AppDimens.space4),
                            Text('Add a note (optional)', style: AppTextStyles.bodyBold()),
                            const SizedBox(height: AppDimens.space2),
                            Container(
                              decoration: BoxDecoration(
                                color: AppColors.cardFillDark,
                                borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                                border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                              ),
                              padding: const EdgeInsets.all(AppDimens.space3),
                              child: TextField(
                                controller: _noteController,
                                maxLength: 200,
                                maxLines: 3,
                                style: AppTextStyles.body(),
                                decoration: InputDecoration(
                                  hintText: 'Write something encouraging…',
                                  hintStyle: AppTextStyles.secondary(),
                                  border: InputBorder.none,
                                  counterStyle: AppTextStyles.secondary(),
                                ),
                              ),
                            ),
                            const SizedBox(height: AppDimens.space4),
                            Text('Delivery address', style: AppTextStyles.bodyBold()),
                            const SizedBox(height: AppDimens.space2),
                            Container(
                              decoration: BoxDecoration(
                                color: AppColors.cardFillDark,
                                borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                                border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                              ),
                              padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3),
                              child: TextField(
                                controller: _addressController,
                                style: AppTextStyles.body(),
                                decoration: InputDecoration(
                                  hintText: 'Where should this be delivered?',
                                  hintStyle: AppTextStyles.secondary(),
                                  border: InputBorder.none,
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(height: AppDimens.space5),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(AppDimens.space4),
                              decoration: BoxDecoration(
                                color: AppColors.cardFillActive,
                                borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                                border: Border.all(color: AppColors.lime.withOpacity(0.4), width: AppDimens.borderWidth),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _PriceRow(label: spark.title, value: spark.priceLabel),
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: AppDimens.space2),
                                    child: Divider(color: AppColors.cardBorderDark, height: 1),
                                  ),
                                  _PriceRow(label: 'Total', value: spark.priceLabel, bold: true),
                                ],
                              ),
                            ),
                            const SizedBox(height: AppDimens.space5),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin, vertical: AppDimens.space3),
                        child: PrimaryButton(
                          label: _submitting ? 'Processing…' : 'Continue to payment',
                          onPressed: _submitting ? null : _continueToPayment,
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }
}

class _PriceRow extends StatelessWidget {
  const _PriceRow({required this.label, required this.value, this.bold = false});
  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = bold ? AppTextStyles.bodyBold() : AppTextStyles.secondary();
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: style),
        Text(value, style: bold ? AppTextStyles.bodyBold(color: AppColors.lime) : style),
      ],
    );
  }
}
