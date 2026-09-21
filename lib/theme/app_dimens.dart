/// Layout tokens converted from the design canvas.
///
/// The design canvas is 1080×2340 px = a 360×780 dp phone at 3×.
/// Every px value below is divided by 3 to get the dp value Flutter uses.
/// Keep using these constants instead of literal numbers so the whole app
/// stays on the same vertical rhythm.
class AppDimens {
  AppDimens._();

  /// 64px / 3 — outer page margin used on every screen.
  static const double pageMargin = 21.3;

  /// 16px / 3 — base vertical rhythm unit. Spacing should be a multiple
  /// of this value (1x, 2x, 3x, 4x...).
  static const double rhythm = 5.3;

  static const double space1 = rhythm; // 5.3
  static const double space2 = rhythm * 2; // 10.7
  static const double space3 = rhythm * 3; // 16.0
  static const double space4 = rhythm * 4; // 21.3
  static const double space5 = rhythm * 5; // 26.7
  static const double space6 = rhythm * 6; // 32.0
  static const double space8 = rhythm * 8; // 42.7
  static const double space10 = rhythm * 10; // 53.3

  /// 10px / 3 — corner radius on cards and buttons. The brand is
  /// deliberately square — never round this up further.
  static const double radiusCard = 3.3;

  /// 6-8px / 3 — corner radius on pills/tags.
  static const double radiusPill = 2.4;

  /// 2px / 3 — hairline border width on cards.
  static const double borderWidth = 1.0;

  /// 3px / 3 — the lime rule used behind incoming chat messages.
  static const double chatRuleWidth = 1.0;

  /// 120-130px / 3 — primary button height.
  static const double buttonHeight = 44.0;

  /// 132px / 3 — minimum tap target, also used for icon-only buttons.
  static const double minTapTarget = 44.0;

  /// 190px / 3 — bottom navigation bar height.
  static const double bottomNavHeight = 63.3;
}
