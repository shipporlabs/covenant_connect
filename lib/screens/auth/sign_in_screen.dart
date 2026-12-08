import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../repositories/auth_repository.dart';
import '../../repositories/onboarding_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../utils/questionnaire_store.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/brand_mark.dart';

/// Screen 12 "Welcome back". v3.5 §4: `signInWithPassword`; a wrong
/// email or password gets one message either way, and an unconfirmed
/// email offers to resend the link.
///
/// After the first sign-in following the Spotlight questions, the router
/// sends the member to the Spotlight welcome (13), which writes their
/// answers to the profile; otherwise to Home.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, this.email});

  /// Prefills the email when coming back from "Check your inbox".
  final String? email;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _authRepository = AuthRepository();
  late final _email = TextEditingController(text: widget.email ?? '');
  final _password = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _show(String message, {SnackBarAction? action}) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), action: action, duration: const Duration(seconds: 6)));

  void _afterSignIn() {
    if (!mounted) return;
    context.go(PendingSpotlight.hasAnswers ? '/questionnaire/welcome' : '/home');
  }

  Future<void> _signIn() async {
    final email = _email.text.trim();
    if (email.isEmpty || _password.text.isEmpty) {
      _show('Enter your email and password.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _submitting = true);
    try {
      await _authRepository.signInWithPassword(email: email, password: _password.text);
      _afterSignIn();
    } catch (error) {
      if (!mounted) return;
      if (isEmailNotConfirmed(error)) {
        _show(
          'Confirm your email first.',
          action: SnackBarAction(
            label: 'Resend email',
            textColor: AppColors.lime,
            onPressed: () async {
              try {
                await _authRepository.resendConfirmation(email);
                if (mounted) context.go('/auth/confirm-pending', extra: email);
              } catch (e) {
                if (mounted) _show(authErrorMessage(e));
              }
            },
          ),
        );
      } else {
        _show(authErrorMessage(error));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _signInWithGoogle() async {
    setState(() => _submitting = true);
    try {
      await _authRepository.signInWithGoogle();
      if (PendingSpotlight.hasAnswers) await OnboardingRepository().syncPendingSpotlight();
      _afterSignIn();
    } catch (error) {
      if (mounted) _show(authErrorMessage(error));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: AppDimens.space10),
                const Center(child: BrandMark(size: 72)),
                const SizedBox(height: AppDimens.space6),
                Center(child: Text('Welcome back', style: AppTextStyles.displayMedium())),
                const SizedBox(height: AppDimens.space2),
                Center(
                  child: Text(
                    'Sign in to continue your journey',
                    style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 14),
                  ),
                ),
                const SizedBox(height: AppDimens.space8),
                AppTextField(
                  label: 'Email',
                  controller: _email,
                  hint: 'you@example.com',
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: AppDimens.space5),
                AppTextField(
                  label: 'Password',
                  controller: _password,
                  obscureText: true,
                  autofillHints: const [AutofillHints.password],
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) {
                    if (!_submitting) _signIn();
                  },
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _submitting ? null : () => context.push('/auth/forgot-password'),
                    child: Text('Forgot password?', style: AppTextStyles.body(color: AppColors.lime).copyWith(fontSize: 14)),
                  ),
                ),
                const SizedBox(height: AppDimens.space4),
                PrimaryButton(label: _submitting ? 'SIGNING IN...' : 'SIGN IN', onPressed: _submitting ? null : _signIn),
                const SizedBox(height: AppDimens.space5),
                Row(
                  children: [
                    Expanded(child: Divider(color: AppColors.cardBorderDark)),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: AppDimens.space4),
                      child: Text('or', style: AppTextStyles.secondary()),
                    ),
                    Expanded(child: Divider(color: AppColors.cardBorderDark)),
                  ],
                ),
                const SizedBox(height: AppDimens.space5),
                SecondaryButton(label: 'CONTINUE WITH GOOGLE', onPressed: _submitting ? null : _signInWithGoogle),
                const SizedBox(height: AppDimens.space8),
                Center(child: Text('New here?', style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 14))),
                Center(
                  child: TextButton(
                    onPressed: () => context.go('/questionnaire'),
                    child: Text('Start your Match Spotlight', style: AppTextStyles.bodyBold(color: AppColors.lime).copyWith(fontSize: 15)),
                  ),
                ),
                const SizedBox(height: AppDimens.space6),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
