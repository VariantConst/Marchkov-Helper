import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marchkov_helper/screens/reservation/bus_button.dart';
import 'package:marchkov_helper/screens/reservation/bus_list.dart';
import 'package:marchkov_helper/screens/reservation/bus_route_card.dart';
import 'package:marchkov_helper/screens/reservation/reservation_calendar.dart';
import 'package:marchkov_helper/screens/reservation/timetable.dart';

const _through = '200号校区→新燕园校区→燕园校区';
const _via = '200号校区→新燕园校区→西二旗→肖家河→燕园校区';
const _direct = '新燕园校区→燕园校区';

Departure _trip(String route, int id, {int? period}) => {
      'route_name': route,
      'bus_id': id,
      'time_id': period ?? id,
      'abscissa': '2026-12-31',
      'yaxis': '16:30',
    };

Future<void> _schedule(WidgetTester tester, List<Departure> rows,
    {required ValueChanged<Departure> onTap,
    double scale = 1,
    Brightness brightness = Brightness.light}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 744);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: brightness),
      builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
      home: Scaffold(
          body: Builder(
              builder: (context) => BusList(
                    filteredBusList: rows,
                    onBusCardTap: onTap,
                    showBusDetails: (bus) => showTripDetails(context, bus),
                    reservedBuses: const {},
                    buttonCooldowns: const {},
                  )))));
  await tester.pumpAndSettle();
}

