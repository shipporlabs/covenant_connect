import 'package:flutter/material.dart';

/// Recreates the abstract "head + shoulders" avatar illustration used for
/// every member card and chat avatar in the design (no real photos —
/// a warm brown gradient background with a lighter oval head and a darker
/// rounded shoulders shape cropped by the frame).
///
/// To use real photos instead, replace the body of build() with an
/// Image.asset/Image.network and keep the same ClipRRect/BorderRadius so
/// layout doesn't shift. See assets/images/README.md.
class AvatarPlaceholder extends StatelessWidget {
  const AvatarPlaceholder({
    super.key,
    this.borderRadius = 0,
    this.seed = 0,
  });

  final double borderRadius;

  /// Nudges the gradient/shape slightly per-member so a grid doesn't look
  /// like the exact same avatar repeated. Purely cosmetic.
  final int seed;

  @override
  Widget build(BuildContext context) {
    final variants = [
      [const Color(0xFF6B4A34), const Color(0xFF0D0904)],
      [const Color(0xFF7A5A3E), const Color(0xFF120C05)],
      [const Color(0xFF5E4130), const Color(0xFF0A0703)],
    ];
    final colors = variants[seed % variants.length];

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [colors[0].withOpacity(0.55), colors[1]],
          ),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            final h = constraints.maxHeight.isFinite ? constraints.maxHeight : w;
            return Stack(
              children: [
                Positioned(
                  top: h * 0.14,
                  left: w * 0.22,
                  right: w * 0.22,
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: colors[0].withOpacity(0.85),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: -h * 0.28,
                  left: -w * 0.15,
                  right: -w * 0.15,
                  height: h * 0.62,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colors[1].withOpacity(0.92),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
