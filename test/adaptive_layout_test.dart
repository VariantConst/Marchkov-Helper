import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marchkov_helper/models/ride_info.dart';
import 'package:marchkov_helper/screens/login/login_page.dart';
import 'package:marchkov_helper/screens/main/main_navigation.dart';
import 'package:marchkov_helper/screens/reservation/bus_list.dart';
import 'package:marchkov_helper/screens/reservation/reservation_calendar.dart';
import 'package:marchkov_helper/screens/ride/ride_card.dart';
import 'package:marchkov_helper/screens/visualization/checked_in_reserved_pie_chart.dart';
import 'package:marchkov_helper/screens/visualization/ride_calendar_card.dart';
import 'package:marchkov_helper/widgets/calendar_layout.dart';
import 'package:marchkov_helper/widgets/display_division.dart';
import 'package:marchkov_helper/widgets/lakeside.dart';
import 'package:qr_flutter/qr_flutter.dart';

const folded = Size(466, 678);
const open = Size(951, 669);
const sizes = [
  folded,
  Size(678, 466),
  open,
  Size(669, 951),
  Size(890, 626),
  Size(390, 844),
  Size(320, 520),
  folded,
];

Future<void> resize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  final insets = size.width > size.height
      ? const FakeViewPadding(right: 62, bottom: 20)
      : const FakeViewPadding(top: 60, bottom: 28);
  tester.view.padding = insets;
  tester.view.viewPadding = insets;
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 330));
  expect(tester.takeException(), isNull, reason: '$size');
}

Future<void> start(WidgetTester tester, Widget page) async {
  addTearDown(tester.view.reset);
  tester.view.devicePixelRatio = 1;
  await resize(tester, folded);
  await tester.pumpWidget(MaterialApp(home: page));
}

