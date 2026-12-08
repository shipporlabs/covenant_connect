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

/// Screen 10 "Create account" — straight after the Spotlight questions.
/// Email, password and confirm password (each with Show/Hide), the three
/// password rules, Forgot password?, Create my free account, Continue
/// with Google, and "Start your Match Spotlight" for anyone who arrived
/// without answering the questions.
///
/// Follows the v3.5 guide: checks `is_email_blocked` first, sends
/// `full_name` (from question 1, or a Name field when there's no answer)
/// with no redirect address, and always lands on "Check your inbox" —
/// a successful sign-up is never treated as signed in.
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _authRepository = AuthRepository();
  final _name = TextEditingController(text: QuestionnaireStore.name ?? '');
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _submitting = false;
  String? _emailError;

  /// Ask for a name only when question 1 wasn't answered.
  final bool _askName = QuestionnaireStore.name == null;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  bool get _longEnough => _password.text.length >= 6;
  bool get _hasNumber => RegExp(r'\d').hasMatch(_password.text);
  bool get _matches => _confirm.text.isNotEmpty && _confirm.text == _password.text;
  bool get _emailLooksValid => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$').hasMatch(_email.text.trim());
  bool get _canSubmit =>
      !_submitting && _longEnough && _hasNumber && _matches && _email.text.trim().isNotEmpty && _name.text.trim().isNotEmpty;

  void _show(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final email = _email.text.trim();
    if (!_emailLooksValid) {
      setState(() => _emailError = 'Enter a valid email address.');
      return;
    }
    setState(() {
      _emailError = null;
      _submitting = true;
    });
    try {
      if (await _authRepository.isEmailBlocked(email)) {
        _show("This email can't be used to create an account.");
        return;
      }
      if (_askName) QuestionnaireStore.setAnswer('name', _name.text.trim());
      await _authRepository.signUp(
        email: email,
        password: _password.text,
        fullName: _name.text.trim(),
        questionnaireAnswers: {
          ...QuestionnaireStore.takeAll(),
          ...QuestionnaireStore.asProfileFields(),
        },
      );
      // Answers stay on the device until the first sign-in writes them to
      // the profile (the app may be closed while the member is in their
      // email).
      if (mounted) context.go('/auth/confirm-pending', extra: email);
    } on AccountExistsException catch (e) {
      if (mounted) _show(e.toString());
    } catch (error) {
      if (mounted) _show(authErrorMessage(error));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _google() async {
    setState(() => _submitting = true);
    try {
      await _authRepository.signInWithGoogle();
      await OnboardingRepository().syncPendingSpotlight();
      if (mounted) context.go('/questionnaire/welcome');
    } catch (error) {
      if (mounted) _show(authErrorMessage(error));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = QuestionnaireStore.name;
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (context.canPop())
                  IconButton(
                    padding: EdgeInsets.zero,
                    alignment: Alignment.centerLeft,
                    onPressed: () => context.pop(),
                    icon: const Icon(Icons.chevron_left, color: AppColors.cream, size: 28),
                  )
                else
                  const SizedBox(height: AppDimens.space8),
                const SizedBox(height: AppDimens.space4),
                const Center(child: BrandMark(size: 72)),
                const SizedBox(height: AppDimens.space6),
                Center(
                  child: Text(
                    name == null ? 'Create your account' : "That's everything, $name",
                    textAlign: TextAlign.center,
                    style: AppTextStyles.displayMedium(),
                  ),
                ),
                const SizedBox(height: AppDimens.space3),
                Center(
                  child: Text(
                    'Create your free account to save your answers and meet your matches.',
                    textAlign: TextAlign.center,
                    style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 14, height: 1.4),
                  ),
                ),
                const SizedBox(height: AppDimens.space6),
                if (_askName) ...[
                  AppTextField(
                    label: 'Name',
                    controller: _name,
                    hint: 'Your first name',
                    autofillHints: const [AutofillHints.givenName],
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: AppDimens.space5),
                ],
                AppTextField(
                  label: 'Email',
                  controller: _email,
                  hint: 'you@example.com',
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  textInputAction: TextInputAction.next,
                  errorText: _emailError,
                  onChanged: (_) => setState(() => _emailError = null),
                ),
                const SizedBox(height: AppDimens.space5),
                AppTextField(
                  label: 'Password',
                  controller: _password,
                  obscureText: true,
                  autofillHints: const [AutofillHints.newPassword],
                  textInputAction: TextInputAction.next,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: AppDimens.space5),
                AppTextField(
                  label: 'Confirm password',
                  controller: _confirm,
                  obscureText: true,
                  autofillHints: const [AutofillHints.newPassword],
                  textInputAction: TextInputAction.done,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) {
                    if (_canSubmit) _submit();
                  },
                ),
                const SizedBox(height: AppDimens.space5),
                _Rule(text: 'At least 6 characters', met: _longEnough),
                _Rule(text: 'Contains a number', met: _hasNumber),
                _Rule(text: 'Passwords match', met: _matches),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _submitting ? null : () => context.push('/auth/forgot-password'),
                    child: Text('Forgot password?', style: AppTextStyles.body(color: AppColors.lime).copyWith(fontSize: 14)),
                  ),
                ),
                const SizedBox(height: AppDimens.space3),
                PrimaryButton(
                  label: _submitting ? 'CREATING YOUR ACCOUNT...' : 'CREATE MY FREE ACCOUNT',
                  onPressed: _canSubmit ? _submit : null,
                ),
                const SizedBox(height: AppDimens.space5),
                const _OrDivider(),
                const SizedBox(height: AppDimens.space5),
                SecondaryButton(label: 'CONTINUE WITH GOOGLE', onPressed: _submitting ? null : _google),
                const SizedBox(height: AppDimens.space6),
                Center(child: Text('Already have an account?', style: AppTextStyles.body(color: AppColors.muted))),
                Center(
                  child: TextButton(
                    onPressed: () => context.go('/sign-in'),
                    child: Text('Sign in', style: AppTextStyles.bodyBold(color: AppColors.lime).copyWith(fontSize: 15)),
                  ),
                ),
                if (QuestionnaireStore.isEmpty) ...[
                  Center(child: Text('New here?', style: AppTextStyles.body(color: AppColors.muted))),
                  Center(
                    child: TextButton(
                      onPressed: () => context.go('/questionnaire'),
                      child: Text('Start your Match Spotlight', style: AppTextStyles.bodyBold(color: AppColors.lime).copyWith(fontSize: 15)),
                    ),
                  ),
                ],
                const SizedBox(height: AppDimens.space6),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule({required this.text, required this.met});
  final String text;
  final bool met;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(met ? Icons.check_circle_outline : Icons.radio_button_unchecked, size: 18, color: met ? AppColors.lime : AppColors.muted),
          const SizedBox(width: AppDimens.space3),
          Text(text, style: AppTextStyles.body(color: met ? AppColors.cream : AppColors.muted).copyWith(fontSize: 14)),
        ],
      ),
    );
  }
}

class _OrDivider extends StatelessWidget {
  const _OrDivider();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Divider(color: AppColors.cardBorderDark)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.space4),
          child: Text('or', style: AppTextStyles.secondary()),
        ),
        Expanded(child: Divider(color: AppColors.cardBorderDark)),
      ],
    );
  }
}
