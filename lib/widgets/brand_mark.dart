import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// The Covenant Connect knot, from the real artwork
/// (`assets/images/Covenant_Connect_Mark_White.png`) tinted to [color],
/// so one file serves the lime, black and cream versions.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 44, this.color = AppColors.lime});

  final double size;
  final Color color;

  static const asset = 'assets/images/Covenant_Connect_Mark_White.png';

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      asset,
      width: size,
      height: size,
      color: color,
      colorBlendMode: BlendMode.srcIn,
      filterQuality: FilterQuality.medium,
      semanticLabel: 'Covenant Connect',
    );
  }
}

/// The "Covenant Connect" wordmark, tinted the same way.
class BrandWordmark extends StatelessWidget {
  const BrandWordmark({super.key, this.width = 240, this.color = AppColors.lime});

  final double width;
  final Color color;

  static const asset = 'assets/images/Covenant_Connect_Wordmark_White.png';

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      asset,
      width: width,
      color: color,
      colorBlendMode: BlendMode.srcIn,
      filterQuality: FilterQuality.medium,
      semanticLabel: 'Covenant Connect',
    );
  }
}
