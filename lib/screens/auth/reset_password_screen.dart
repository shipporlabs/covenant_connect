import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../repositories/auth_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';

/// Shown when `AuthChangeEvent.passwordRecovery` fires — the recovery
/// deep link has already exchanged into a temporary session at that
/// point; this screen just calls `updateUser(password: ...)` on it.
/// Matches "14-change-password": two fields, a show/hide toggle, and a
/// live checklist (6+ characters, contains a number, passwords match).
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _authRepository = AuthRepository();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscure = true;
  bool _submitting = false;

  bool get _hasSixChars => _password.text.length >= 6;
  bool get _hasNumber => _password.text.contains(RegExp(r'[0-9]'));
  bool get _passwordsMatch => _password.text.isNotEmpty && _password.text == _confirm.text;
  bool get _canSubmit => _hasSixChars && _hasNumber && _passwordsMatch;

  Future<void> _submit() async {
    if (!_canSubmit) return;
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
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppDimens.space3),
              IconButton(
                onPressed: () => context.pop(),
                icon: const Icon(Icons.chevron_left, color: AppColors.cream),
              ),
              const SizedBox(height: AppDimens.space4),
              Text('ACCOUNT ACCESS', style: AppTextStyles.label(color: AppColors.lime)),
              const SizedBox(height: AppDimens.space2),
              Text('Set a new\npassword', style: AppTextStyles.displayMedium()),
              const SizedBox(height: AppDimens.space4),
              Text("Choose something you haven't used before. At least 6 characters.", style: AppTextStyles.body(color: AppColors.muted)),
              const SizedBox(height: AppDimens.space6),
              Text('NEW PASSWORD', style: AppTextStyles.label(color: AppColors.cream)),
              const SizedBox(height: AppDimens.space2),
              _PasswordField(
                controller: _password,
                obscure: _obscure,
                onToggleObscure: () => setState(() => _obscure = !_obscure),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: AppDimens.space4),
              Text('CONFIRM NEW PASSWORD', style: AppTextStyles.label(color: AppColors.cream)),
              const SizedBox(height: AppDimens.space2),
              _PasswordField(
                controller: _confirm,
                obscure: _obscure,
                onToggleObscure: () => setState(() => _obscure = !_obscure),
                onChanged: (_) => setState(() {}),
                showToggle: false,
              ),
              const SizedBox(height: AppDimens.space4),
              _CheckRow(label: 'At least 6 characters', checked: _hasSixChars),
              const SizedBox(height: AppDimens.space2),
              _CheckRow(label: 'Contains a number', checked: _hasNumber),
              const SizedBox(height: AppDimens.space2),
              _CheckRow(label: 'Passwords match', checked: _passwordsMatch),
              const SizedBox(height: AppDimens.space6),
              PrimaryButton(
                label: _submitting ? 'Saving...' : 'Save new password',
                onPressed: (_submitting || !_canSubmit) ? null : _submit,
              ),
              const SizedBox(height: AppDimens.space3),
              Center(child: Text("You'll stay signed in on this device", style: AppTextStyles.secondary())),
              const SizedBox(height: AppDimens.space6),
            ],
          ),
        ),
      ),
    );
  }
}

class _PasswordField extends StatelessWidget {
  const _PasswordField({
    required this.controller,
    required this.obscure,
    required this.onToggleObscure,
    required this.onChanged,
    this.showToggle = true,
  });

  final TextEditingController controller;
  final bool obscure;
  final VoidCallback onToggleObscure;
  final ValueChanged<String> onChanged;
  final bool showToggle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppDimens.space4),
      decoration: BoxDecoration(
        color: AppColors.cardFillDark,
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              obscureText: obscure,
              onChanged: onChanged,
              style: AppTextStyles.body(),
              cursorColor: AppColors.lime,
              decoration: const InputDecoration(border: InputBorder.none, isDense: true, contentPadding: EdgeInsets.symmetric(vertical: AppDimens.space4)),
            ),
          ),
          if (showToggle)
            TextButton(
              onPressed: onToggleObscure,
              child: Text(obscure ? 'Show' : 'Hide', style: AppTextStyles.bodyBold(color: AppColors.lime)),
            ),
        ],
      ),
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({required this.label, required this.checked});
  final String label;
  final bool checked;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          checked ? Icons.check_circle : Icons.radio_button_unchecked,
          color: checked ? AppColors.lime : AppColors.muted,
          size: 18,
        ),
        const SizedBox(width: AppDimens.space2),
        Text(label, style: AppTextStyles.body(color: checked ? AppColors.cream : AppColors.muted)),
      ],
    );
  }
}
