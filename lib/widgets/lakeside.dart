import 'dart:math' as math;
import 'package:flutter/material.dart';

/// A small campus print. A single normalized drawing is shared by the
/// calendar masthead and the larger sign-in page, including night mode.
class Lakeside extends StatelessWidget {
  const Lakeside({super.key, this.paper});

  final Color? paper;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: AspectRatio(
          aspectRatio: 2.2,
          child: CustomPaint(
              painter: _CampusPrint(
                  theme.colorScheme.primary,
                  paper ?? theme.scaffoldBackgroundColor,
                  theme.brightness == Brightness.dark)),
        ),
      ),
    );
  }
}

class _CampusPrint extends CustomPainter {
  const _CampusPrint(this.accent, this.canvasColor, this.night);
  final Color accent;
  final Color canvasColor;
  final bool night;

  @override
  void paint(Canvas canvas, Size size) {
    const sky = Rect.fromLTWH(0, 0, 440, 200);
    canvas.scale(size.width / sky.width, size.height / sky.height);
    canvas.clipRect(sky);
    Color tone(Color c, double t) => Color.lerp(canvasColor, c, t)!;
    final slate = night ? const Color(0xff9fb7d5) : const Color(0xff4b6974);
    final pine = night ? const Color(0xff588985) : const Color(0xff265151);
    final ochre = night ? const Color(0xffdfaa71) : const Color(0xffe69542);
    final sun = night ? const Color(0xffffe6b3) : const Color(0xfffaac6e);
    final lacquer =
        Color.lerp(accent, const Color(0xff6d2633), night ? .52 : .18)!;
    final facade = night ? const Color(0xffa98b77) : const Color(0xffcc8d67);
    final ink = night ? const Color(0xff293644) : const Color(0xff273642);
    final light = night ? const Color(0xfffee2a2) : const Color(0xffffedc7);
    final brush = Paint();
    void fill(Path path, Color color) => canvas.drawPath(
        path,
        brush
          ..style = PaintingStyle.fill
          ..color = color);
    void disk(double x, double y, double r, Color c) => canvas.drawCircle(
        Offset(x, y),
        r,
        brush
          ..style = PaintingStyle.fill
          ..color = c);
    void block(double x, double y, double w, double h, Color c) =>
        canvas.drawRect(
            Rect.fromLTWH(x, y, w, h),
            brush
              ..style = PaintingStyle.fill
              ..color = c);
    void line(double x, double y, double u, double v, Color c,
            [double width = 1]) =>
        canvas.drawLine(
            Offset(x, y),
            Offset(u, v),
            brush
              ..color = c
              ..strokeWidth = width
              ..strokeCap = StrokeCap.round);
    void outline(Path p, Color c, double width) => canvas.drawPath(
        p,
        brush
          ..color = c
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round);

    // Open vignette at both ends, with the sky bleeding into the page.
    canvas.drawRect(
        sky,
        Paint()
          ..shader = RadialGradient(
                  center: const Alignment(.13, .08),
                  radius: .52,
                  colors: [tone(night ? slate : sun, .29), canvasColor])
              .createShader(sky));
    disk(227, 68, 39, sun);
    if (night) {
      disk(215, 56, 32, tone(slate, .215));
      for (final dot in [
        (157.0, 44.0),
        (365.0, 57.0),
        (342.0, 17.0),
        (202.0, 18.0),
        (102.0, 75.0)
      ]) {
        disk(dot.$1, dot.$2, 1.6, light);
      }
    }
    for (final strip in [
      (142.0, 65.0, 64.0),
      (181.0, 69.0, 39.0),
      (227.0, 83.0, 84.0),
      (127.0, 82.0, 26.0)
    ]) {
      line(strip.$1, strip.$2, strip.$1 + strip.$3, strip.$2,
          canvasColor.withValues(alpha: .73), 2.8);
    }
    for (final bird in [
      (119.0, 52.0, 8.0),
      (142.0, 42.0, 5.5),
      (159.0, 54.0, 4.0)
    ]) {
      final (x, y, w) = bird;
      outline(
          Path()
            ..moveTo(x - w, y - 2)
            ..quadraticBezierTo(x - 2, y - 2, x, y + 2)
            ..quadraticBezierTo(x + 2, y - 3, x + w, y - 4),
          tone(slate, .94),
          1.7);
    }
    // Two receding ridges. Avoid a flat baseline between the trees.
    fill(
        Path()
          ..moveTo(12, 147)
          ..quadraticBezierTo(72, 109, 94, 114)
          ..cubicTo(117, 120, 135, 99, 160, 94)
          ..quadraticBezierTo(172, 91, 187, 98)
          ..cubicTo(225, 123, 249, 89, 276, 86)
          ..quadraticBezierTo(308, 70, 329, 82)
          ..cubicTo(361, 72, 374, 104, 399, 108)
          ..lineTo(440, 145)
          ..close(),
        tone(slate, .18));
    fill(
        Path()
          ..moveTo(0, 158)
          ..quadraticBezierTo(46, 116, 75, 120)
          ..cubicTo(140, 138, 136, 101, 204, 109)
          ..quadraticBezierTo(281, 129, 345, 101)
          ..quadraticBezierTo(420, 105, 440, 148)
          ..lineTo(431, 168)
          ..close(),
        tone(pine, .3));

    // Brick pagoda. Each eave gets its own taper, lit fascia and window.
    canvas.save();
    canvas.translate(298, 0);
    line(0, 8, 0, 31, ink, 1.8);
    for (int i = 0; i < 4; i++) {
      disk(0, 14.0 + i * 3, 1.35 + i * .34, facade);
    }
    fill(
        Path()
          ..moveTo(0, 21)
          ..quadraticBezierTo(2, 29, 14, 33)
          ..lineTo(-14, 33)
          ..quadraticBezierTo(-2, 29, 0, 21),
        ink);
    for (int i = 0; i < 13; i++) {
      final y = 32 + i * 6.8 + i * i * .105;
      final w = 10.2 + i * .94;
      final h = i == 12 ? 26.0 : 10.8;
      block(-w, y, w * 2, h, facade);
      block(w * .23, y, w * .77, h, Color.lerp(ink, facade, .36)!);
      block(-w + 1, y, 1.5, h, light.withValues(alpha: .8));
      block(-w * .53, y + 3, w * .17, 4, night && i % 3 == 1 ? light : ink);
      block(w * .43, y + 3, w * .14, 4, night && i % 3 == 2 ? light : ink);
      fill(
          Path()
            ..moveTo(-w - 5, y - 1)
            ..quadraticBezierTo(0, y + 1, w + 5, y - 1)
            ..lineTo(w, y + 2)
            ..lineTo(-w, y + 2)
            ..close(),
          ink);
      line(-w - 4, y - 1, w + 4, y - 1, tone(ochre, .86), .9);
    }
    canvas.restore();

    // A deliberately fixed seed keeps the foliage stable across rebuilds.
    final random = math.Random(1898);
    void tree(double x, double ground, double r, Color c) {
      final y = ground - r * 1.30;
      disk(x, y, r * .93, c);
      for (int i = 0; i < 10; i++) {
        final a = i * math.pi / 5;
        final l = r * (.61 + .17 * random.nextDouble());
        disk(x + l * math.cos(a), y + l * math.sin(a),
            r * (.21 + random.nextDouble() * .24), c);
      }
      line(x, ground, x - .6, y - 2, ink, 1.6);
      line(x, y + r * .58, x - r * .43, y, ink, 1);
      line(x, y + r * .36, x + r * .31, y - r * .23, ink, 1);
    }

    for (int i = 0; i < 26; i++) {
      tree(16.0 + i * 16, 156, 6 + random.nextDouble() * 15,
          tone(i % 4 == 0 ? ochre : pine, .35 + random.nextDouble() * .42));
    }
    tree(335, 150, 28, tone(ochre, .92));
    tree(368, 158, 34, tone(pine, .85));
    tree(402, 156, 22, tone(pine, .57));
    tree(102, 151, 26, tone(ochre, .95));
    tree(66, 151, 22, tone(pine, .72));

    // Arched causeway and water.
    final bridge = Path()
      ..moveTo(0, 153)
      ..lineTo(87, 148)
      ..quadraticBezierTo(213, 130, 340, 146)
      ..lineTo(440, 152)
      ..lineTo(440, 164)
      ..lineTo(283, 164)
      ..cubicTo(271, 141, 218, 140, 207, 164)
      ..lineTo(191, 164)
      ..cubicTo(185, 145, 139, 145, 131, 164)
      ..lineTo(0, 164)
      ..close();
    fill(bridge, tone(slate, .72));
    outline(
        Path()
          ..moveTo(44, 152)
          ..quadraticBezierTo(224, 124, 393, 152),
        ink,
        3);
    for (final ripple in [
      (60.0, 167.0, 86.0),
      (259.0, 168.0, 143.0),
      (128.0, 175.0, 78.0),
      (214.0, 173.0, 99.0),
      (255.0, 180.0, 89.0),
      (90.0, 182.0, 51.0),
      (183.0, 187.0, 114.0),
      (201.0, 193.0, 51.0)
    ]) {
      final (x, y, l) = ripple;
      line(x, y, x + l, y, tone(y > 180 ? slate : pine, .24), 2);
    }
    line(181, 169, 235, 169, tone(sun, .82), 2.6);
    line(204, 178, 251, 178, tone(sun, .7), 2.4);
    // A cream coach in the active livery.
    canvas.save();
    canvas.translate(132, 93);
    canvas.rotate(-.023);
    block(23, -2, 65, 4, tone(slate, .95));
    final coach = Path()
      ..moveTo(0, 38)
      ..lineTo(0, 6)
      ..quadraticBezierTo(0, 0, 7, 0)
      ..lineTo(108, 0)
      ..quadraticBezierTo(119, 0, 122, 8)
      ..lineTo(128, 25)
      ..lineTo(128, 42)
      ..lineTo(0, 42)
      ..close();
    fill(coach, const Color(0xfff8ebd3));
    canvas.save();
    canvas.clipPath(coach);
    block(0, 2.5, 129, 22, ink);
    block(0, 28, 129, 14, lacquer);
    for (int i = 0; i < 7; i++) {
      block(3.0 + i * 15, 6, 12.9, 15, tone(slate, .73));
      block(3.0 + i * 15, 6, 12.9, 2, night ? light : const Color(0xffd7e3dd));
    }
    fill(
        Path()
          ..moveTo(109, 5)
          ..lineTo(122, 5)
          ..lineTo(129, 22)
          ..lineTo(109, 22)
          ..close(),
        slate);
    for (final x in [33.0, 93.0]) {
      block(x, 5, 13, 35, ink);
      block(x + 2, 7, 9, 26, slate);
      block(x + 6, 6, 1, 33, ink);
    }
    line(3, 32, 24, 32, light, 1.7);
    line(48, 32, 78, 32, light, 1.7);
    block(120, 30, 7, 4, light);
    canvas.restore();
    outline(coach, ink, 1.3);
    for (final x in [19.0, 82.0, 113.0]) {
      disk(x, 41, 7.1, ink);
      disk(x, 41, 3.7, const Color(0xffe3dbcb));
      disk(x, 41, 1.7, slate);
    }
    canvas.restore();
    tree(34, 165, 13, tone(pine, .9));
    tree(388, 165, 15, tone(ochre, .96));
    // Keep both ends soft on every theme, without a filtered layer.
    canvas.drawRect(
        sky,
        Paint()
          ..shader = LinearGradient(stops: const [
            0,
            .22,
            .81,
            1
          ], colors: [
            canvasColor,
            canvasColor.withAlpha(0),
            canvasColor.withAlpha(0),
            canvasColor
          ]).createShader(sky));
  }

  @override
  bool shouldRepaint(_CampusPrint old) =>
      old.accent != accent ||
      old.night != night ||
      old.canvasColor != canvasColor;
}
