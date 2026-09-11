import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// The interlocking-knot mark used on the splash screen and as the small
/// header icon on Browse / Community events / Sound.
///
/// This is a hand-drawn approximation of the real logo so the app looks
/// right out of the box while you source the real artwork. Swap it out by
/// dropping `logo.png` (or `logo.svg` + flutter_svg) into assets/images/
/// and replacing the body of build() with an Image.asset call — see
/// assets/images/README.md.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 44, this.color = AppColors.lime});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _KnotPainter(color: color)),
    );
  }
}

class _KnotPainter extends CustomPainter {
  _KnotPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final center = Offset(w / 2, h / 2);

    // Outer rounded diamond / shield outline.
    final outlinePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.05
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final outline = Path()
      ..moveTo(center.dx, h * 0.04)
      ..quadraticBezierTo(w * 0.96, h * 0.30, w * 0.96, h * 0.50)
      ..quadraticBezierTo(w * 0.90, h * 0.78, center.dx, h * 0.98)
      ..quadraticBezierTo(w * 0.10, h * 0.78, w * 0.04, h * 0.50)
      ..quadraticBezierTo(w * 0.04, h * 0.30, center.dx, h * 0.04)
      ..close();
    canvas.drawPath(outline, outlinePaint);

    // Three interlocking loops forming a trinity-knot inside the outline.
    final knotPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.075
      ..strokeCap = StrokeCap.round;

    final r = w * 0.30;
    for (var i = 0; i < 3; i++) {
      final angle = (i * 120.0) * math.pi / 180;
      final loopCenter = Offset(
        center.dx + r * 0.38 * math.cos(angle - math.pi / 2),
        center.dy + r * 0.38 * math.sin(angle - math.pi / 2),
      );
      canvas.drawOval(
        Rect.fromCenter(center: loopCenter, width: w * 0.46, height: h * 0.46),
        knotPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _KnotPainter oldDelegate) => oldDelegate.color != color;
}
