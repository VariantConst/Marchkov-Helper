import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:marchkov_helper/providers/auth_provider.dart';
import 'package:marchkov_helper/screens/reservation/bus_button.dart';
import 'package:marchkov_helper/screens/reservation/bus_list.dart';
import 'package:marchkov_helper/screens/reservation/reservation_calendar.dart';
import 'package:marchkov_helper/screens/reservation/reservation_data.dart';
import 'package:marchkov_helper/screens/reservation/reservation_page.dart';
import 'package:marchkov_helper/screens/reservation/timetable.dart';
import 'package:marchkov_helper/widgets/display_division.dart';
import 'package:marchkov_helper/widgets/shuttle_theme.dart';

const _date = '2026-12-31';
const _direct = <String, dynamic>{
  'route_name': '新燕园校区→燕园校区',
  'bus_id': 4,
  'abscissa': _date,
  'yaxis': '16:30',
  'time_id': 64,
  'row': {'total': 48, 'margin': 17},
};
const _via = <String, dynamic>{
  'route_name': '200号校区→新燕园校区→西二旗→肖家河→燕园校区',
  'bus_id': 3,
  'abscissa': _date,
  'yaxis': '16:30',
  'time_id': 33,
};
const _reservation = <String, dynamic>{
  'id': 12,
  'hall_appointment_data_id': 902
};
const _tomorrow = <String, dynamic>{
  'route_name': '新燕园校区→燕园校区',
  'bus_id': 4,
  'time_id': 30,
  'abscissa': '2027-01-01',
  'yaxis': '08:30'
};
const _sample = <Departure>[_via, _direct, _tomorrow];

// Both trips are displayed at 16:30. Target the actual direct service even
// when the other 16:30 has moved to the 200-origin group.
Finder _directTrip() => find.bySemanticsLabel(RegExp('^16:30，直达，新燕园校区→燕园校区'));

class _Account extends AuthProvider {
  @override
  String get username => 'fixture';
  @override
  bool get isLoggedIn => true;
  @override
  Future<String> getLatestCookies() async => 'test-only';
}

class _Schedule implements ScheduleSource {
  DateTime now = DateTime(2026, 12, 31, 9);
  List<Departure> entries = _sample;
  bool fail = false;
  bool badCache = false;
  int reads = 0, retries = 0, cacheWrites = 0;
  final requests = <Departure>[];
  final removed = <Departure>[];
  final saved = <String, dynamic>{};
  ScheduleSnapshot? preview;
  Completer<ScheduleSnapshot?>? slowCache;
  Completer<ScheduleSnapshot>? pending;
  Completer<Departure>? start;
  Completer<Reservations>? reconcile;

  @override
  Future<ScheduleSnapshot?> cached(DateTime today) async {
    if (badCache) throw const FormatException();
    if (slowCache != null) return slowCache!.future;
    return preview;
  }

  @override
  Future<ScheduleSnapshot> load(DateTime today) async {
    reads++;
    if (fail) throw Exception();
    if (pending != null) return pending!.future;
    return (buses: entries, bookings: {...saved});
  }

  @override
  Future<Reservations> reservations(DateTime now) async {
    if (reconcile != null) return reconcile!.future;
    return {...saved};
  }

  @override
  Future<Departure> reserve(Departure bus) async {
    requests.add(bus);
    final response = start == null ? _reservation : await start!.future;
    saved[tripKey(bus)] = response;
    return response;
  }

  @override
  Future<void> cancel(Departure booking) async {
    removed.add(booking);
    saved.removeWhere((key, value) => value['id'] == booking['id']);
  }

  @override
  Future<bool> refreshLogin() async {
    retries++;
    return true;
  }

  @override
  Future<void> cache(Reservations bookings,
      {String? date, List<Departure>? timetable}) async {
    if (timetable != null) cacheWrites++;
  }
}

