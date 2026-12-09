import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../repositories/auth_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_text_field.dart';

/// Matches "12-forgot-password". Calls the same
/// `AuthRepository.sendPasswordResetEmail` used by the old inline flow on
/// SignInScreen — this screen just gives it its own dedicated design and
/// a confirmation step (ResetLinkSentScreen) instead of a snackbar.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _authRepository = AuthRepository();
  final _email = TextEditingController();
  bool _submitting = false;

  Future<void> _submit() async {
    final email = _email.text.trim();
    if (email.isEmpty) {
      BackendError.showSnackBar(context, StateError('Enter your email address first.'));
      return;
    }
    setState(() => _submitting = true);
    try {
      await _authRepository.sendPasswordResetEmail(email);
      if (mounted) context.push('/auth/reset-link-sent', extra: email);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(authErrorMessage(error))));
    } finally {
      if (mounted) setState(() => _submitting = false);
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
                onPressed: () => context.canPop() ? context.pop() : context.go('/sign-in'),
                icon: const Icon(Icons.chevron_left, color: AppColors.cream),
              ),
              const SizedBox(height: AppDimens.space4),
              Text('ACCOUNT ACCESS', style: AppTextStyles.label(color: AppColors.lime)),
              const SizedBox(height: AppDimens.space2),
              Text('Forgot your\npassword?', style: AppTextStyles.displayMedium()),
              const SizedBox(height: AppDimens.space4),
              Text(
                "Enter the email you signed up with and we'll send you a secure link to set a new one.",
                style: AppTextStyles.body(color: AppColors.muted),
              ),
              const SizedBox(height: AppDimens.space6),
              AppTextField(label: 'Email address', controller: _email, keyboardType: TextInputType.emailAddress),
              const SizedBox(height: AppDimens.space6),
              PrimaryButton(
                label: _submitting ? 'Sending...' : 'Send reset link',
                onPressed: _submitting ? null : _submit,
              ),
              const SizedBox(height: AppDimens.space6),
              Row(
                children: [
                  Expanded(child: Divider(color: AppColors.cardBorderDark)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3),
                    child: Text('or', style: AppTextStyles.secondary()),
                  ),
                  Expanded(child: Divider(color: AppColors.cardBorderDark)),
                ],
              ),
              const SizedBox(height: AppDimens.space6),
              SecondaryButton(label: 'Back to sign in', onPressed: () => context.pop()),
              const SizedBox(height: AppDimens.space6),
              Center(
                child: Text('Need help? support@covenantconnect.app', style: AppTextStyles.secondary()),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
