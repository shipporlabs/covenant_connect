import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../repositories/onboarding_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../utils/questionnaire_store.dart';
import '../../widgets/brand_mark.dart';

/// Splash — design screens 01 and 02, using the real logo artwork.
///
/// 01: knot, wordmark, short lime rule, "Faith-led introductions" and
/// covenantconnect.app at the foot. It cross-fades into 02: knot,
/// "Prayerful. Intentional. / Covenant-minded.", a filling progress bar
/// and "Preparing your journey". Then: signed-in members go Home (or to
/// the Spotlight welcome if their answers still need saving), everyone
/// else to the Welcome screen (03).
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  static const _firstPhase = Duration(milliseconds: 1300);
  static const _secondPhase = Duration(milliseconds: 1500);

  late final AnimationController _progress = AnimationController(vsync: this, duration: _secondPhase);
  bool _showSecond = false;
  final List<Timer> _timers = [];

  @override
  void initState() {
    super.initState();
    final signedIn = Supabase.instance.client.auth.currentUser != null;
    // Answers left over from an earlier attempt get another try now.
    if (signedIn && PendingSpotlight.hasAnswers) {
      unawaited(OnboardingRepository().syncPendingSpotlight());
    }
    _timers.add(Timer(_firstPhase, () {
      if (!mounted) return;
      setState(() => _showSecond = true);
      _progress.forward();
    }));
    _timers.add(Timer(_firstPhase + _secondPhase, _leave));
  }

  void _leave() {
    if (!mounted) return;
    final signedIn = Supabase.instance.client.auth.currentUser != null;
    if (!signedIn) {
      context.go('/welcome');
    } else {
      context.go(PendingSpotlight.hasAnswers ? '/questionnaire/welcome' : '/home');
    }
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 450),
          child: _showSecond ? _second() : _first(),
        ),
      ),
    );
  }

  /// Screen 01.
  Widget _first() {
    return Column(
      key: const ValueKey('splash-1'),
      children: [
        const Spacer(flex: 5),
        const BrandMark(size: 150),
        const SizedBox(height: AppDimens.space10),
        const BrandWordmark(width: 230),
        const SizedBox(height: AppDimens.space8),
        Container(width: 60, height: 1.5, color: AppColors.lime.withOpacity(0.55)),
        const SizedBox(height: AppDimens.space6),
        Text('Faith-led introductions', style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 14)),
        const Spacer(flex: 6),
        Text('covenantconnect.app', style: AppTextStyles.body(color: AppColors.muted.withOpacity(0.7)).copyWith(fontSize: 12)),
        const SizedBox(height: AppDimens.space6),
      ],
    );
  }

  /// Screen 02.
  Widget _second() {
    return Padding(
      key: const ValueKey('splash-2'),
      padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
      child: Column(
        children: [
          const Spacer(flex: 6),
          const BrandMark(size: 140),
          const SizedBox(height: AppDimens.space10),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: 'Prayerful. Intentional.\n', style: AppTextStyles.displayMedium().copyWith(fontSize: 30, height: 1.2)),
                TextSpan(text: 'Covenant-minded.', style: AppTextStyles.displayMedium(color: AppColors.lime).copyWith(fontSize: 30, height: 1.2)),
              ],
            ),
            textAlign: TextAlign.center,
          ),
          const Spacer(flex: 7),
          SizedBox(
            width: 200,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: AnimatedBuilder(
                animation: _progress,
                builder: (context, _) => LinearProgressIndicator(
                  value: 0.2 + 0.8 * _progress.value,
                  minHeight: 4,
                  backgroundColor: AppColors.cardBorderDark,
                  valueColor: const AlwaysStoppedAnimation(AppColors.lime),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppDimens.space4),
          Text('Preparing your journey', style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 13)),
          const SizedBox(height: AppDimens.space8),
        ],
      ),
    );
  }
}
