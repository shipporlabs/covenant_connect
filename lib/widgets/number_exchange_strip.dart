import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/intro_exchange.dart';
import '../repositories/points_repository.dart';
import '../repositories/spotlight_repository.dart';
import '../services/backend_error.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';
import 'top_up_sheet.dart';

/// Number exchange strip at the top of a chat — screens 17–20, mobile
/// API v3.7 §4.
///
/// 17 nothing yet → "Ready to swap numbers?" + Request numbers (60
/// Points, refunded if declined; "Top up" under 60). 18 I asked →
/// waiting. 19 they asked → Accept / Decline. 20 accepted → their
/// number, Call, WhatsApp, Withdraw — in the chat for 48 hours after
/// acceptance, then on their profile only.
///
/// Reloads on open, after every action, and every 30 seconds while the
/// chat is open (there's no live channel for exchanges).
class NumberExchangeStrip extends StatefulWidget {
  const NumberExchangeStrip({super.key, required this.partnerId, required this.partnerName, required this.myProfileId});

  final String partnerId;
  final String partnerName;
  final String? myProfileId;

  @override
  State<NumberExchangeStrip> createState() => NumberExchangeStripState();
}

class NumberExchangeStripState extends State<NumberExchangeStrip> {
  final _repository = SpotlightRepository();
  PhoneExchange? _x;
  int? _points;
  bool _loaded = false;
  bool _busy = false;
  Timer? _timer;

  final _pointsRepo = PointsRepository();

  /// Price of `phone_exchange` from `unlocks` (v3.9 §5); 60 until loaded.
  int _cost = 60;

  String get _first => widget.partnerName.trim().split(' ').first;

  @override
  void initState() {
    super.initState();
    _loadCost();
    reload();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => reload());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _loadCost() async {
    try {
      final w = await _pointsRepo.load(limit: 1);
      if (mounted) {
        setState(() {
          _cost = w.costOf('phone_exchange') > 0 ? w.costOf('phone_exchange') : _cost;
          _points = w.total;
        });
      }
    } catch (_) {}
  }

  /// Also called by the chat when a message is refused for containing a
  /// phone number.
  Future<void> reload() async {
    try {
      final x = await _repository.phoneExchangeFor(widget.partnerId);
      int? points = _points;
      if (x == null) points = await _repository.myPoints().catchError((_) => _points ?? 0);
      if (mounted) {
        setState(() {
          _x = x;
          _points = points;
          _loaded = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  void _show(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  /// v3.7 §4.1: without a number of my own, the other side would see
  /// "not on file" — ask the member to add one first.
  Future<bool> _ensureMyPhone() async {
    final mine = _x?.myPhone;
    if (_x != null && (mine ?? '').isNotEmpty) return true;
    if (_x == null) return true; // unknown until the first exchange; the server checks
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.ink,
        title: Text('Add your phone number', style: AppTextStyles.bodyBold()),
        content: Text('$_first will receive your number. Add it in your profile first.', style: AppTextStyles.secondary()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not now')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Add number', style: AppTextStyles.bodyBold(color: AppColors.lime))),
        ],
      ),
    );
    if (go == true && mounted) context.push('/profile/settings/edit');
    return false;
  }

  Future<void> _act(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) _show(pointsErrorMessage(error, BackendError.messageFor(error)));
    } finally {
      await reload();
      if (mounted) setState(() => _busy = false);
    }
  }

  /// v3.9 §5. Short of Points → top-up sheet over the chat → after
  /// payment, ask again (Points are taken the moment the request is
  /// sent, so it's never sent automatically).
  Future<void> _request() async {
    if ((_points ?? 0) < _cost) {
      await _topUp();
      return;
    }
    await _send();
  }

