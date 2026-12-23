import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:quaterno/screens/startup/startup_screen.dart';

/// Same open-ring Q as the launch icon; the mint bookmark settles as the wordmark appears.
class QuaternoMarkPainter extends CustomPainter {
  final double pulse;
  final Color primary, secondary, tail;
  const QuaternoMarkPainter({
    this.pulse = 0,

    this.primary = Colors.white,
    this.secondary = const Color(0xffdadfff),
    this.tail = StartupScreen.mint,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final fit = math.min(size.width, size.height) / 100;
    canvas.translate(
      (size.width - 100 * fit) / 2,
      (size.height - 100 * fit) / 2,
    );
    canvas.scale(fit);
    final arc = Rect.fromCircle(center: const Offset(48, 46), radius: 31);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10.5
      ..strokeCap = StrokeCap.round
      ..color = primary;
    const radians = math.pi / 180;

    canvas.drawArc(arc, 60 * radians, 210 * radians, false, stroke);
    canvas.drawArc(
      arc,
      270 * radians,
      118 * radians,
      false,
      stroke..color = secondary,
    );

    canvas.drawLine(
      const Offset(58, 56),
      Offset(80 + 2 * pulse, 78 + 2 * pulse),
      stroke..color = tail,
    );
  }

  @override
  bool shouldRepaint(QuaternoMarkPainter oldDelegate) =>
      oldDelegate.pulse != pulse ||
      oldDelegate.primary != primary ||
      oldDelegate.secondary != secondary ||
      oldDelegate.tail != tail;
}
