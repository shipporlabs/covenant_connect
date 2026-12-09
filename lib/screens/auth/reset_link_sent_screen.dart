import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../repositories/auth_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';

/// Matches "13-reset-link-sent". Purely a confirmation screen — the app
/// has no mail-client integration (no url_launcher dependency was already
/// in the project), so "Open mail app" surfaces a snackbar rather than
/// silently doing nothing; wire url_launcher's mailto: support here if
/// you want that button to actually open the device's mail app.
class ResetLinkSentScreen extends StatefulWidget {
  const ResetLinkSentScreen({super.key, this.email});

  final String? email;

  @override
  State<ResetLinkSentScreen> createState() => _ResetLinkSentScreenState();
}

class _ResetLinkSentScreenState extends State<ResetLinkSentScreen> {
  final _authRepository = AuthRepository();
  bool _resending = false;

  Future<void> _resend() async {
    final email = widget.email;
    if (email == null) return;
    setState(() => _resending = true);
    try {
      await _authRepository.sendPasswordResetEmail(email);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Reset link resent.')));
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(authErrorMessage(error))));
    } finally {
      if (mounted) setState(() => _resending = false);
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
              IconButton(
                onPressed: () => context.pop(),
                icon: const Icon(Icons.chevron_left, color: AppColors.cream),
              ),
              const Spacer(),
              Center(
                child: Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppColors.lime, width: 1.5)),
                  child: const Icon(Icons.mail_outline, color: AppColors.lime, size: 38),
                ),
              ),
              const SizedBox(height: AppDimens.space6),
              Center(child: Text('CHECK YOUR INBOX', style: AppTextStyles.label(color: AppColors.lime))),
              const SizedBox(height: AppDimens.space2),
              Center(child: Text('Link sent', style: AppTextStyles.displayMedium())),
              const SizedBox(height: AppDimens.space3),
              Center(
                child: Text(
                  // v3.5 §7: the same message whether or not the email has
                  // an account; the new password is set in the browser.
                  widget.email == null
                      ? "If an account exists for this email, we've sent a reset link. Set your new password in the browser, then come back and sign in."
                      : "If an account exists for ${widget.email}, we've sent a reset link. Set your new password in the browser, then come back and sign in.",
                  style: AppTextStyles.secondary(),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: AppDimens.space6),
              Container(
                padding: const EdgeInsets.all(AppDimens.space4),
                decoration: BoxDecoration(
                  color: AppColors.cardFillDark,
                  borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                  border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                ),
                child: Text("Can't find it? Check spam or promotions, then resend.", style: AppTextStyles.body()),
              ),
              const Spacer(),
              PrimaryButton(
                label: 'Open mail app',
                onPressed: () async {
                  try {
                    await launchUrl(Uri(scheme: 'mailto'), mode: LaunchMode.externalApplication);
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(const SnackBar(content: Text('Open your email app to find the link.')));
                    }
                  }
                },
              ),
              const SizedBox(height: AppDimens.space3),
              Center(
                child: TextButton(
                  onPressed: _resending ? null : _resend,
                  child: Text(_resending ? 'Resending...' : 'Resend link', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                ),
              ),
              const SizedBox(height: AppDimens.space1),
              Center(
                child: TextButton(
                  onPressed: () => context.go('/sign-in'),
                  child: Text('Back to sign in', style: AppTextStyles.secondary()),
                ),
              ),
              const SizedBox(height: AppDimens.space4),
            ],
          ),
        ),
      ),
    );
  }
}