  Future<void> _topUp() async {
    final paid = await showTopUpSheet(context, cost: _cost, what: 'A number exchange');
    if (paid == null || !mounted) {
      await reload();
      return;
    }
    setState(() => _points = paid.walletTotal ?? ((_points ?? 0) + (paid.credits ?? 0)));
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.ink,
        title: Text('${paid.credits ?? 0} Points added', style: AppTextStyles.bodyBold()),
        content: Text("Request $_first's number now?", style: AppTextStyles.secondary()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not now')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Request numbers · $_cost Points', style: AppTextStyles.bodyBold(color: AppColors.lime)),
          ),
        ],
      ),
    );
    if (go == true && mounted) await _send();
  }

  Future<void> _send() async {
    setState(() => _busy = true);
    var short = false;
    try {
      await _repository.requestPhoneExchange(widget.partnerId);
      if (mounted) _show('Request sent to $_first.');
    } catch (error) {
      // The server is the judge (§5): the Points may have gone elsewhere.
      if (isNotEnoughPoints(error)) {
        short = true;
        if (mounted) _show('You do not have enough Covenant Points. Top up to continue.');
      } else if (mounted) {
        _show(BackendError.messageFor(error));
      }
    } finally {
      await reload();
      await _loadCost();
      if (mounted) setState(() => _busy = false);
    }
    if (short && mounted) await _topUp();
  }

  Future<void> _respond(bool accept) async {
    final id = _x?.id;
    if (id == null) return;
    if (accept && !await _ensureMyPhone()) return;
    await _act(() async {
      await _repository.respondPhoneExchange(id, accept: accept);
      if (mounted) _show(accept ? 'Numbers exchanged.' : 'Request declined.');
    });
  }

  Future<void> _withdraw() async {
    final id = _x?.id;
    if (id == null) return;
    await _act(() async {
      await _repository.revokePhoneExchange(id);
      if (mounted) _show('Number sharing withdrawn.');
    });
  }

  static String _digits(String s) => s.replaceAll(RegExp(r'[^0-9]'), '');

  Future<void> _open(Uri uri) async {
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) _show("Couldn't open that on this phone.");
    } catch (_) {
      if (mounted) _show("Couldn't open that on this phone.");
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const SizedBox.shrink();
    final x = _x;

    if (x == null) {
      final short = _points != null && _points! < _cost;
      return _Strip(
        icon: Icons.smartphone,
        text: short
            ? 'You have $_points Points. A number exchange is $_cost.'
            : 'Ready to swap numbers? Both of you must agree — $_cost Covenant Points, refunded if $_first declines.',
        trailing: _Pill(label: short ? 'TOP UP TO REQUEST' : 'REQUEST NUMBERS', outlined: true, onTap: _busy ? null : _request),
      );
    }
    if (x.pending && x.askedBy(widget.myProfileId)) {
      return _Strip(
        icon: Icons.schedule,
        text: 'Waiting for $_first to agree to the number exchange. Your points come back if they decline.',
      );
    }
    if (x.pending) {
      return _Strip(
        icon: Icons.verified_user_outlined,
        highlighted: true,
        text: "$_first would like to exchange phone numbers. If you accept, you each see the other's number. You can withdraw at any time.",
        below: Row(
          children: [
            _Pill(label: 'ACCEPT', onTap: _busy ? null : () => _respond(true)),
            const SizedBox(width: AppDimens.space4),
            TextButton(
              onPressed: _busy ? null : () => _respond(false),
              child: Text('DECLINE', style: AppTextStyles.bodyBold(color: AppColors.muted).copyWith(fontSize: 13)),
            ),
          ],
        ),
      );
    }
    if (x.accepted && x.showInChat) {
      final phone = x.theirPhone;
      final wa = x.theirWhatsapp;
      final waNumber = (wa ?? phone ?? '');
      return _Strip(
        icon: Icons.smartphone,
        highlighted: true,
        text: 'Numbers exchanged with $_first',
        below: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(
              (phone ?? '').isEmpty ? 'Not on file' : phone!,
              style: AppTextStyles.bodyBold(color: AppColors.lime).copyWith(fontSize: 22),
            ),
            if ((wa ?? '').isNotEmpty && _digits(wa!) != _digits(phone ?? '')) ...[
              const SizedBox(height: 2),
              Text('WhatsApp $wa', style: AppTextStyles.body().copyWith(fontSize: 14)),
            ],
            const SizedBox(height: AppDimens.space3),
            Row(
              children: [
                if ((phone ?? '').isNotEmpty) ...[
                  _Pill(label: 'CALL', onTap: () => _open(Uri(scheme: 'tel', path: phone))),
                  const SizedBox(width: AppDimens.space2),
                ],
                if (waNumber.isNotEmpty) ...[
                  _Pill(label: 'WHATSAPP', outlined: true, onTap: () => _open(Uri.parse('https://wa.me/${_digits(waNumber)}'))),
                  const SizedBox(width: AppDimens.space2),
                ],
                TextButton(
                  onPressed: _busy ? null : _withdraw,
                  child: Text('WITHDRAW', style: AppTextStyles.bodyBold(color: AppColors.muted).copyWith(fontSize: 13)),
                ),
              ],
            ),
          ],
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

class _Strip extends StatelessWidget {
  const _Strip({required this.icon, required this.text, this.trailing, this.below, this.highlighted = false});
  final IconData icon;
  final String text;
  final Widget? trailing;
  final Widget? below;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space4, AppDimens.pageMargin, AppDimens.space4),
      decoration: BoxDecoration(
        color: highlighted ? const Color(0xFF15190A) : AppColors.cardFillDark,
        border: Border(
          top: BorderSide(color: AppColors.cardBorderDark),
          bottom: BorderSide(color: highlighted ? AppColors.lime.withOpacity(0.35) : AppColors.cardBorderDark),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, color: AppColors.lime, size: 22),
          ),
          const SizedBox(width: AppDimens.space4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text, style: AppTextStyles.body().copyWith(fontSize: 14, height: 1.45)),
                if (below != null) ...[const SizedBox(height: AppDimens.space3), below!],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: AppDimens.space3), trailing!],
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.onTap, this.outlined = false});
  final String label;
  final VoidCallback? onTap;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? 0.5 : 1,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.space5, vertical: AppDimens.space3),
          decoration: BoxDecoration(
            color: outlined ? null : AppColors.lime,
            borderRadius: BorderRadius.circular(40),
            border: Border.all(color: AppColors.lime, width: 1.5),
          ),
          child: Text(label, style: AppTextStyles.bodyBold(color: outlined ? AppColors.lime : AppColors.lightForeground).copyWith(fontSize: 13)),
        ),
      ),
    );
  }
}
