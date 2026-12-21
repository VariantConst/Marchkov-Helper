import 'dart:math' as math;
import 'package:flutter/material.dart';

/// A small two-ink campus print. Its horizon is kept below the report
/// typography so the scene can scale independently of Dynamic Type.
class CampusPanorama extends StatelessWidget {
  const CampusPanorama({super.key, this.wide = false});
  final bool wide;

  static Color paper(ColorScheme colors) =>
      Color.alphaBlend(colors.primary.withValues(alpha: .055), colors.surface);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ExcludeSemantics(
        child: AspectRatio(
            aspectRatio: wide ? 640 / 234 : 400 / 176,
            child: CustomPaint(
                painter: _Print(
                    colors.primary, paper(colors), colors.onSurface, wide))));
  }
}

class _Print extends CustomPainter {
  _Print(this.ink, this.paper, this.line, this.wide);
  final bool wide;
  final Color ink, paper, line;

  Color shade(double strength) => Color.lerp(paper, ink, strength)!;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    final left = wide ? 240.0 : 0.0;
    final top = wide ? 58.0 : 0.0;
    canvas.scale(size.width / (400 + left), size.height / (176 + top));
    canvas.translate(left, top);
    canvas.clipRect(Rect.fromLTRB(-left, -top, 400, 176));
    final brush = Paint();
    final pen = Paint()..strokeCap = StrokeCap.round;
    void fill(Path path, Color color) =>
        canvas.drawPath(path, brush..color = color);
    void rule(double x, double y, double end, Color color,
            [double weight = 1]) =>
        canvas.drawLine(
            Offset(x, y),
            Offset(end, y),
            pen
              ..color = color
              ..strokeWidth = weight);
    void rect(double x, double y, double width, double height, Color color,
            [double radius = 0]) =>
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromLTWH(x, y, width, height), Radius.circular(radius)),
            brush..color = color);
    void disc(double x, double y, double r, Color color) =>
        canvas.drawCircle(Offset(x, y), r, brush..color = color);

    // Dawn over the lake, ridges and distant treetops.
    final sun = Color.lerp(const Color(0xffffbc77), paper, .14)!;
    disc(271, 47, 32, sun);
    for (final cloud in [
      (206.0, 37.0, 45.0),
      (264.0, 52.0, 67.0),
      (293.0, 23.0, 29.0),
      (48.0, 32.0, 46.0),
      (119.0, 61.0, 45.0),
      (320.0, 64.0, 30.0)
    ]) {
      rule(cloud.$1, cloud.$2, cloud.$1 + cloud.$3, paper, 3);
      rule(cloud.$1 + 11, cloud.$2 + 4, cloud.$1 + cloud.$3 - 3, shade(.15));
    }
    fill(
        Path()
          ..moveTo(-2, 86)
          ..quadraticBezierTo(49, 61, 85, 71)
          ..cubicTo(150, 86, 163, 55, 201, 63)
          ..quadraticBezierTo(240, 73, 292, 56)
          ..quadraticBezierTo(360, 32, 402, 54)
          ..lineTo(402, 108)
          ..lineTo(-2, 108)
          ..close(),
        shade(.13));
    fill(
        Path()
          ..moveTo(-2, 72)
          ..cubicTo(51, 54, 124, 98, 176, 76)
          ..cubicTo(207, 65, 244, 83, 277, 80)
          ..cubicTo(342, 73, 365, 47, 402, 56)
          ..lineTo(402, 116)
          ..lineTo(-2, 116)
          ..close(),
        shade(.22));
    for (int i = 0; i < 75; i++) {
      final x = i * 5.55;
      final y = 93 - math.sin(i / 5) * 4;
      disc(x, y, 5 + (i * 11 % 7).toDouble(), shade(.34));
    }
    if (wide) {
      // Continue the shoreline below the text when the upper half of a
      // tabletop device becomes a panoramic canvas.
      fill(
          Path()
            ..moveTo(-left, 105)
            ..quadraticBezierTo(-168, 76, -94, 98)
            ..cubicTo(-60, 107, -30, 73, 3, 72)
            ..lineTo(3, 123)
            ..lineTo(-left, 123)
            ..close(),
          shade(.17));
      fill(
          Path()
            ..moveTo(-left, 107)
            ..quadraticBezierTo(-218, 94, -152, 103)
            ..quadraticBezierTo(-63, 116, 0, 97)
            ..lineTo(0, 124)
            ..lineTo(-left, 124)
            ..close(),
          shade(.27));
      rule(-185, 109, -158, shade(.41), 1.4);
      rule(-104, 113, -56, shade(.39));
    }
    // The pagoda. Each roof has a flared eave and a shaded lower face.
    canvas.save();
    canvas.translate(91, 94);
    rect(-.7, -91, 1.4, 16, shade(.94));
    for (int i = 0; i < 4; i++) {
      disc(0, -88 + i * 3, .9 + i * .44, shade(.9));
    }
    for (int i = 0; i < 11; i++) {
      final y = -74 + i * 7.25;
      final w = 8 + i * 1.15;
      rect(-w * .62, y + 2, w * 1.24, 9, shade(.61));
      rect(0, y + 2, w * .62, 9, shade(.43));
      rect(-.8, y + 4, 1.6, 3.5, shade(.87), .8);
      fill(
          Path()
            ..moveTo(-w, y)
            ..quadraticBezierTo(-w * .78, y + 2, -w * .49, y)
            ..lineTo(0, y - (i == 0 ? 7 : 2))
            ..lineTo(w * .49, y)
            ..quadraticBezierTo(w * .78, y + 2, w, y)
            ..lineTo(w * .74, y + 3)
            ..lineTo(-w * .74, y + 3)
            ..close(),
          shade(.92));
    }
    canvas.restore();

    // Shore, reflections and a low stone crossing.
    rect(0, 97, 400, 35, shade(.11));
    rule(0, 97, 400, shade(.48), 2);
    for (int i = 0; i < 8; i++) {
      final inset = math.cos(i * 7) * 12;
      rule(242 + inset, 99.0 + 3 * i, 286 - inset, paper, 1.5);
      rule(76 + inset * .8, 100.0 + 2.4 * i, 102 - inset * .7, shade(.34), 1.4);
      rule(156 + inset, 106.0 + 1.7 * i, 173 + inset, paper);
    }
    for (int i = 0; i < 3; i++) {
      final x = 140.0 + i * 14;
      final y = 41.0 - i * 4 + (i == 2 ? 5 : 0);
      fill(
          Path()
            ..moveTo(x, y)
            ..quadraticBezierTo(x + 3, y - 1, x + 5, y + 2)
            ..quadraticBezierTo(x + 7, y - 2, x + 11, y - 2)
            ..quadraticBezierTo(x + 6, y + 1, x + 5, y + 4)
            ..quadraticBezierTo(x + 4, y + 2, x, y)
            ..close(),
          shade(.76));
    }
    final leaves = shade(.74);
    for (final x in [-4.0, 18.0, 42.0, 355.0, 379.0, 404.0]) {
      final y = 76 + math.cos(x / 11) * 7;
      rect(x - 2, y, 4, 60, shade(.88));
      disc(x, y, 16, leaves);
      disc(x - 7, y + 9, 13, leaves);
      disc(x + 10, y + 8, 15, leaves);
      for (int i = 0; i < 6; i++) {
        final start = x - 16 + 6.2 * i;
        fill(
            Path()
              ..moveTo(start - 3, y + 9)
              ..quadraticBezierTo(
                  start - 3, y + 21, start + 3, y + 27 + i % 3 * 4)
              ..quadraticBezierTo(start - 2, y + 19, start + 3, y + 7)
              ..close(),
            leaves);
      }
    }
    rect(-left, 129, 400 + left, 47, shade(.44));
    rule(-left, 128, 400, shade(.72), 2);
    for (int i = wide ? -15 : 0; i < 27; i++) {
      rect(i * 16 - 6, 120, 1.5, 9, shade(.67));
    }
    rule(-left, 120, 400, shade(.67), 1.6);
    rect(-left, 146, 400 + left, 30, shade(.92));
    for (int i = wide ? -10 : 0; i < 17; i++) {
      rule(i * 26.0, 139, i * 26 + 12, shade(.14), 1.6);
    }

    // Coach, tinted glass, light and paired wheels.
    canvas.save();
    canvas.translate(177, 87);
    final deep = Color.lerp(ink, line, .58)!;
    rect(9, 48, 145, 4, shade(.73), 2);
    rect(24, 2, 61, 6, paper, 3);
    rect(2, 6, 151, 39, paper, 7);
    rect(2, 17, 151, 31, paper, 4);
    rect(2, 37, 151, 9, ink, 2);
    rect(5, 10, 145, 20, deep, 3);
    for (int i = 0; i < 7; i++) {
      final x = 7.0 + i * 18;
      rect(x, 12, 16, 16, shade(.74), 1);
      fill(
          Path()
            ..moveTo(x + 3, 12)
            ..lineTo(x + 11, 12)
            ..lineTo(x + 6, 28)
            ..lineTo(x, 28)
            ..close(),
          shade(.56));
    }
    rect(132, 10, 12, 35, deep, 1.5);
    rect(133, 12, 4, 29, shade(.56), 1);
    rect(139, 12, 4, 29, shade(.56), 1);
    rect(51, 34, 52, 1, shade(.49));
    rect(147, 37, 6, 4, sun, 1);
    rect(2, 35, 3, 5, sun, 1);
    for (final x in [29.0, 117.0]) {
      disc(x, 46, 9, paper);
      disc(x, 46, 8, deep);
      disc(x, 46, 4, paper);
      disc(x, 46, 1.5, ink);
    }
    canvas.restore();
    rule(-left, 145, 400, paper, 2);
    for (int i = wide ? -5 : 0; i < 8; i++) {
      final x = i * 58.0;
      fill(
          Path()
            ..moveTo(x - 10, 176)
            ..quadraticBezierTo(x + 14, 131, x + 38, 176)
            ..close(),
          shade(.45));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Print old) =>
      old.ink != ink ||
      old.paper != paper ||
      old.line != line ||
      old.wide != wide;
}
