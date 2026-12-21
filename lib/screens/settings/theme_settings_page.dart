import 'dart:math' as math;
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../providers/theme_provider.dart';
import '../../widgets/shuttle_theme.dart';
import 'settings_components.dart';

String themeModeTitle(ThemeMode mode, {bool wrap = false}) {
  return switch (mode) {
    ThemeMode.light => wrap ? '浅色\n模式' : '浅色模式',
    ThemeMode.dark => wrap ? '深色\n模式' : '深色模式',
    ThemeMode.system => wrap ? '跟随\n系统' : '跟随系统',
  };
}

// Earlier releases stored both the base Material swatch and its darker shade.
bool isSameColor(Color selected, Color color) =>
    selected == color ||
    (color is MaterialColor &&
        (selected == color.shade500 || selected == color.shade700));

const _swatches = <(Color, String)>[
  (pkuRed, '红色'),
  (Colors.purple, '紫色'),
  (Colors.green, '绿色'),
  (Colors.teal, '青绿'),
  (Colors.blue, '蓝色'),
  (Colors.cyan, '青色'),
  (Colors.yellow, '黄色'),
];

String? themeSwatchTitle(Color selected) {
  for (final (color, title) in _swatches) {
    if (isSameColor(selected, color)) return title;
  }
  return null;
}

class ThemeSettingsPage extends StatelessWidget {
  const ThemeSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final preferences = context.watch<ThemeProvider>();
    final light = shuttleTheme(preferences.selectedColor, Brightness.light);
    final dark = shuttleTheme(preferences.selectedColor, Brightness.dark);

    return SettingsLayout(
      title: '主题设置',
      onBack: () async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt('selectedMainPageIndex', 2);
        if (context.mounted && ModalRoute.of(context)?.isCurrent == true) {
          Navigator.maybePop(context);
        }
      },
      primary: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SettingsSectionTitle('外观'),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final mode in [
            ThemeMode.light,
            ThemeMode.dark,
            ThemeMode.system
          ])
            Expanded(
              child: _ModeChoice(
                mode: mode,
                light: light,
                dark: dark,
                selected: preferences.themeMode == mode,
                onTap: () {
                  HapticFeedback.selectionClick();
                  preferences.setThemeMode(mode);
                },
              ),
            ),
        ]),
      ]),
      secondary: SettingsSection(title: '主题颜色', children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          child: LayoutBuilder(builder: (context, bounds) {
            final minimum = math.max(
                62.0, MediaQuery.textScalerOf(context).scale(13) * 3 + 14);
            final columns = (bounds.maxWidth / minimum).floor().clamp(1, 4);
            return Wrap(
              runSpacing: 8,
              children: [
                for (final (color, name) in _swatches)
                  SizedBox(
                      width: bounds.maxWidth / columns,
                      child: _SwatchChoice(
                        color: color,
                        title: name,
                        selected: isSameColor(preferences.selectedColor, color),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          preferences.setSelectedColor(color);
                        },
                      )),
              ],
            );
          }),
        ),
      ]),
    );
  }
}

class _ModeChoice extends StatelessWidget {
  const _ModeChoice(
      {required this.mode,
      required this.selected,
      required this.onTap,
      required this.light,
      required this.dark});
  final ThemeMode mode;
  final bool selected;
  final VoidCallback onTap;
  final ThemeData light;
  final ThemeData dark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final label = themeModeTitle(mode);
    return Semantics(
      label: label,
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Column(children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 116),
              child: AspectRatio(
                aspectRatio: .74,
                child: AnimatedContainer(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    border: Border.all(
                        color: selected ? colors.primary : Colors.transparent,
                        width: 2),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: CustomPaint(
                      painter: _AppearancePainter(mode, light, dark)),
                ),
              ),
            ),
            const SizedBox(height: 9),
            LayoutBuilder(builder: (context, bounds) {
              final scaled = MediaQuery.textScalerOf(context).scale(14);
              final wrap = bounds.maxWidth < scaled * 4 + 2;
              return Text(themeModeTitle(mode, wrap: wrap),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: selected ? colors.primary : colors.onSurface,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ));
            }),
            const SizedBox(height: 8),
            Icon(
                selected
                    ? CupertinoIcons.check_mark_circled_solid
                    : CupertinoIcons.circle,
                size: 20,
                color: selected
                    ? colors.primary
                    : colors.onSurfaceVariant.withValues(alpha: .4)),
          ]),
        ),
      ),
    );
  }
}

