import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _pkuRedArgb = 0xff8c0000;
const pkuRed = Color(_pkuRedArgb);

SystemUiOverlayStyle shuttleOverlay(ThemeData theme) {
  final icons =
      theme.brightness == Brightness.dark ? Brightness.light : Brightness.dark;
  return SystemUiOverlayStyle(
    // iOS expects the background brightness. Android expects the icon color.
    statusBarBrightness: theme.brightness,
    statusBarIconBrightness: icons,
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: theme.scaffoldBackgroundColor,
    systemNavigationBarIconBrightness: icons,
  );
}

// Android CI uses Flutter 3.27.4, iOS builds use the current Flutter SDK.
int argb32(Color color) {
  // ignore: deprecated_member_use
  return color.value;
}

/// Pairs are chosen for legible labels on paper and on charcoal. Stored
/// swatch values are never migrated; an existing theme remains selected.
// Light ink, dark ink, dark-mode fill for a white UIKit action title.
const _inks = <int, (int, int, int)>{
  _pkuRedArgb: (0xff991e2a, 0xffff9e9c, 0xffbb3041),
  0xff9c27b0: (0xff7544bd, 0xffc9adff, 0xff8549c8),
  0xff4caf50: (0xff276c40, 0xff91daa3, 0xff277844),
  0xff009688: (0xff006f66, 0xff7edacf, 0xff05796b),
  0xff2196f3: (0xff175ad6, 0xff9abfff, 0xff2164d8),
  0xff00bcd4: (0xff006d89, 0xff75d9f2, 0xff007590),
  0xffffeb3b: (0xff8b5b04, 0xffffcf69, 0xff996405),
};

// A prominent glass button can enforce a white title even when a dark
// foreground is requested. Keep the button legible with either UIKit style.
Color prominentGlassFill(Color primary) {
  final value = argb32(primary);
  for (final palette in _inks.values) {
    if (palette.$2 == value) return Color(palette.$3);
  }
  return primary.computeLuminance() > .18 ? const Color(0xff2164d8) : primary;
}

ThemeData shuttleTheme(Color seed, Brightness brightness,
    {String? fontFamily}) {
  final dark = brightness == Brightness.dark;
  final pair = _inks[argb32(seed)];
  final system = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
  final accent =
      pair == null ? system.primary : Color(dark ? pair.$2 : pair.$1);
  final ink = dark ? const Color(0xfff2f3f4) : const Color(0xff192027);
  final muted = dark ? const Color(0xffb6bcc2) : const Color(0xff60676f);
  final paper = dark ? const Color(0xff1c1f23) : Colors.white;
  final canvas = dark ? const Color(0xff101214) : const Color(0xfff6f6f3);
  final hairline = dark ? const Color(0xff34383e) : const Color(0xffe4e5e4);
  final contrast = dark ? const Color(0xff111820) : Colors.white;
  final secondary = switch (argb32(seed)) {
    0xff009688 ||
    0xff4caf50 ||
    0xff00bcd4 =>
      dark ? const Color(0xffffc181) : const Color(0xff915011),
    _ => dark ? const Color(0xff7dd9c2) : const Color(0xff007661),
  };
  final scheme = system.copyWith(
    primary: accent,
    onPrimary: contrast,
    primaryContainer: Color.lerp(paper, accent, dark ? .19 : .10),
    onPrimaryContainer: Color.lerp(accent, ink, .22),
    secondary: secondary,
    onSecondary: contrast,
    secondaryContainer: Color.lerp(paper, secondary, dark ? .20 : .10),
    onSecondaryContainer: Color.lerp(secondary, ink, .28),
    surface: paper,
    surfaceTint: Colors.transparent,
    onSurface: ink,
    surfaceDim: Color.lerp(canvas, ink, .06),
    surfaceBright: dark ? const Color(0xff393c40) : Colors.white,
    surfaceContainerLowest: dark ? const Color(0xff0c0d10) : Colors.white,
    surfaceContainerLow: Color.lerp(paper, ink, .025),
    surfaceContainer: Color.lerp(paper, ink, .046),
    surfaceContainerHigh: Color.lerp(paper, ink, .067),
    surfaceContainerHighest: Color.lerp(paper, ink, .089),
    onSurfaceVariant: muted,
    outlineVariant: hairline,
    outline: Color.lerp(muted, paper, .27),
    error: dark ? const Color(0xffffac91) : const Color(0xffba3329),
    inverseSurface: ink,
    onInverseSurface: canvas,
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: canvas,
    fontFamily: fontFamily,
    dividerColor: hairline,
    splashFactory: InkRipple.splashFactory,
  );
  final text = base.textTheme;
  TextStyle style(double size, FontWeight weight, double height,
          [double spacing = 0]) =>
      text.bodyMedium!.copyWith(
          fontSize: size,
          fontWeight: weight,
          color: ink,
          letterSpacing: spacing,
          height: height);

  final title = style(20, FontWeight.w700, 1.32, -.25);
  return base.copyWith(
    textTheme: text.copyWith(
      headlineLarge: style(32, FontWeight.w800, 1.22, -.85),
      headlineMedium: style(27, FontWeight.w700, 1.24, -.55),
      headlineSmall: style(24, FontWeight.w700, 1.28, -.35),
      titleLarge: title,
      titleMedium: style(17, FontWeight.w600, 1.33, -.14),
      titleSmall: style(15, FontWeight.w600, 1.36),
      bodyLarge: style(16, FontWeight.w400, 1.46),
      bodyMedium: style(14, FontWeight.w400, 1.44),
      bodySmall: style(12, FontWeight.w400, 1.46),
      labelLarge: style(15, FontWeight.w600, 1.3),
      labelMedium: style(13, FontWeight.w500, 1.36),
      labelSmall: style(11, FontWeight.w500, 1.3),
    ),
    appBarTheme: base.appBarTheme.copyWith(
      backgroundColor: canvas,
      foregroundColor: ink,
      titleTextStyle: title.copyWith(fontSize: 18),
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: base.cardTheme.copyWith(
      color: paper,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    dividerTheme: DividerThemeData(space: 1, thickness: 0.7, color: hairline),
    inputDecorationTheme: base.inputDecorationTheme.copyWith(
      filled: true,
      fillColor: paper,
      labelStyle: TextStyle(color: muted, fontSize: 15),
      contentPadding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: hairline)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: accent, width: 1.5)),
    ),
    bottomSheetTheme: base.bottomSheetTheme.copyWith(
        backgroundColor: paper,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(30)))),
    snackBarTheme: base.snackBarTheme.copyWith(
        behavior: SnackBarBehavior.floating,
        backgroundColor: ink,
        contentTextStyle:
            style(14, FontWeight.w500, 1.44).copyWith(color: canvas),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
    bottomNavigationBarTheme: base.bottomNavigationBarTheme.copyWith(
        elevation: 0,
        backgroundColor: paper,
        selectedLabelStyle:
            const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
    navigationRailTheme: base.navigationRailTheme.copyWith(
        backgroundColor: canvas,
        indicatorColor: scheme.primaryContainer,
        selectedIconTheme: IconThemeData(color: accent)),
  );
}
