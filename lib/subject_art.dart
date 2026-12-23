import 'dart:math' as math;
import 'package:flutter/material.dart';

enum SubjectArt {
  physics,
  calculus,
  algebra,
  code,
  language,
  reading,
  general,
  chemistry,
  biology,
  geometry,
  history,
  art,
  music,
  sports,
  geography,
}

SubjectArt subjectArt(String name) {
  final text = name.toLowerCase();
  if (text.contains('deport') ||
      text.contains('educación física') ||
      text.contains('educacion fisica') ||
      text.contains('fútbol') ||
      text.contains('futbol')) {
    return SubjectArt.sports;
  }
  if (text.contains('geogra')) return SubjectArt.geography;
  if (text.contains('fís') ||
      text.contains('fis') ||
      text.contains('quím') ||
      text.contains('quim') ||
      text.contains('ciencia')) {
    return SubjectArt.physics;
  }
  if (text.contains('cálc') || text.contains('calc') || text.contains('mate')) {
    return SubjectArt.calculus;
  }
  if (text.contains('álg') || text.contains('alg') || text.contains('estad')) {
    return SubjectArt.algebra;
  }
  if (text.contains('progra') ||
      text.contains('software') ||
      text.contains('compu')) {
    return SubjectArt.code;
  }
  if (text.contains('inglés') ||
      text.contains('ingles') ||
      text.contains('idioma')) {
    return SubjectArt.language;
  }
  if (text.contains('español') ||
      text.contains('historia') ||
      text.contains('liter')) {
    return SubjectArt.reading;
  }
  return SubjectArt.general;
}

/// The cover system uses a single set of rounded strokes and three tones.
/// These illustrations are decorative; the editable subject name remains visible.
class SubjectIllustration extends CustomPainter {
  final SubjectArt art;
  final Color shade, bright;
  const SubjectIllustration(this.art, this.shade, this.bright);

  @override
  void paint(Canvas canvas, Size size) {
    final fit = math.min(size.width, size.height) / 100;
    canvas.translate(
      (size.width - fit * 100) / 2,
      (size.height - fit * 100) / 2,
    );
    canvas.scale(fit);
    final stroke = Paint()
      ..color = shade
      ..strokeWidth = 5.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = bright;
    final dark = Paint()..color = shade;
    final pale = Paint()..color = Colors.white.withValues(alpha: .75);

    void segment(double x1, double y1, double x2, double y2) =>
        canvas.drawLine(Offset(x1, y1), Offset(x2, y2), stroke);
    void rounded(
      double x,
      double y,
      double w,
      double h,
      Paint p, [
      double r = 8,
    ]) => canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
      p,
    );
    void circle(double x, double y, double r, Paint p) =>
        canvas.drawCircle(Offset(x, y), r, p);

    // A soft offset silhouette adds depth without extra visual weight.
    circle(54, 51, 39, pale);

