import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_colors.dart';

/// Type scale converted from the design spec (px sizes divided by 3 to dp).
///
/// - Display  → Gloock Regular, 56–88px  → used for splash wordmarks & hero
///   headlines (e.g. "Welcome back", "What are you praying towards...").
/// - Heading  → Outfit Bold, 38–46px     → app bar titles, card titles.
/// - Body     → Outfit Regular, 30–34px  → message text, descriptions,
///   list rows.
/// - Secondary→ Outfit Regular, 25–28px  → metadata, captions, helper text.
/// - Label    → Outfit Bold, uppercase   → pills, form field labels, tabs.
class AppTextStyles {
  AppTextStyles._();

  static TextStyle get _gloock => GoogleFonts.gloock();
  static TextStyle get _outfit => GoogleFonts.outfit();

  /// Splash wordmark size (~88px / 3).
  static TextStyle displayLarge({Color color = AppColors.cream}) => _gloock.copyWith(
        fontSize: 29,
        height: 1.05,
        color: color,
      );

  /// Screen hero headline size (~64px / 3), e.g. "Welcome back".
  static TextStyle displayMedium({Color color = AppColors.cream}) => _gloock.copyWith(
        fontSize: 21.5,
        height: 1.12,
        color: color,
      );

  /// Smaller display use, e.g. member name on profile card (~56px / 3).
  static TextStyle displaySmall({Color color = AppColors.cream}) => _gloock.copyWith(
        fontSize: 18.7,
        height: 1.1,
        color: color,
      );

  static TextStyle heading({Color color = AppColors.cream}) => _outfit.copyWith(
        fontSize: 14.7,
        fontWeight: FontWeight.w700,
        height: 1.2,
        color: color,
      );

  static TextStyle headingSmall({Color color = AppColors.cream}) => _outfit.copyWith(
        fontSize: 12.7,
        fontWeight: FontWeight.w700,
        height: 1.2,
        color: color,
      );

  static TextStyle body({Color color = AppColors.cream}) => _outfit.copyWith(
        fontSize: 10.7,
        fontWeight: FontWeight.w400,
        height: 1.35,
        color: color,
      );

  static TextStyle bodyBold({Color color = AppColors.cream}) => _outfit.copyWith(
        fontSize: 10.7,
        fontWeight: FontWeight.w700,
        height: 1.35,
        color: color,
      );

  static TextStyle secondary({Color color = AppColors.muted}) => _outfit.copyWith(
        fontSize: 9.0,
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: color,
      );

  static TextStyle label({Color color = AppColors.cream}) => _outfit.copyWith(
        fontSize: 9.5,
        fontWeight: FontWeight.w700,
        height: 1.2,
        letterSpacing: 0.2,
        color: color,
      );
}
