import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../repositories/auth_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_text_field.dart';

/// Shown when `AuthChangeEvent.passwordRecovery` fires — the recovery
/// deep link has already exchanged into a temporary session at that
/// point; this screen just calls `updateUser(password: ...)` on it.
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _authRepository = AuthRepository();
  final _password = TextEditingController();
  bool _submitting = false;

  Future<void> _submit() async {
    setState(() => _submitting = true);
    try {
      await _authRepository.updatePassword(_password.text);
      if (mounted) context.go('/home');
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
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppDimens.space8),
              Text('Set a new password', style: AppTextStyles.displayMedium()),
              const SizedBox(height: AppDimens.space6),
              AppTextField(label: 'New password', controller: _password, obscureText: true),
              const SizedBox(height: AppDimens.space6),
              PrimaryButton(
                label: _submitting ? 'Saving...' : 'Save password',
                onPressed: _submitting ? null : _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
