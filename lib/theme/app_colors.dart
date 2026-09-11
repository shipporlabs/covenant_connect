import 'package:flutter/material.dart';

/// Covenant Connect brand palette.
///
/// Names and hex values are taken directly from the design spec so this
/// file is the single source of truth — never hardcode a hex value in a
/// screen or widget, reference a constant from here instead.
class AppColors {
  AppColors._();

  /// Primary dark surface — app bars, cards on dark backgrounds.
  static const Color ink = Color(0xFF141808);

  /// App background in dark mode, splash background.
  static const Color inkDeep = Color(0xFF050603);

  /// Primary buttons, active state, links, progress bars.
  static const Color lime = Color(0xFFDBF363);

  /// Body text and icons on dark surfaces.
  static const Color cream = Color(0xFFF7F8EF);

  /// Secondary text, captions, inactive icons.
  static const Color muted = Color(0xFFA3A793);

  /// Light-mode page background.
  static const Color lightBackground = Color(0xFFF5F5F2);

  /// Body text in light mode.
  static const Color lightForeground = Color(0xFF070B01);

  /// Accent in light mode, where lime would fail contrast.
  static const Color deepLime = Color(0xFF5D7400);

  /// Errors / destructive actions / report actions.
  static const Color alert = Color(0xFFFF6467);

  // --- Derived / opacity tokens used repeatedly across cards & buttons ---

  /// Card fill on dark surfaces: 3% cream.
  static Color cardFillDark = cream.withOpacity(0.03);

  /// Card border on dark surfaces: 10% cream, 2px (see AppRadii/AppBorders).
  static Color cardBorderDark = cream.withOpacity(0.10);

  /// Selected / active card fill: 10% lime.
  static Color cardFillActive = lime.withOpacity(0.10);

  /// Secondary button border: 25% cream.
  static Color secondaryButtonBorder = cream.withOpacity(0.25);

  /// Bottom nav active item backing: 14% lime.
  static Color navActiveBacking = lime.withOpacity(0.14);
}
