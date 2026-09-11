import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'app_colors.dart';
import 'app_dimens.dart';
import 'app_text_styles.dart';

class AppTheme {
  AppTheme._();

  static ThemeData get dark {
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.inkDeep,
      canvasColor: AppColors.inkDeep,
      primaryColor: AppColors.lime,
      fontFamily: AppTextStyles.body().fontFamily,
      colorScheme: ColorScheme.dark(
        primary: AppColors.lime,
        secondary: AppColors.lime,
        surface: AppColors.ink,
        onPrimary: AppColors.ink,
        onSurface: AppColors.cream,
        error: AppColors.alert,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.inkDeep,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        iconTheme: const IconThemeData(color: AppColors.cream),
        titleTextStyle: AppTextStyles.heading(),
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: AppColors.lime,
        selectionColor: AppColors.lime,
        selectionHandleColor: AppColors.lime,
      ),
      dividerColor: AppColors.cardBorderDark,
      splashFactory: InkRipple.splashFactory,
      visualDensity: VisualDensity.standard,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
    );
  }

  static ThemeData get light {
    return ThemeData(
      brightness: Brightness.light,
      scaffoldBackgroundColor: AppColors.lightBackground,
      primaryColor: AppColors.deepLime,
      fontFamily: AppTextStyles.body().fontFamily,
      colorScheme: ColorScheme.light(
        primary: AppColors.deepLime,
        secondary: AppColors.lime,
        surface: AppColors.lightBackground,
        onPrimary: AppColors.cream,
        onSurface: AppColors.lightForeground,
        error: AppColors.alert,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.lightBackground,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        iconTheme: const IconThemeData(color: AppColors.lightForeground),
        titleTextStyle: AppTextStyles.heading(color: AppColors.lightForeground),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
    );
  }

  /// Shared corner radius used by cards/buttons across both themes.
  static BorderRadius get cardRadius => BorderRadius.circular(AppDimens.radiusCard);
  static BorderRadius get pillRadius => BorderRadius.circular(AppDimens.radiusPill);
}
