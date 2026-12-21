import 'package:flutter/material.dart';

/// A small ink illustration for the profile, tinted with the current theme.
/// The waterline and silhouette share one coordinate system so this can also
/// be used in a miniature appearance preview.
class CampusVignette extends StatelessWidget {
  const CampusVignette({super.key, required this.ink, required this.dark});
  final Color ink;
  final bool dark;

  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: 200 / 144,
        child: CustomPaint(painter: _Lakeside(ink, dark)),
      );
}

class _Lakeside extends CustomPainter {
  const _Lakeside(this.ink, this.dark);
  final Color ink;
  final bool dark;

  Paint tint(double opacity) => Paint()..color = ink.withValues(alpha: opacity);
  Paint stroke(double opacity, double width) => tint(opacity)
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = width;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 200);
    final disk = Path()
      ..addOval(Rect.fromCircle(center: const Offset(97, 51), radius: 22));
    canvas.drawPath(
      dark
          ? Path.combine(
              PathOperation.difference,
              disk,
              Path()
                ..addOval(
                    Rect.fromCircle(center: const Offset(104, 43), radius: 20)))
          : disk,
      Paint()..color = dark ? const Color(0x8affdfad) : const Color(0x9cf6bc7c),
    );

    // Low hills beyond the lake.
    canvas.drawPath(
        Path()
          ..moveTo(4, 113)
          ..cubicTo(56, 110, 59, 75, 103, 83)
          ..cubicTo(141, 91, 153, 56, 200, 55)
          ..lineTo(200, 113)
          ..close(),
        tint(.08));
    canvas.drawPath(
        Path()
          ..moveTo(40, 113)
          ..quadraticBezierTo(71, 87, 104, 91)
          ..cubicTo(163, 98, 173, 77, 200, 76)
          ..lineTo(200, 113)
          ..close(),
        tint(.10));

    final breeze = stroke(.24, 1);
    for (final (x, y, length) in [
      (50.0, 61.0, 24.0),
      (62.0, 57.0, 23.0),
      (154.0, 38.0, 31.0),
      (166.0, 34.0, 24.0)
    ]) {
      canvas.drawLine(Offset(x, y), Offset(x + length, y), breeze);
    }
    for (final (x, y) in [(70.0, 35.0), (81.0, 31.0), (63.0, 29.0)]) {
      canvas.drawPath(
          Path()
            ..moveTo(x - 4, y - 1)
            ..quadraticBezierTo(x - 1, y - 1, x, y + 1)
            ..quadraticBezierTo(x + 1, y - 2, x + 4, y - 2),
          stroke(.46, 1));
    }

    // Each eave has a slight upturn. Short windows leave a paper highlight.
    final tower = tint(.68);
    const center = 132.0;
    canvas.drawLine(
        const Offset(center, 11), const Offset(center, 23), stroke(.72, 1.4));
    canvas.drawCircle(const Offset(center, 15), 1.5, tower);
    canvas.drawPath(
        Path()
          ..moveTo(center, 17)
          ..lineTo(center - 9, 25)
          ..lineTo(center + 9, 25)
          ..close(),
        tower);
    for (var level = 0; level < 13; level++) {
      final y = 25 + 6.05 * level;
      final r = 9.0 + .65 * level;
      canvas.drawPath(
          Path()
            ..moveTo(center - r, y - 1.5)
            ..quadraticBezierTo(center, y + 1, center + r, y - 1.5)
            ..lineTo(center + r - 3, y + 2)
            ..lineTo(center - r + 3, y + 2)
            ..close(),
          tower);
      final half = r - 4;
      final bottom = level == 12 ? 110.0 : y + 5.7;
      canvas.drawRect(
          Rect.fromLTRB(center - half, y + 2, center + half, bottom),
          tint(.43));
      for (final dx in [-.64, 0.0, .64]) {
        canvas.drawRect(
            Rect.fromLTRB(center + dx * half - 1, y + 2.4,
                center + dx * half + 1, bottom),
            tower);
      }
    }

    void evergreen(double x, double y, double h, double alpha) {
      final tree = Path()..moveTo(x, y - h);
      for (int i = 1; i < 4; i++) {
        final dy = y - h + h * i * .29;
        tree
          ..lineTo(x - h * (i + 1) * .064, dy)
          ..lineTo(x - h * i * .038, dy - .3);
      }
      tree
        ..lineTo(x, y)
        ..lineTo(x + h * .24, y - h * .13);
      for (int i = 2; i > 0; i--) {
        final dy = y - h + h * i * .29;
        tree
          ..lineTo(x + h * i * .044, dy)
          ..lineTo(x + h * (i + 1) * .064, dy);
      }
      canvas.drawPath(tree..close(), tint(alpha));
    }

    for (final (x, h) in [
      (74.0, 22.0),
      (83.0, 34.0),
      (92.0, 23.0),
      (107.0, 36.0),
      (145.0, 25.0),
      (153.0, 43.0),
      (167.0, 32.0),
      (181.0, 55.0),
      (195.0, 42.0)
    ]) {
      evergreen(x, 111, h, .34);
    }
    canvas.drawPath(
        Path()
          ..moveTo(40, 113)
          ..quadraticBezierTo(78, 109, 105, 105)
          ..quadraticBezierTo(121, 102, 148, 106)
          ..quadraticBezierTo(183, 102, 200, 92)
          ..lineTo(200, 113)
          ..close(),
        tint(.52));

    // Broken reflections are intentionally short at the left edge.
    canvas.drawLine(
        const Offset(24, 113), const Offset(200, 113), stroke(.35, 1));
    for (var i = 0; i < 8; i++) {
      final y = 116 + i * 3.8;
      final drift = i.isEven ? -3.0 : 5.0;
      canvas.drawLine(Offset(96 + i * 4 + drift, y),
          Offset(163 - i * 3 + drift, y), stroke(.30 - i * .026, 1.6));
      if (i.isEven) {
        canvas.drawLine(
            Offset(60 + i * 2, y), Offset(81 + i * 3, y), stroke(.16, 1));
        canvas.drawLine(
            Offset(165 + i * 3, y), Offset(191 + i * 2, y), stroke(.26, 1));
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Lakeside oldDelegate) =>
      oldDelegate.ink != ink || oldDelegate.dark != dark;
}
