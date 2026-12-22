import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marchkov_helper/screens/ride/ride_board.dart';
import 'package:marchkov_helper/screens/ride/ride_button.dart';
import 'package:marchkov_helper/screens/ride/ride_card.dart';
import 'package:marchkov_helper/widgets/display_division.dart';
import 'package:marchkov_helper/widgets/shuttle_theme.dart';
import 'package:qr_flutter/qr_flutter.dart';

const _inner = Size(669, 951);
const _outer = Size(466, 678);
const _hinge = Rect.fromLTRB(0, 455.5, 669, 495.5);
const _pass = {
  'date': '2080-06-01',
  'departureTime': '08:15',
  'routeName': '200号校区→新燕园校区→西二旗→肖家河→燕园校区',
  'codeType': '乘车码',
  'qrCode': 'offline-1',
  'period': '64',
};

// Reproduce the scene after MainNavigation has reserved the native bar.
// In particular, portrait has the same screen size with and without a fold.
Future<void> _show(WidgetTester t, Widget board, Size size,
    {Rect? fold, double scale = 2.5}) async {
  t.view.physicalSize = size;
  final (bounds, padding) = switch (size) {
    _inner => (
        const Rect.fromLTWH(0, 0, 669, 849),
        const EdgeInsets.only(top: 82)
      ),
    _outer => (
        const Rect.fromLTWH(0, 0, 382, 678),
        const EdgeInsets.only(bottom: 34)
      ),
    _ => (
        Offset.zero & Size(size.width, size.height - 78),
        const EdgeInsets.only(top: 20)
      )
  };
  await t.pumpWidget(MaterialApp(
      theme: shuttleTheme(Colors.yellow, Brightness.dark),
      home: MediaQuery(
          data: MediaQueryData(
              size: size,
              padding: padding,
              viewPadding: padding,
              highContrast: true,
              boldText: true,
              textScaler: TextScaler.linear(scale),
              displayFeatures: [
                if (fold != null)
                  ui.DisplayFeature(
                      bounds: fold,
                      type: ui.DisplayFeatureType.fold,
                      state: ui.DisplayFeatureState.postureHalfOpened)
              ]),
          child: Stack(children: [
            Positioned.fromRect(
                rect: bounds,
                child: ShuttleViewport(bounds: bounds, child: board))
          ]))));
  await t.pumpAndSettle();
  expect(t.takeException(), isNull, reason: '$size $fold');
  final safe = padding.deflateRect(bounds);
  _checkCode(
      t, Rect.fromPoints(safe.topLeft, fold?.topRight ?? safe.bottomRight));
}

void _checkCode(WidgetTester t, Rect safe) {
  final qr = find.byType(QrImageView);
  final active = find.ancestor(of: qr, matching: find.byType(RideCard));
  for (final label in ['200号始发', '始发后约 20 分钟', '西二旗 · 肖家河']) {
    expect(find.descendant(of: active, matching: find.textContaining(label)),
        findsOneWidget);
  }
  final image = t.widget<QrImageView>(qr);
  final paint = find.descendant(
      of: qr,
      matching: find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is QrPainter));
  final ink = t.getRect(paint);
  // Include the four-module quiet zone, not just the dark modules.
  final ticket = t.widget<RideCard>(active);
  final code = QrValidator.validate(
          data: ticket.cardState['qrCode'],
          version: image.version,
          errorCorrectionLevel: image.errorCorrectionLevel)
      .qrCode!;
  final scan = ink.inflate(4 * ink.width / code.moduleCount);
  expect(safe.intersect(scan), scan, reason: 'Scan area $scan outside $safe');
  for (final edge in [Alignment.topLeft, Alignment.bottomRight]) {
    expect(qr.hitTestable(at: edge * .98), findsOneWidget);
  }
  for (final color in [image.eyeStyle.color, image.dataModuleStyle.color]) {
    final contrast = (image.backgroundColor.computeLuminance() + .05) /
        (color!.computeLuminance() + .05);
    expect(contrast, greaterThanOrEqualTo(7));
  }
}

void main() {
  testWidgets('the expanded pickup note stays outside the scan area',
      (t) async {
    addTearDown(t.view.reset);
    t.view.devicePixelRatio = 1;
    const book = Rect.fromLTRB(455.5, 0, 495.5, 669);
    for (final (size, fold) in [
      (const Size(320, 568), null),
      (_inner, _hinge),
      (const Size(951, 669), book),
    ]) {
      t.view.physicalSize = size;
      await t.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: const TextScaler.linear(2.5),
            displayFeatures: [
              if (fold != null)
                ui.DisplayFeature(
                  bounds: fold,
                  type: ui.DisplayFeatureType.fold,
                  state: ui.DisplayFeatureState.postureHalfOpened,
                ),
            ],
          ),
          child: SafariStyleQRCodePage(
            qrCode: 'offline',
            routeName: _pass['routeName']!,
            departureTime: '08:15',
            departureDate: '2080-06-01',
          ),
        ),
      ));
      await t.pumpAndSettle();
      final qr = find.byType(QrImageView);
      final rect = t.getRect(qr);
      expect(rect.size, const Size.square(250));
      for (final edge in [Alignment.topLeft, Alignment.bottomRight]) {
        expect(qr.hitTestable(at: edge * .98), findsOneWidget,
            reason: '$size: $rect');
      }
      if (fold == book) expect(rect.left, greaterThan(book.right));
      if (fold == _hinge) expect(rect.bottom, lessThan(_hinge.top));
      final note = find.textContaining('预计晚约 20 分钟到达新燕园');
      expect(note, findsOneWidget);
      expect(t.getRect(note).overlaps(rect), isFalse);
      expect(t.takeException(), isNull);
    }
  });

  testWidgets(
      'active ticket and scan area survive portrait fold changes and closing',
      (t) async {
    addTearDown(t.view.reset);
    t.view.devicePixelRatio = 1;
    final selected = <int>[];
    final cancelled = <int>[];
    RideBoard board() => RideBoard(
            cards: [
              _pass,
              {..._pass, 'qrCode': 'offline-2', 'period': '65'}
            ],
            onSelect: selected.add,
            onCancelReservation: cancelled.add,
            onRefresh: () async {},
            onToggleBrightness: () {});
    await _show(t, board(), _inner);
    await t.drag(find.byType(QrImageView), const Offset(-500, 0));
    await t.pumpAndSettle();
    for (final (size, fold) in [
      (_inner, _hinge),
      (_inner, null),
      (_outer, null),
      (_inner, _hinge)
    ]) {
      await _show(t, board(), size, fold: fold);
      expect(selected, [1]);
      expect(cancelled, isEmpty);
    }
    final action = find.byType(RideButton);
    final scan = t.getRect(find.byType(QrImageView));
    await t.ensureVisible(action);
    await t.pumpAndSettle();
    // Scrolling the lower pane must not move the code above the crease.
    expect(t.getRect(find.byType(QrImageView)), scan);
    expect(t.getRect(action).top, greaterThanOrEqualTo(_hinge.bottom));
    await t.tap(action);
    expect(cancelled, [1]);
  });

  testWidgets(
      'small-screen large type leaves a complete high-contrast scan area',
      (t) async {
    addTearDown(t.view.reset);
    t.view.devicePixelRatio = 1;
    for (final size in const [Size(320, 568), Size(375, 667), Size(360, 640)]) {
      for (final scale in [1.0, 2.5]) {
        await _show(t, const RideBoard(cards: [_pass]), size, scale: scale);
      }
    }
  });
}
