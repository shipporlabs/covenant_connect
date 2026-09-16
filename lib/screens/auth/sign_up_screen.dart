import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../repositories/auth_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../utils/questionnaire_store.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/brand_mark.dart';

/// Account creation happens *after* the Spotlight questionnaire — its
/// answers are already sitting in [QuestionnaireStore] and get handed to
/// Supabase as user metadata right here, per §1 of the integration guide.
/// No profile row exists until the member confirms their email and signs
/// in for the first time, so submitting this form always leads to the
/// "check your email" screen, never straight into the app.
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _authRepository = AuthRepository();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _submitting = false;

  Future<void> _submit() async {
    setState(() => _submitting = true);
    try {
      await _authRepository.signUp(
        email: _email.text.trim(),
        password: _password.text,
        questionnaireAnswers: QuestionnaireStore.takeAll(),
      );
      QuestionnaireStore.clear();
      if (mounted) context.go('/auth/confirm-pending', extra: _email.text.trim());
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppDimens.space4),
              const BrandMark(size: 30),
              const SizedBox(height: AppDimens.space8),
              Text('Create your account', style: AppTextStyles.displayMedium()),
              const SizedBox(height: AppDimens.space2),
              Text('Your Spotlight answers are saved — just add a login.', style: AppTextStyles.secondary()),
              const SizedBox(height: AppDimens.space6),
              AppTextField(label: 'Email address', controller: _email, keyboardType: TextInputType.emailAddress),
              const SizedBox(height: AppDimens.space4),
              AppTextField(label: 'Password', controller: _password, obscureText: true),
              const SizedBox(height: AppDimens.space6),
              PrimaryButton(
                label: _submitting ? 'Creating account...' : 'Create account',
                onPressed: _submitting ? null : _submit,
              ),
              const SizedBox(height: AppDimens.space4),
              Center(
                child: TextButton(
                  onPressed: () => context.push('/sign-in'),
                  child: Text('I already have an account', style: AppTextStyles.bodyBold(color: AppColors.lime)),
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
