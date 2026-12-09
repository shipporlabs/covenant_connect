import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../repositories/auth_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';

/// Screen 11 "Check your inbox / Link sent", shown after sign-up and
/// after "Confirm your email first" on Sign in.
///
/// v3.5: the confirmation link opens the website's "Your email is
/// confirmed" screen; nothing comes back to the app. The member returns
/// by hand and signs in, so this screen only offers Open mail app,
/// Resend link (`auth.resend(type: signup)`, no redirect) and Back to
/// sign in.
class ConfirmPendingScreen extends StatefulWidget {
  const ConfirmPendingScreen({super.key, this.email});

  final String? email;

  @override
  State<ConfirmPendingScreen> createState() => _ConfirmPendingScreenState();
}

class _ConfirmPendingScreenState extends State<ConfirmPendingScreen> {
  final _authRepository = AuthRepository();
  bool _resending = false;

  void _show(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _openMail() async {
    try {
      final opened = await launchUrl(Uri(scheme: 'mailto'), mode: LaunchMode.externalApplication);
      if (!opened && mounted) _show('Open your email app to find the link.');
    } catch (_) {
      if (mounted) _show('Open your email app to find the link.');
    }
  }

  Future<void> _resend() async {
    final email = widget.email;
    if (email == null || email.isEmpty) {
      context.go('/sign-in');
      return;
    }
    setState(() => _resending = true);
    try {
      await _authRepository.resendConfirmation(email);
      if (mounted) _show('We sent a new link to $email.');
    } catch (error) {
      if (mounted) _show(authErrorMessage(error));
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = widget.email;
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  padding: EdgeInsets.zero,
                  onPressed: () => context.canPop() ? context.pop() : context.go('/sign-in'),
                  icon: const Icon(Icons.chevron_left, color: AppColors.cream, size: 28),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      const SizedBox(height: AppDimens.space10),
                      Container(
                        width: 120,
                        height: 120,
                        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppColors.lime, width: 1.5)),
                        child: const Icon(Icons.mail_outline, color: AppColors.lime, size: 54),
                      ),
                      const SizedBox(height: AppDimens.space8),
                      Text('CHECK YOUR INBOX', style: AppTextStyles.label(color: AppColors.lime)),
                      const SizedBox(height: AppDimens.space3),
                      Text('Link sent', style: AppTextStyles.displayMedium()),
                      const SizedBox(height: AppDimens.space4),
                      Text(
                        email == null || email.isEmpty
                            ? "We've emailed you a link to confirm your email. Open it, then come back and sign in."
                            : "We've emailed $email a link to confirm your email. Open it, then come back and sign in.",
                        textAlign: TextAlign.center,
                        style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 14, height: 1.6),
                      ),
                      const SizedBox(height: AppDimens.space6),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(AppDimens.space4),
                        decoration: BoxDecoration(
                          color: AppColors.cardFillDark,
                          border: Border.all(color: AppColors.cardBorderDark),
                        ),
                        child: Text(
                          "Can't find it? Check spam or promotions, then resend.",
                          style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 13),
                        ),
                      ),
                      const SizedBox(height: AppDimens.space6),
                    ],
                  ),
                ),
              ),
              PrimaryButton(label: 'OPEN MAIL APP', onPressed: _openMail),
              const SizedBox(height: AppDimens.space3),
              TextButton(
                onPressed: _resending ? null : _resend,
                child: Text(_resending ? 'Sending...' : 'Resend link', style: AppTextStyles.bodyBold(color: AppColors.lime).copyWith(fontSize: 15)),
              ),
              TextButton(
                onPressed: () => context.go('/sign-in', extra: email),
                child: Text('Back to sign in', style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 15)),
              ),
              const SizedBox(height: AppDimens.space4),
            ],
          ),
        ),
      ),
    );
  }
}