    switch (art) {
      case SubjectArt.physics:
        canvas.save();
        canvas.translate(50, 50);
        for (int i = 0; i < 3; i++) {
          canvas.save();
          canvas.rotate(i * math.pi / 3);
          canvas.drawOval(
            Rect.fromCenter(center: Offset.zero, width: 74, height: 30),
            stroke,
          );
          canvas.restore();
        }
        canvas.restore();
        circle(50, 50, 9, fill);
        circle(50, 50, 4.5, pale);
        circle(79, 27, 6, fill);
      case SubjectArt.calculus:
        segment(19, 79, 82, 79);
        segment(19, 79, 19, 20);
        final curve = Path()
          ..moveTo(25, 70)
          ..cubicTo(40, 72, 42, 28, 77, 25);
        canvas.drawPath(curve, stroke);
        circle(77, 25, 6, fill);
        circle(25, 70, 5, fill);
        final area = Path()
          ..moveTo(25, 79)
          ..lineTo(25, 70)
          ..cubicTo(40, 72, 42, 28, 77, 25)
          ..lineTo(77, 79)
          ..close();
        canvas.drawPath(area, Paint()..color = bright.withValues(alpha: .25));
        canvas.drawPath(curve, stroke);
      case SubjectArt.algebra:
        rounded(20, 20, 58, 58, fill, 13);
        rounded(28, 28, 58, 58, pale, 13);
        segment(40, 43, 61, 65);
        segment(61, 43, 40, 65);
        segment(72, 40, 80, 40);
        segment(80, 40, 80, 48);
        segment(80, 48, 72, 54);
        segment(72, 54, 80, 54);
      case SubjectArt.code:
        rounded(14, 23, 72, 54, fill, 11);
        rounded(20, 29, 60, 42, pale, 7);
        segment(43, 40, 32, 50);
        segment(32, 50, 43, 60);
        segment(58, 40, 69, 50);
        segment(69, 50, 58, 60);
        segment(54, 37, 46, 63);
      case SubjectArt.language:
        rounded(15, 23, 57, 39, fill, 12);
        canvas.drawPath(
          Path()
            ..moveTo(24, 60)
            ..lineTo(24, 72)
            ..lineTo(38, 60)
            ..close(),
          fill,
        );
        rounded(38, 43, 48, 34, pale, 11);
        segment(48, 55, 74, 55);
        segment(48, 64, 65, 64);
        circle(26, 43, 3, pale);
        circle(36, 43, 3, pale);
        circle(46, 43, 3, pale);
      case SubjectArt.reading:
        rounded(18, 21, 62, 63, fill, 12);
        rounded(26, 25, 45, 54, pale, 8);
        segment(37, 41, 60, 41);
        segment(37, 51, 60, 51);
        segment(37, 61, 50, 61);
        canvas.drawPath(
          Path()
            ..moveTo(62, 25)
            ..lineTo(62, 43)
            ..lineTo(55, 38)
            ..lineTo(48, 43)
            ..lineTo(48, 25)
            ..close(),
          dark,
        );
      case SubjectArt.chemistry:
        final flask = Path()
          ..moveTo(39, 20)
          ..lineTo(39, 43)
          ..lineTo(20, 76)
          ..quadraticBezierTo(15, 86, 29, 86)
          ..lineTo(71, 86)
          ..quadraticBezierTo(85, 86, 80, 76)
          ..lineTo(61, 43)
          ..lineTo(61, 20);
        canvas.drawPath(flask, fill);
        canvas.drawPath(flask, stroke);
        segment(35, 20, 65, 20);
        segment(30, 63, 70, 63);
        circle(46, 74, 4, pale);
        circle(59, 69, 3, pale);
        circle(68, 31, 5, fill);
      case SubjectArt.biology:
        final rung = Paint()
          ..color = bright
          ..strokeWidth = 4.5
          ..strokeCap = StrokeCap.round;
        for (final y in [20.0, 28.0, 42.0, 50.0, 58.0, 72.0, 80.0]) {
          final dx = 22 * math.cos((y - 14) * 2 * math.pi / 72);
          canvas.drawLine(Offset(50 - dx, y), Offset(50 + dx, y), rung);
        }
        final first = Path()
          ..moveTo(28, 14)
          ..cubicTo(28, 32, 72, 32, 72, 50)
          ..cubicTo(72, 68, 28, 68, 28, 86);
        final second = Path()
          ..moveTo(72, 14)
          ..cubicTo(72, 32, 28, 32, 28, 50)
          ..cubicTo(28, 68, 72, 68, 72, 86);
        canvas.drawPath(first, stroke);
        canvas.drawPath(
          second,
          Paint()
            ..color = bright
            ..strokeWidth = 5.5
            ..strokeCap = StrokeCap.round
            ..style = PaintingStyle.stroke,
        );
      case SubjectArt.geometry:
        final triangle = Path()
          ..moveTo(18, 79)
          ..lineTo(50, 19)
          ..lineTo(82, 79)
          ..close();
        canvas.drawPath(triangle, fill);
        canvas.drawPath(triangle, stroke);
        segment(50, 19, 50, 79);
        segment(50, 69, 60, 69);
        segment(60, 69, 60, 79);
        circle(50, 19, 4, dark);
      case SubjectArt.history:
        final pediment = Path()
          ..moveTo(15, 36)
          ..lineTo(50, 16)
          ..lineTo(85, 36)
          ..close();
        canvas.drawPath(pediment, fill);
        canvas.drawPath(pediment, stroke);
        for (final x in [25.0, 43.0, 61.0]) {
          rounded(x, 42, 12, 31, fill, 3);
          segment(x + 6, 45, x + 6, 70);
        }
        segment(18, 79, 82, 79);
        segment(12, 86, 88, 86);
      case SubjectArt.art:
        canvas.drawOval(Rect.fromLTWH(13, 18, 73, 66), fill);
        canvas.drawOval(Rect.fromLTWH(13, 18, 73, 66), stroke);
        for (final p in [
          const Offset(32, 39),
          const Offset(49, 31),
          const Offset(65, 42),
          const Offset(30, 60),
        ]) {
          circle(p.dx, p.dy, 6, pale);
        }
        circle(64, 69, 9, pale);
      case SubjectArt.music:
        segment(39, 72, 39, 28);
        segment(39, 28, 75, 18);
        segment(75, 18, 75, 62);
        canvas.drawOval(const Rect.fromLTWH(20, 65, 24, 16), dark);
        canvas.drawOval(const Rect.fromLTWH(56, 55, 24, 16), dark);
        segment(40, 39, 75, 29);
      case SubjectArt.sports:
        const center = Offset(50, 50);
        const radius = 34.0;
        final ballWhite = Paint()..color = const Color(0xfffafafa);
        final ballPanels = Paint()..color = shade;
        final seams = Paint()
          ..color = shade
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round;
        Path panel(Offset origin, double r, double rotation) {
          final path = Path();
          for (var i = 0; i < 5; i++) {
            final angle = rotation + i * 2 * math.pi / 5;
            final point =
                origin + Offset(r * math.cos(angle), r * math.sin(angle));
            if (i == 0) {
              path.moveTo(point.dx, point.dy);
            } else {
              path.lineTo(point.dx, point.dy);
            }
          }
          return path..close();
        }
        canvas.save();
        canvas.clipPath(
          Path()..addOval(Rect.fromCircle(center: center, radius: radius)),
        );
        canvas.drawCircle(center, radius, ballWhite);
        canvas.drawPath(panel(center, 13, -math.pi / 2), ballPanels);
        for (var i = 0; i < 5; i++) {
          final angle = -math.pi / 2 + i * 2 * math.pi / 5;
          final direction = Offset(math.cos(angle), math.sin(angle));
          canvas.drawLine(
            center + direction * 13,
            center + direction * 33,
            seams,
          );
          canvas.drawPath(
            panel(center + direction * 34, 10, angle + math.pi),
            ballPanels,
          );
        }
        canvas.restore();
        canvas.drawCircle(
          center,
          radius,
          Paint()
            ..color = shade
            ..strokeWidth = 4
            ..style = PaintingStyle.stroke,
        );
      case SubjectArt.geography:
        const center = Offset(50, 50);
        const radius = 35.0;
        canvas.drawCircle(center, radius, pale);
        canvas.save();
        canvas.clipPath(
          Path()..addOval(Rect.fromCircle(center: center, radius: radius)),
        );
        // Simplified continents with recognizable silhouettes at thumbnail size.
        final americas = Path()
          ..moveTo(18, 23)
          ..lineTo(30, 17)
          ..lineTo(42, 21)
          ..lineTo(40, 29)
          ..lineTo(35, 34)
          ..lineTo(29, 36)
          ..lineTo(30, 42)
          ..lineTo(38, 46)
          ..lineTo(43, 51)
          ..lineTo(40, 57)
          ..lineTo(41, 63)
          ..lineTo(34, 78)
          ..lineTo(29, 82)
          ..lineTo(30, 68)
          ..lineTo(25, 57)
          ..lineTo(28, 50)
          ..lineTo(20, 43)
          ..lineTo(16, 35)
          ..close();
        final europeAsia = Path()
          ..moveTo(48, 24)
          ..lineTo(57, 19)
          ..lineTo(66, 20)
          ..lineTo(74, 15)
          ..lineTo(83, 25)
          ..lineTo(90, 33)
          ..lineTo(81, 37)
          ..lineTo(74, 35)
          ..lineTo(73, 43)
          ..lineTo(67, 45)
          ..lineTo(65, 39)
          ..lineTo(57, 40)
          ..lineTo(53, 34)
          ..lineTo(47, 36)
          ..lineTo(44, 30)
          ..close();
        final africa = Path()
          ..moveTo(47, 42)
          ..lineTo(57, 39)
          ..lineTo(66, 46)
          ..lineTo(62, 58)
          ..lineTo(56, 66)
          ..lineTo(51, 59)
          ..lineTo(48, 52)
          ..lineTo(43, 48)
          ..close();
        final australia = Path()
          ..moveTo(74, 65)
          ..lineTo(83, 60)
          ..lineTo(89, 66)
          ..lineTo(85, 73)
          ..lineTo(76, 72)
          ..close();
        for (final land in [americas, europeAsia, africa, australia]) {
          canvas.drawPath(land, dark);
        }
        canvas.restore();
        canvas.drawCircle(center, radius, stroke);
      case SubjectArt.general:
        rounded(19, 21, 60, 63, fill, 14);
        rounded(26, 27, 45, 51, pale, 8);
        segment(36, 40, 60, 40);
        segment(36, 51, 60, 51);
        segment(36, 62, 55, 62);
        circle(78, 23, 9, dark);
        circle(78, 23, 3, pale);
    }
  }

  @override
  bool shouldRepaint(SubjectIllustration old) =>
      old.art != art || old.shade != shade || old.bright != bright;
}