class _SwatchChoice extends StatelessWidget {
  const _SwatchChoice(
      {required this.color,
      required this.title,
      required this.selected,
      required this.onTap});
  final Color color;
  final String title;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: title,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(children: [
            AnimatedContainer(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              height: 46,
              width: 46,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                    width: 2,
                    color: selected
                        ? theme.colorScheme.primary
                        : Colors.transparent),
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                    border: Border.all(
                        color:
                            theme.colorScheme.onSurface.withValues(alpha: .13),
                        width: .8)),
                child: selected
                    ? Icon(CupertinoIcons.check_mark,
                        size: 18,
                        color: color.computeLuminance() > .28
                            ? Colors.black
                            : Colors.white)
                    : null,
              ),
            ),
            const SizedBox(height: 5),
            Text(title,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected
                      ? theme.colorScheme.onSurface
                      : theme.colorScheme.onSurfaceVariant,
                )),
          ]),
        ),
      ),
    );
  }
}

/// The miniature route uses the actual light and dark palettes, so every
/// swatch previews both contrasts, even if the system appearance is fixed.
class _AppearancePainter extends CustomPainter {
  const _AppearancePainter(this.mode, this.light, this.dark);
  final ThemeMode mode;
  final ThemeData light;
  final ThemeData dark;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 92, size.height / 128);
    final bezel = RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, 92, 128), const Radius.circular(16));
    canvas.save();
    canvas.clipRRect(bezel);
    if (mode != ThemeMode.dark) _preview(canvas, light);
    if (mode != ThemeMode.light) {
      if (mode == ThemeMode.system) {
        canvas.clipRect(const Rect.fromLTRB(46, 0, 92, 128));
      }
      _preview(canvas, dark);
    }
    canvas.restore();
    canvas.drawRRect(
        bezel,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = const Color(0x28181e23));
    canvas.restore();
  }

  void _preview(Canvas canvas, ThemeData theme) {
    final colors = theme.colorScheme;
    final accent = colors.primary;
    void line(Offset start, Offset end, Color color, double width) {
      canvas.drawLine(
          start,
          end,
          Paint()
            ..color = color
            ..strokeCap = StrokeCap.round
            ..strokeWidth = width);
    }

    canvas.drawColor(theme.scaffoldBackgroundColor, BlendMode.src);
    canvas.drawRect(const Rect.fromLTWH(0, 0, 92, 84),
        Paint()..color = accent.withValues(alpha: .08));
    final street = Colors.white
        .withValues(alpha: theme.brightness == Brightness.dark ? .08 : .78);
    for (var i = -1; i < 5; i++) {
      line(Offset(-10, 12 + i * 18), Offset(96, i * 18 - 25), street, 2.4);
      line(Offset(i * 26 + 24, -8), Offset(i * 26 - 14, 86), street, 2.4);
    }
    final route = Path()
      ..moveTo(16, 57)
      ..lineTo(31, 51)
      ..quadraticBezierTo(36, 49, 38, 44)
      ..lineTo(41, 35)
      ..quadraticBezierTo(43, 31, 48, 29)
      ..lineTo(74, 20);
    canvas.drawPath(
        route,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5
          ..color = accent);
    for (final stop in [const Offset(16, 57), const Offset(74, 20)]) {
      canvas.drawCircle(stop, 5.4, Paint()..color = accent);
      canvas.drawCircle(stop, 2.6, Paint()..color = colors.surface);
    }
    line(const Offset(38, 7), const Offset(54, 7), colors.onSurface, 4);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(7, 69, 78, 48), const Radius.circular(10)),
        Paint()..color = colors.surface);
    line(const Offset(16, 79), const Offset(41, 79), colors.onSurface, 4);
    line(const Offset(16, 87), const Offset(53, 87),
        colors.onSurfaceVariant.withValues(alpha: .35), 3);
    line(const Offset(21, 103), const Offset(71, 103), accent, 12);
    line(const Offset(35, 123), const Offset(57, 123),
        colors.onSurface.withValues(alpha: .5), 2);
  }

  @override
  bool shouldRepaint(_AppearancePainter old) =>
      old.mode != mode ||
      old.light.colorScheme != light.colorScheme ||
      old.dark.colorScheme != dark.colorScheme;
}