Future<void> _show(WidgetTester t, _Schedule data,
    {bool active = true,
    Size size = const Size(382, 678),
    EdgeInsets padding = EdgeInsets.zero,
    Rect? fold,
    double scale = 1,
    Brightness mode = Brightness.light}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: shuttleTheme(const Color(0xff8c0000), mode),
    home: MediaQuery(
        data: MediaQueryData(
            size: size,
            padding: padding,
            viewPadding: padding,
            textScaler: TextScaler.linear(scale),
            displayFeatures: [
              if (fold != null)
                ui.DisplayFeature(
                    bounds: fold,
                    type: ui.DisplayFeatureType.fold,
                    state: ui.DisplayFeatureState.postureHalfOpened),
            ]),
        child: ShuttleViewport(
            bounds: Offset.zero & size,
            child: ReservationPage(
                source: data, clock: () => data.now, active: active))),
  ));
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('both public queries and the personal list start in one round',
      (t) async {
    final account = _Account();
    addTearDown(account.dispose);
    final calls = <String>[];
    final gate = Completer<void>();
    await http.runWithClient(() async {
      final snapshot = CampusSchedule(account).load(DateTime(2026, 12, 31));
      await t.pump();
      expect(calls, unorderedEquals([_date, '2027-01-06', 'status=0']));
      gate.complete();
      await t.pump();
      expect((await snapshot).buses, isEmpty);
    },
        () => MockClient((request) async {
              final query = request.url.queryParameters;
              calls.add(query['time'] ?? 'status=${query['status']}');
              await gate.future;
              return http.Response(
                  jsonEncode({
                    'e': 0,
                    'd': {'list': [], 'data': []}
                  }),
                  200);
            }));
  });

  testWidgets(
      'the last day remains visible after folding at large type and across New Year',
      (tester) async {
    final start = DateTime(2026, 12, 31);
    final selected = DateTime(2027, 1, 6);
    for (final width in [700.0, 310.0, 700.0, 284.0]) {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: MediaQuery(
        data: MediaQueryData(
            size: Size(width, 670), textScaler: TextScaler.linear(2.6)),
        child: SizedBox(
            width: width,
            child: ReservationCalendar(
                today: start,
                focusedDay: selected,
                selectedDay: selected,
                onDaySelected: (_, __) {})),
      ))));
      await tester.pumpAndSettle();
      final last = tester.getRect(find.text('6'));
      expect(last.left, greaterThanOrEqualTo(0));
      expect(last.right, lessThanOrEqualTo(width));
      expect(tester.takeException(), isNull);
    }
  });

  test('resources with equal times keep their paths, periods, and capacity',
      () {
    final group = groupDepartures(_sample)['去燕园']!;
    final twins = group.where((bus) => bus['yaxis'] == '16:30').toList();
    expect(twins, [_direct, _via]);
    expect(twins.map((b) => serviceLabel(b, twins)), ['直达', '经西二旗']);
    expect(tripKey(_direct), isNot(tripKey(_via)));
    expect(capacityOf(_direct).booked, 31);
    expect(capacityOf(_via).booked, isNull);
    expect(
        capacityOf({
          'row': {'total': '45', 'margin': '47'}
        }).booked,
        isNull);
  });

  test(
      'full departures missing from availability remain independently cancellable',
      () {
    final booked = futureBookings([
      {
        'resource_id': 4,
        'appointment_tim': '$_date 16:30:00 ',
        'status': 7,
        'resource_name': _direct['route_name'],
        'periodList': [
          {'id': 902}
        ],
        'id': 12
      },
      {'resource_id': 3, 'appointment_tim': '$_date 16:30', 'status': 6},
      {'resource_id': 1, 'appointment_tim': '$_date 08:15', 'status': 7},
      {'resource_id': 9, 'appointment_tim': 'invalid', 'status': 7},
    ], DateTime(2026, 12, 31, 10));
    expect(booked.keys, [tripKey(_direct)]);
    expect(booked.values.single['hall_appointment_data_id'], 902);
    final rows = withBookedDepartures([_via], booked);
    expect(rows.length, 2);
    expect(rows.last['time_id'], isNull);
    expect(withBookedDepartures([_via, _direct], booked).length, 2);
  });

  testWidgets(
      'long press, service list and details leave both departures untouched',
      (t) async {
    final data = _Schedule();
    await _show(t, data);
    await t.longPress(_directTrip());
    await t.pumpAndSettle();
    expect(find.descendant(of: find.byType(Dialog), matching: find.text('31')),
        findsOneWidget);
    expect(find.text('64'), findsOneWidget);
    await t.tap(find.byIcon(Icons.close_rounded));
    await t.pumpAndSettle();
    await t.tap(find.text('2 班'));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('西二旗').last);
    await t.pumpAndSettle();
    expect(find.text('西二旗'), findsOneWidget);
    expect(find.text('肖家河'), findsOneWidget);
    expect(data.requests, isEmpty);
    expect(data.removed, isEmpty);
  });

  testWidgets(
      'single submit, delayed replica, debounce and explicit cancellation',
      (t) async {
    final data = _Schedule()
      ..start = Completer()
      ..reconcile = Completer();
    await _show(t, data);
    final target = find.text('经西二旗');
    await t.tap(target);
    await t.tap(target);
    await t.pump();
    expect(find.text('预约中'), findsOneWidget);
    expect(data.requests, [_via]);
    data.start!.complete(_reservation);
    await t.pump();
    data.reconcile!.complete({});
    await t.pump();
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    await t.tap(target);
    await t.pump();
    expect(find.text('取消预约'), findsNothing);
    await t.pump(const Duration(seconds: 3));
    await t.tap(target);
    await t.pumpAndSettle();
    await t.tap(find.text('保留预约'));
    await t.pumpAndSettle();
    expect(data.removed, isEmpty);
    await t.tap(target);
    await t.pumpAndSettle();
    await t.tap(find.text('取消预约'));
    await t.pumpAndSettle();
    expect(data.removed.single, containsPair('bus_id', 3));
    expect(data.removed.single, containsPair('time_id', 33));
    expect(data.removed.single, containsPair('hall_appointment_data_id', 902));
    expect(find.byIcon(Icons.check_rounded), findsNothing);
  });

  testWidgets('the first cached tap submits once before the fresh list arrives',
      (t) async {
    final data = _Schedule()
      ..preview = (buses: _sample, bookings: const {})
      ..pending = Completer()
      ..start = Completer()
      ..reconcile = Completer();
    await _show(t, data);
    await t.tap(_directTrip());
    await t.tap(_directTrip());
    await t.pump();
    expect(data.requests, [_direct]);
    expect(find.text('预约中'), findsOneWidget);
    data.start!.complete(_reservation);
    await t.pump();
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    // The replica has not caught up, and the public query now omits the
    // just-booked departure because it was the last remaining seat.
    data.reconcile!.complete({});
    await t.pump();
    data.pending!
        .complete((buses: [_via], bookings: const <String, dynamic>{}));
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(data.reads, 1);
    expect(data.cacheWrites, 1);
    expect(data.removed, isEmpty);
  });

  testWidgets('a slow cache cannot delay or replace the live snapshot',
      (t) async {
    final data = _Schedule()..slowCache = Completer();
    data.saved[tripKey(_direct)] = _reservation;
    await _show(t, data);
    expect(data.reads, 1);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    data.slowCache!
        .complete((buses: _sample, bookings: const <String, dynamic>{}));
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
  });

  testWidgets('a failed refresh blocks cached actions until a successful retry',
      (t) async {
    final data = _Schedule()
      ..preview = (buses: _sample, bookings: const {})
      ..pending = Completer();
    await _show(t, data);
    data.pending!.completeError(Exception());
    data.pending = null;
    await t.pump();
    await t.tap(_directTrip());
    await t.pump();
    expect(data.requests, isEmpty);
    await t.tap(find.text('重试'));
    await t.pumpAndSettle();
    expect(data.retries, 1);
    expect(data.reads, 2);
    await t.tap(_directTrip());
    await t.pumpAndSettle();
    expect(data.requests, [_direct]);
  });

  testWidgets('timeout from prior load cannot overwrite a successful retry',
      (t) async {
    final lateResponse = Completer<ScheduleSnapshot>();
    final data = _Schedule()
      ..badCache = true
      ..pending = lateResponse;
    await _show(t, data);
    await t.pump(const Duration(seconds: 21));
    await t.pump();
    data.pending = null;
    await t.tap(find.text('重试'));
    await t.pumpAndSettle();
    lateResponse
        .complete((buses: <Departure>[], bookings: <String, dynamic>{}));
    await t.pumpAndSettle();
    expect(find.text('16:30'), findsNWidgets(2));
    expect(data.cacheWrites, 1);
  });

  testWidgets('re-entering allows booking during the background refresh',
      (t) async {
    final data = _Schedule();
    await _show(t, data);
    await _show(t, data, active: false);
    data.pending = Completer();
    await _show(t, data);
    await t.tap(_directTrip());
    expect(data.requests, [_direct]);
    data.pending!
        .complete((buses: _sample, bookings: const <String, dynamic>{}));
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(data.reads, 2);
  });

  testWidgets('returning during a submission still refreshes the timetable',
      (t) async {
    final data = _Schedule()..start = Completer();
    await _show(t, data);
    await t.tap(_directTrip());
    await t.pump();
    await _show(t, data, active: false);
    await _show(t, data);
    expect(data.reads, 2);
    expect(find.text('预约中'), findsOneWidget);
    data.start!.complete(_reservation);
    await t.pumpAndSettle();
    expect(data.requests, [_direct]);
    expect(data.reads, 2);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
  });

  for (final changed in [false, true]) {
    testWidgets(
        'cached cancel opens immediately, verifies both IDs (changed=$changed)',
        (t) async {
      final data = _Schedule()
        ..preview = (buses: _sample, bookings: {tripKey(_direct): _reservation})
        ..pending = Completer();
      await _show(t, data);
      await t.tap(_directTrip());
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(find.text('取消预约'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('核对中'), findsOneWidget);
      expect(data.removed, isEmpty);
      final latest = {
        ..._reservation,
        'hall_appointment_data_id': changed ? '903' : '902'
      };
      data.pending!
          .complete((buses: _sample, bookings: {tripKey(_direct): latest}));
      await t.pumpAndSettle();
      expect(data.requests, isEmpty);
      expect(data.removed, hasLength(changed ? 0 : 1));
    });
  }

  testWidgets('lost response triggers only a fresh read, never a second POST',
      (t) async {
    final stale = Completer<ScheduleSnapshot>();
    final data = _Schedule()
      ..preview = (buses: _sample, bookings: const {})
      ..pending = stale
      ..start = Completer();
    await _show(t, data);
    await t.tap(_directTrip());
    await t.pump();
    data.pending = Completer();
    data.start!.completeError(TimeoutException('response lost'));
    await t.pump();
    expect(data.reads, 2);
    await t.tap(_directTrip());
    await t.pump();
    expect(data.requests, [_direct]);
    data.pending!
        .complete((buses: _sample, bookings: {tripKey(_direct): _reservation}));
    await t.pump();
    stale.complete((buses: _sample, bookings: const <String, dynamic>{}));
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(data.requests, [_direct]);
    expect(data.removed, isEmpty);
  });

  testWidgets('the available week follows midnight and year rollover',
      (t) async {
    final data = _Schedule()..now = DateTime(2026, 12, 31, 23, 59, 56);
    await _show(t, data);
    expect(find.text('这一天暂无可约班次'), findsOneWidget);
    data.now = DateTime(2027, 1, 1, 0, 0, 1);
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    expect(find.text('08:30'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(data.reads, 2);
  });

  testWidgets(
      'date and request survive both folds, asymmetric side areas and dark mode',
      (t) async {
    final data = _Schedule()..start = Completer();
    await _show(t, data);
    await t.tap(find.text('1'));
    await t.pumpAndSettle();
    await t.tap(find.text('08:30'));
    await t.pump();
    const book = Rect.fromLTRB(455.5, 0, 495.5, 669);
    const table = Rect.fromLTRB(0, 455.5, 669, 495.5);
    for (final f in [book, table, book]) {
      final upright = f == table;
      await _show(t, data,
          size: upright ? const Size(669, 951) : const Size(951, 669),
          padding: upright
              ? const EdgeInsets.only(top: 82, bottom: 34)
              : const EdgeInsets.only(right: 84, bottom: 34),
          fold: f,
          mode: upright ? Brightness.light : Brightness.dark);
      for (final widget in [ReservationCalendar, BusList, BusButton]) {
        expect(t.getRect(find.byType(widget).first).overlaps(f), isFalse,
            reason: '$f $widget');
      }
      expect(find.text('预约中'), findsOneWidget);
      expect(t.takeException(), isNull);
    }
    data.start!.complete(_reservation);
    await t.pumpAndSettle();
    expect(data.requests, [_tomorrow]);
    expect(data.reads, 1);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
  });

  testWidgets('asymmetric safe area on left, large text and empty services',
      (t) async {
    final data = _Schedule();
    await _show(t, data,
        size: const Size(951, 669),
        padding: const EdgeInsets.only(left: 84, bottom: 34),
        fold: const Rect.fromLTRB(455.5, 0, 495.5, 669),
        scale: 2);
    expect(t.getRect(find.byType(BusList)).left, greaterThanOrEqualTo(495.5));
    expect(t.getRect(find.byType(ReservationCalendar)).right,
        lessThanOrEqualTo(455.5));
    for (final size in [
      const Size(320, 520),
      const Size(466, 678),
      const Size(678, 466)
    ]) {
      await _show(t, data, size: size, scale: 2.4);
      expect(t.takeException(), isNull, reason: size.toString());
    }
  });

  testWidgets(
      'origin filter remains visible when folded and can always be cleared',
      (t) async {
    final data = _Schedule();
    data.saved[tripKey(_direct)] = _reservation;
    await _show(t, data,
        size: const Size(951, 669),
        padding: const EdgeInsets.only(right: 84, bottom: 34));
    await t.tap(find.text('200号校区'));
    await t.pumpAndSettle();
    expect(find.byType(BusButton), findsOneWidget);
    expect(t.widget<BusButton>(find.byType(BusButton)).busData['bus_id'], 3);
    expect(find.byIcon(Icons.check_circle_rounded), findsWidgets);
    await _show(t, data);
    expect(find.text('200号校区始发'), findsOneWidget);
    await t.tap(find.byTooltip('清除筛选'));
    await t.pumpAndSettle();
    expect(find.byType(BusButton), findsNWidgets(2));
    expect(data.requests, isEmpty);
    expect(data.removed, isEmpty);
  });

  testWidgets('one resource with ambiguous periods cannot silently cancel',
      (t) async {
    final data = _Schedule()
      ..entries = [
        _direct,
        {..._direct, 'time_id': 65}
      ];
    data.saved[tripKey(_direct)] = _reservation;
    await _show(t, data);
    expect(find.text('待核对'), findsNWidgets(2));
    await t.tap(find.text('待核对').first);
    await t.pump();
    expect(find.textContaining('北大办事大厅'), findsOneWidget);
    expect(data.requests, isEmpty);
    expect(data.removed, isEmpty);
    final resolved = withBookedDepartures(data.entries, {
      tripKey(_direct): {..._reservation, 'time_id': 64}
    });
    expect(resolved.first['unresolvedPeriod'], isNull);
    expect(resolved.last['unresolvedPeriod'], true);
  });

  testWidgets(
      'late completion after disposal never opens a dialog or paints a ticket',
      (t) async {
    final data = _Schedule()..start = Completer();
    await _show(t, data);
    await t.tap(_directTrip());
    await t.pump();
    await t.pumpWidget(const SizedBox());
    data.start!.completeError(Exception('no response'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(data.requests.length, 1);
  });
}