void main() {
  test(
      'only 200 through departures to Yanyuan via Xinyanyuan get the pickup estimate',
      () {
    for (final route in [
      _through,
      _via,
      ' 200号 → 新燕园 → 燕园 ',
      '200号->新燕园->西二旗->燕园'
    ]) {
      expect(isViaXinyanyuanFrom200(route), isTrue);
      final hint = pickupHintForRoute(route)!;
      expect(hint, contains('预计晚约 20 分钟到达新燕园'));
      expect(hint, contains('始发时间'));
      expect(hint, contains('以实际到达为准'));
    }
    for (final route in [
      _direct,
      '200号校区→新燕园校区',
      '新燕园校区→200号校区',
      '燕园校区→新燕园校区→200号校区',
      '200号校区→西二旗→燕园校区',
      '200号校区→新燕园校区→西二旗',
      '1200号校区→新燕园校区→燕园校区',
      '',
    ]) {
      expect(isViaXinyanyuanFrom200(route), isFalse, reason: route);
      expect(pickupHintForRoute(route), isNull, reason: route);
    }
  });

  testWidgets(
      'origin and variant remain distinct at the same time; details do not shift the timetable',
      (tester) async {
    final through = _trip(_through, 1);
    final via = _trip(_via, 2);
    final direct = _trip(_direct, 3);
    final tapped = <Departure>[];
    await _schedule(tester, [through, via, direct], onTap: tapped.add);
    expect(find.text('16:30'), findsNWidgets(3));
    expect(find.text('200号始发'), findsOneWidget);
    expect(find.text('经西二旗'), findsOneWidget);
    final regular = find.bySemanticsLabel(RegExp('^16:30，直达，新燕园校区'));
    final viaButton = find.bySemanticsLabel(RegExp('^16:30，200号始发，经西二旗'));
    expect(regular, findsOneWidget);
    expect(viaButton, findsOneWidget);
    expect(find.text('约 20 分钟后到新燕园'), findsOneWidget);
    expect(find.text('新燕园后直达'), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(BusButton), matching: find.text('200号始发')),
        findsNothing);
    expect(tester.getBottomLeft(regular).dy,
        lessThan(tester.getTopLeft(find.text('200号始发')).dy));
    expect(tester.getTopLeft(viaButton).dy,
        greaterThan(tester.getBottomLeft(find.text('200号始发')).dy));
    expect(tester.getCenter(find.text('经西二旗')).dy,
        tester.getCenter(find.text('新燕园后直达')).dy);
    await tester.longPress(viaButton);
    await tester.pumpAndSettle();
    final dialog = find.byType(Dialog);
    Finder inDialog(String text) =>
        find.descendant(of: dialog, matching: find.text(text));
    expect(inDialog('200号始发'), findsOneWidget);
    expect(inDialog('16:30'), findsOneWidget);
    expect(find.text('16:50'), findsNothing);
    expect(find.textContaining('预计晚约 20 分钟到达新燕园'), findsOneWidget);
    final y = _via
        .split('→')
        .map((stop) => tester.getTopLeft(inDialog(stop)).dy)
        .toList();
    expect(y, orderedEquals([...y]..sort()));
    expect(tapped, isEmpty);
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();
    await tester.tap(viaButton);
    expect(tapped.single, same(via));
    expect(departureAt(tapped.single), DateTime(2026, 12, 31, 16, 30));

    await tester.longPress(regular);
    await tester.pumpAndSettle();
    expect(inDialog('200号始发'), findsNothing);
    expect(find.descendant(of: dialog, matching: find.textContaining('20 分钟')),
        findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'only the three 200 departures share a chronological row and one pickup notice',
      (tester) async {
    final morning = _trip(_via, 1)..['yaxis'] = '08:15';
    final afternoon = _trip(_through, 2)..['yaxis'] = '14:10';
    final late = _trip(_via, 3);
    final regular = _trip(_direct, 4);
    final tapped = <Departure>[];
    await _schedule(tester, [late, regular, morning, afternoon],
        onTap: tapped.add);
    expect(find.text('200号始发'), findsOneWidget);
    expect(find.text('约 20 分钟后到新燕园'), findsOneWidget);
    expect(find.text('经西二旗'), findsNWidgets(2));
    final items = find.byType(BusButton);
    expect(tester.widgetList<BusButton>(items).map((w) => w.busData),
        [regular, morning, afternoon, late]);
    final times = [
      find.text('08:15'),
      find.text('14:10'),
      find.text('16:30').last,
    ];
    expect(
        times.map((time) => tester.getCenter(time).dy).toSet(), hasLength(1));
    for (final time in times) {
      await tester.tap(time);
    }
    await tester.tap(find.text('16:30').first);
    expect(tapped, [morning, afternoon, late, regular]);
    await _schedule(tester, [regular], onTap: tapped.add);
    expect(find.text('200号始发'), findsNothing);
    expect(find.textContaining('20 分钟'), findsNothing);
  });

  testWidgets(
      'large text keeps duplicate periods and the 200 origin visible even during reconciliation',
      (tester) async {
    final first = _trip(_through, 4, period: 41);
    final second = _trip(_through, 4, period: 42)..['unresolvedPeriod'] = true;
    final tapped = <Departure>[];
    await _schedule(tester, [first, second],
        onTap: tapped.add, scale: 2, brightness: Brightness.dark);
    expect(find.text('200号始发'), findsOneWidget);
    expect(find.text('待核对'), findsOneWidget);
    expect(find.text('班次 41'), findsOneWidget);
    expect(find.text('班次 42'), findsOneWidget);
    await tester.tap(find.text('班次 41'));
    expect(tapped.single['time_id'], 41);
    await tester.longPress(find.text('班次 42'));
    await tester.pumpAndSettle();
    expect(find.textContaining('预计晚约 20 分钟到达新燕园'), findsOneWidget);
    expect(find.text('42'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a booked through service keeps the original time and origin in the read-only itinerary',
      (tester) async {
    final via = _trip(_via, 2);
    final back = _trip('燕园校区→新燕园校区→200号校区', 3);
    final tapped = <Departure>[];
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ReservedTrips(
      buses: [via, back],
      reserved: {tripKey(via): true, tripKey(back): true},
      onDetails: tapped.add,
    ))));
    expect(find.text('16:30'), findsNWidgets(2));
    expect(find.text('200号始发'), findsOneWidget);
    await tester.tap(find.text('200号始发'));
    expect(tapped.single, same(via));
  });
}