void main() {
  testWidgets(
      'Duo keeps the focused form clear of a horizontal fold and keyboard',
      (tester) async {
    await start(tester, LoginPage());
    final field = find.byType(EditableText).first;
    await tester.enterText(field, 'sample');
    final edit = tester.state<EditableTextState>(field);
    tester.view.physicalSize = const Size(669, 951);
    tester.view.viewPadding = const FakeViewPadding(top: 82, bottom: 34);
    tester.view.padding = const FakeViewPadding(top: 82);
    tester.view.displayFeatures = [
      const ui.DisplayFeature(
        bounds: Rect.fromLTRB(0, 455.5, 669, 495.5),
        type: ui.DisplayFeatureType.fold,
        state: ui.DisplayFeatureState.postureHalfOpened,
      )
    ];
    for (final height in [0.0, 180.0, 320.0, 412.0, 0.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: height);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final bounds = tester.getRect(find.byType(Form));
      if (height == 0) {
        expect(bounds.top, greaterThanOrEqualTo(495.5));
      } else {
        expect(bounds.bottom, lessThanOrEqualTo(455.5));
      }
      expect(tester.state(field), same(edit));
      expect(edit.widget.controller.text, 'sample');
      expect(edit.widget.focusNode.hasFocus, isTrue);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('a short keyboard viewport prioritizes sign-in over scenery',
      (tester) async {
    await start(tester, LoginPage());
    expect(find.byType(Lakeside), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pump();
    expect(find.byType(Lakeside), findsNothing);
    expect(find.byType(EditableText), findsNWidgets(2));
  });

  testWidgets('login keeps focus and input across changing widths and keyboard',
      (tester) async {
    await start(tester, LoginPage());
    final field = find.byType(EditableText).first;
    await tester.enterText(field, 'sample');
    final state = tester.state<EditableTextState>(field);
    for (final size in sizes) {
      tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      await resize(tester, size);
      expect(tester.state(field), same(state));
      expect(state.widget.controller.text, 'sample');
      expect(state.widget.focusNode.hasFocus, isTrue);
      if (size == open) {
        expect(tester.getCenter(field).dx, greaterThan(size.width / 2));
      }
    }
  });

  testWidgets('calendar, schedule and navigation resize without remounting',
      (tester) async {
    final date = DateTime.now();
    final day = DateTime(date.year, date.month, date.day + 1);
    DateTime selected = date;
    int taps = 0;
    await start(
        tester,
        MainNavigation(
          index: 1,
          onSelect: (_) => taps++,
          child: StatefulBuilder(builder: (context, update) {
            return CalendarLayout(
              controls: Padding(
                padding: const EdgeInsets.all(36),
                child: ReservationCalendar(
                  focusedDay: selected,
                  selectedDay: selected,
                  onDaySelected: (day, _) => update(() => selected = day),
                ),
              ),
              schedule: BusList(
                filteredBusList: [
                  // All four directions, with all three dayparts, keep the list
                  // scrollable even when several trips fit on a single line.
                  for (int i = 0; i < 36; i++)
                    {
                      'route_name': const [
                        '新燕园校区→燕园校区',
                        '燕园校区→新燕园校区',
                        '200号校区→新燕园校区',
                        '新燕园校区→200号校区'
                      ][i ~/ 9],
                      'bus_id': i,
                      'abscissa': '2026-12-20',
                      'yaxis':
                          '${const ["08", "15", "19"][(i % 9) ~/ 3]}:${i + 10}'
                    },
                ],
                onBusCardTap: (_) => taps++,
                showBusDetails: (_) {},
                reservedBuses: const {},
                buttonCooldowns: const {},
              ),
            );
          }),
        ));
    final state = tester.state(find.byType(StatefulBuilder).last);
    await tester.tap(find.text('${day.day}').first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(selected.day, day.day);
    final list = find
        .descendant(of: find.byType(BusList), matching: find.byType(Scrollable))
        .first;
    final listState = tester.state<ScrollableState>(list);
    listState.position.jumpTo(40);
    for (final size in sizes) {
      await resize(tester, size);
      expect(tester.state(find.byType(StatefulBuilder).last), same(state));
      expect(tester.state(list), same(listState));
      expect(listState.position.pixels, 40,
          reason: "$size max=${listState.position.maxScrollExtent}");
      expect(
          tester
              .widget<ReservationCalendar>(find.byType(ReservationCalendar))
              .selectedDay,
          selected);
      if (size == open) {
        expect(find.byType(NavigationRail), findsOneWidget);
        expect(tester.getRect(find.byType(ReservationCalendar)).right,
            lessThan(tester.getRect(find.byType(BusList)).left));
        expect(tester.getRect(find.byType(NavigationRail)).right,
            lessThanOrEqualTo(size.width - 62));
      } else if (size == folded) {
        expect(find.byType(BottomNavigationBar), findsOneWidget);
      }
    }
    expect(taps, 0);
  });

  testWidgets('ride QR stays square, intact and clear of the unfolded seam',
      (tester) async {
    await start(
        tester,
        MainNavigation(
          index: 0,
          onSelect: (_) {},
          child: SafeArea(
              child: RideCard(
            cardState: const {
              'routeName': '200号校区→新燕园校区→西二旗→肖家河→燕园校区',
              'departureTime': '23:59',
              'codeType': '乘车码',
              'qrCode': 'test-only',
              'errorMessage': '',
            },
            isGoingToYanyuan: true,
            onMakeReservation: () => fail('unexpected booking'),
            onCancelReservation: () => fail('unexpected cancellation'),
            isToggleLoading: false,
          )),
        ));
    for (final size in sizes) {
      await resize(tester, size);
      final qr = tester.getRect(find.byType(QrImageView));
      // Converting fractional baselines to global coordinates can introduce
      // sub-pixel roundoff. The symbol itself must still be exactly square.
      final symbol = tester.getSize(find.byType(QrImageView));
      expect(symbol.width, symbol.height);
      expect(qr.width, closeTo(qr.height, 1e-8));
      expect(qr.width, greaterThanOrEqualTo(200));
      if (size == open) {
        expect(qr.left, greaterThan(size.width / 2));
        expect(qr.right, lessThan(size.width - 62));
      }
      if (size == open || size == folded) {
        expect(qr.top, greaterThan(0));
        expect(qr.bottom, lessThan(size.height - 28));
      }
    }
  });

  testWidgets('expanded QR can be closed after folding', (tester) async {
    await start(
        tester,
        const SafariStyleQRCodePage(
          qrCode: 'test-only',
          routeName: '测试线路',
          departureTime: '08:30',
        ));
    for (final size in sizes) {
      await resize(tester, size);
      final qr = tester.getRect(find.byType(QrImageView));
      expect(qr.width, qr.height);
      if (size == open || size == folded) {
        expect(find.text('关 闭').hitTestable(), findsOneWidget);
        expect(qr.bottom, lessThan(size.height - 28));
      }
    }
  });

  testWidgets('history calendar adapts in a short viewport', (tester) async {
    await start(
        tester,
        Scaffold(
            appBar: AppBar(
              bottom: const PreferredSize(
                  preferredSize: Size.fromHeight(72), child: SizedBox()),
            ),
            body: SafeArea(child: RideCalendarCard(rides: const []))));
    for (final size in sizes) {
      await resize(tester, size);
      expect(find.text('这一天没有乘车记录'), findsOneWidget);
    }
  });

  test('ignore stale and inactive division events on rotation', () {
    expect(divisionForSize(open, const []), isNull);
    expect(divisionForSize(folded, const [951, 669, 447, 0, 504, 669]), isNull);
    expect(divisionForSize(open, const [951, 669, 447, 8, 504, 661]),
        const Rect.fromLTRB(447, 0, 504, 669));
  });

  testWidgets('active divisions keep the scannable code off both folds',
      (tester) async {
    const book = Rect.fromLTRB(447, 0, 504, 669);
    const laptop = Rect.fromLTRB(0, 447, 669, 504);
    for (final page in <Widget>[
      const SafariStyleQRCodePage(
          qrCode: 'test-only', routeName: '测试线路', departureTime: '08:30'),
      MainNavigation(
          index: 0,
          onSelect: (_) {},
          child: SafeArea(
            child: RideCard(
              cardState: const {
                'routeName': '200号校区→新燕园校区→西二旗→肖家河→燕园校区',
                'departureTime': '23:59',
                'codeType': '乘车码',
                'qrCode': 'sample',
                'errorMessage': '',
              },
              isGoingToYanyuan: true,
              isToggleLoading: false,
              onMakeReservation: () => fail('unexpected booking'),
              onCancelReservation: () => fail('unexpected cancellation'),
            ),
          )),
    ]) {
      await start(tester, page);
      for (final fold in [book, laptop, book]) {
        tester.view.displayFeatures = [
          ui.DisplayFeature(
              bounds: fold,
              type: ui.DisplayFeatureType.fold,
              state: ui.DisplayFeatureState.postureHalfOpened),
        ];
        await resize(tester, fold == book ? open : const Size(669, 951));
        final qr = tester.getRect(find.byType(QrImageView));
        expect(qr.overlaps(fold), isFalse, reason: '$qr and $fold');
        expect(qr.width, qr.height);
        if (fold == laptop) {
          expect(qr.bottom, lessThan(fold.top));
        } else {
          expect(qr.left, greaterThan(fold.right));
        }
      }
      tester.view.resetDisplayFeatures();
      await resize(tester, folded);
      expect(find.byType(TabletopTicket), findsNothing);
    }
  });

  testWidgets('chart uses the space below the toolbar', (tester) async {
    await start(
        tester,
        Scaffold(
            appBar: AppBar(
              bottom: const PreferredSize(
                  preferredSize: Size.fromHeight(72), child: SizedBox()),
            ),
            body: SafeArea(
                child: CheckedInReservedPieChart(rides: [
              for (int i = 1; i <= 10; i++)
                RideInfo(
                    id: i,
                    statusName: i.isEven ? '已预约' : '已签到',
                    resourceName: '测试线路',
                    appointmentTime: '2026-10-${i + 10} 08:20'),
            ]))));
    for (final size in sizes) {
      await resize(tester, size);
      expect(find.text('违约率饼图'), findsOneWidget);
    }
  });
}
