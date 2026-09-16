import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/brand_mark.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 1600), () {
      if (!mounted) return;
      final signedIn = Supabase.instance.client.auth.currentUser != null;
      context.go(signedIn ? '/home' : '/welcome');
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
          child: Column(
            children: [
              const Spacer(flex: 3),
              Container(
                width: 130,
                height: 130,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.lime.withOpacity(0.4), width: 1),
                  borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                ),
                child: const BrandMark(size: 60),
              ),
              const SizedBox(height: AppDimens.space4),
              Text(
                'COVENANT CONNECT',
                style: AppTextStyles.heading().copyWith(letterSpacing: 1.2),
              ),
              const Spacer(flex: 2),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: 'Prayerful. Intentional.\n', style: AppTextStyles.displaySmall()),
                    TextSpan(
                      text: 'Covenant-minded.',
                      style: AppTextStyles.displaySmall(color: AppColors.lime),
                    ),
                  ],
                ),
                textAlign: TextAlign.center,
              ),
              const Spacer(flex: 5),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: 0.45,
                  minHeight: 4,
                  backgroundColor: AppColors.cardBorderDark,
                  valueColor: const AlwaysStoppedAnimation(AppColors.lime),
                ),
              ),
              const SizedBox(height: AppDimens.space3),
              Text('Preparing your matches', style: AppTextStyles.secondary()),
              const SizedBox(height: AppDimens.space8),
            ],
          ),
        ),
      ),
    );
  }
}
