import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../repositories/auth_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/brand_mark.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _authRepository = AuthRepository();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _submitting = false;

  Future<void> _signIn() async {
    setState(() => _submitting = true);
    try {
      await _authRepository.signInWithPassword(email: _email.text.trim(), password: _password.text);
      // The router's redirect listens to auth state and will move us to
      // /home on its own, but going explicitly avoids a flash of this
      // screen while that listener catches up.
      if (mounted) context.go('/home');
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _signInWithGoogle() async {
    setState(() => _submitting = true);
    try {
      await _authRepository.signInWithGoogle();
      if (mounted) context.go('/home');
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _forgotPassword() async {
    if (_email.text.trim().isEmpty) {
      BackendError.showSnackBar(context, StateError('Enter your email address first.'));
      return;
    }
    try {
      await _authRepository.sendPasswordResetEmail(_email.text.trim());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Password reset email sent.')),
        );
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppDimens.space4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const BrandMark(size: 30),
                  Text('New here?', style: AppTextStyles.secondary()),
                ],
              ),
              const SizedBox(height: AppDimens.space8),
              Text('Welcome back', style: AppTextStyles.displayMedium()),
              const SizedBox(height: AppDimens.space2),
              Text("Sign in to see today's introductions.", style: AppTextStyles.secondary()),
              const SizedBox(height: AppDimens.space6),
              AppTextField(label: 'Email address', controller: _email, keyboardType: TextInputType.emailAddress),
              const SizedBox(height: AppDimens.space4),
              AppTextField(label: 'Password', controller: _password, obscureText: true),
              const SizedBox(height: AppDimens.space2),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _submitting ? null : _forgotPassword,
                  child: Text('Forgot password?', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                ),
              ),
              const SizedBox(height: AppDimens.space3),
              PrimaryButton(label: _submitting ? 'Signing in...' : 'Sign in', onPressed: _submitting ? null : _signIn),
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
              SecondaryButton(
                label: 'Continue with Google',
                onPressed: _submitting ? null : _signInWithGoogle,
              ),
              const SizedBox(height: AppDimens.space10),
              Center(
                child: Column(
                  children: [
                    Text('New here?', style: AppTextStyles.secondary()),
                    const SizedBox(height: AppDimens.space2),
                    TextButton(
                      onPressed: () => context.push('/questionnaire'),
                      child: Text(
                        'Create your Covenant Connect account',
                        style: AppTextStyles.bodyBold(color: AppColors.lime),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppDimens.space6),
            ],
          ),
        ),
      ),
    );
  }
}
