import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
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
  final _email = TextEditingController(text: 'grace@example.com');
  final _password = TextEditingController(text: '•••••••••••');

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
                  onPressed: () {},
                  child: Text('Forgot password?', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                ),
              ),
              const SizedBox(height: AppDimens.space3),
              PrimaryButton(label: 'Sign in', onPressed: () => context.go('/home')),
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
              SecondaryButton(label: 'Continue with Google', onPressed: () => context.go('/home')),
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
