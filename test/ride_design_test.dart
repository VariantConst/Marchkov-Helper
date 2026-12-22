import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marchkov_helper/models/ride_info.dart';
import 'package:marchkov_helper/models/schedule_cache.dart';
import 'package:marchkov_helper/providers/brightness_provider.dart';
import 'package:marchkov_helper/screens/ride/ride_board.dart';
import 'package:marchkov_helper/screens/ride/ride_data.dart';
import 'package:marchkov_helper/screens/ride/ride_page.dart';
import 'package:marchkov_helper/screens/settings/ride_settings_page.dart';
import 'package:marchkov_helper/services/reservation_service.dart';
import 'package:marchkov_helper/services/ride_history_service.dart';
import 'package:marchkov_helper/widgets/display_division.dart';
import 'package:marchkov_helper/widgets/shuttle_theme.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _day = '2080-06-01';
const _out = '新燕园校区→燕园校区';
const _back = '燕园校区→新燕园校区';

Map<String, dynamic> _bus(int id, String time, [String route = _out]) => {
      'route_name': route,
      'yaxis': time,
      'abscissa': _day,
      'bus_id': id,
      'time_id': id + 10,
    };

Map<String, dynamic> _booking(int id, String time, [String route = _out]) => {
      'id': id,
      'hall_appointment_data_id': id + 100,
      'appointment_tim': '$_day $time ',
      'resource_name': route,
    };

class _Service extends Fake implements ReservationService {
  List<dynamic> buses = [_bus(1, '08:15')];
  List<dynamic> bookings = [];
  final requests = <(String, String, String)>[];
  final cancellations = <(String, String)>[];
  final codeRequests = <String>[];
  final temporaryRequests = <String>[];
  final pending = <String, Completer<String>>{};
  Completer<void>? scheduleGate, snapshotGate;
  List<dynamic>? partial;
  Map<String, dynamic> confirmation = {};
  Completer<void>? writing;
  String expectedDay = _day;
  bool unavailable = false;
  int schedules = 0;
  int snapshots = 0;

  @override
  Future<List<dynamic>> getAllBuses(List<String> dates) async {
    schedules++;
    expectSync(dates, [expectedDay]);
    await scheduleGate?.future;
    return buses;
  }

  @override
  Future<List<dynamic>> fetchMyReservations(
      {DateTime? nearby, void Function(List<dynamic>)? onUnchanged}) async {
    snapshots++;
    if (partial != null) onUnchanged?.call(partial!);
    await snapshotGate?.future;
    if (unavailable) throw StateError('private debug detail');
    return bookings;
  }

  @override
  Future<String> getReservationQRCode(
      String id, String hallAppointmentDataId) async {
    expectSync(hallAppointmentDataId, '${int.parse(id) + 100}');
    codeRequests.add(id);
    if (pending.containsKey(id)) return pending[id]!.future;
    return 'code-$id';
  }

  @override
  Future<String> getTempQRCode(String resourceId, String startTime) async {
    temporaryRequests.add(resourceId);
    return 'temporary-$resourceId-$startTime';
  }

  @override
  bool allowsAutomaticReservation(String resourceId, String date, String period,
          String departureTime) =>
      true;

  @override
  Future<Map<String, dynamic>> makeReservation(
      String resourceId, String date, String period,
      {String? departureTime}) async {
    requests.add((resourceId, date, period));
    await writing?.future;
    return confirmation;
  }

  @override
  Future<void> cancelReservation(
      String appointmentId, String hallAppointmentDataId,
      {String? resourceId,
      String? date,
      String? period,
      String? departureTime}) async {
    cancellations.add((appointmentId, hallAppointmentDataId));
    bookings = [];
  }
}

class _History extends Fake implements RideHistoryService {
  @override
  Future<List<RideInfo>> cachedRideHistory() => getRideHistory();

  @override
  Future<List<RideInfo>> getRideHistory() async => [
        RideInfo(
            id: 1,
            statusName: '已乘车',
            resourceName: _back,
            appointmentTime: '2079-05-01 08:15'),
      ];
}

class _SlowHistory extends _History {
  final gate = Completer<List<RideInfo>>();
  int requests = 0;

  @override
  Future<List<RideInfo>> cachedRideHistory() async => [];

  @override
  Future<List<RideInfo>> getRideHistory() {
    requests++;
    return gate.future;
  }
}

class _Screen implements AppBrightnessController {
  double? value;

  @override
  Future<void> reset() async => value = null;

  @override
  Future<void> setBrightness(double brightness) async => value = brightness;
}

Widget _page(RideData data, _Screen brightness) {
  // The real app owns this provider above the route. Its asynchronous
  // brightness reset on tab change runs while the provider is still alive.
  final controller = BrightnessProvider(brightnessController: brightness);
  addTearDown(controller.dispose);
  return MaterialApp(
    theme: shuttleTheme(Colors.blue, Brightness.light),
    home: ChangeNotifierProvider.value(
      value: controller,
      child: RidePage(data: data),
    ),
  );
}

const _code = {
  'routeName': _out,
  'departureTime': '08:25',
  'codeType': '乘车码',
  'date': _day,
  'qrCode': 'sample-only',
};
const _long = {
  'departureTime': '08:25',
  'codeType': '乘车码',
  'date': _day,
  'routeName': '200号校区→新燕园校区→西二旗→肖家河→燕园校区',
  'qrCode': 'second-sample',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Service service;
  late RideData data;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    service = _Service();
    data = RideData(service, _History(), clock: () => DateTime(2080, 6, 1, 8));
  });

  testWidgets(
      'cold timetable, history and bookings overlap; each pass paints independently',
      (t) async {
    final history = _SlowHistory();
    data = RideData(service, history, clock: () => DateTime(2080, 6, 1, 8));
    service.buses = [_bus(1, '08:15'), _bus(2, '08:20')];
    service.bookings = [_booking(1, '08:15'), _booking(2, '08:20')];
    service.snapshotGate = Completer<void>();
    service.scheduleGate = Completer<void>();
    service.pending['1'] = Completer<String>();
    service.pending['2'] = Completer<String>();
    await t.pumpWidget(_page(data, _Screen()));
    await t.pump();
    expect([service.schedules, history.requests, service.snapshots], [1, 1, 1]);
    service.scheduleGate!.complete();
    await t.pump();
    await t.pump();
    expect(find.text('正在核对预约'), findsOneWidget);
    expect(find.text('预约这班车'), findsNothing);
    expect(service.codeRequests, isEmpty);
    service.snapshotGate!.complete();
    await t.pump();
    await t.pump();
    expect(find.text('正在获取乘车码'), findsOneWidget);
    expect(service.codeRequests, ['1', '2']);
    expect(find.text('同步班次'), findsNothing);
    service.pending['1']!.complete('first-pass');
    await t.pump();
    await t.pump();
    expect(find.byType(QrImageView), findsOneWidget);
    final board = t.widget<RideBoard>(find.byType(RideBoard));
    expect(board.cards.first['qrCode'], 'first-pass');
    expect(board.cards.last['loading'], isTrue);
    history.gate.completeError(StateError('history unavailable'));
    service.pending['2']!.completeError(StateError('code unavailable'));
    await t.pumpAndSettle();
    final ready = t.widget<RideBoard>(find.byType(RideBoard)).cards;
    expect(ready.first['qrCode'], 'first-pass');
    expect(ready.last['codeType'], '未同步');
    expect(service.requests, isEmpty);
  });

  for (final stale in [false, true]) {
    testWidgets(
        'booking confirmation and QR overlap, mismatched ID rejected: $stale',
        (t) async {
      await t.pumpWidget(_page(data, _Screen()));
      await t.pumpAndSettle();
      service.confirmation = {'id': '8', 'hall_appointment_data_id': '108'};
      service.snapshotGate = Completer<void>();
      service.bookings = [_booking(stale ? 7 : 8, '08:15')];
      await t.tap(find.text('预约这班车'));
      await t.pump();
      expect(service.snapshots, 2);
      expect(service.codeRequests, ['8']);
      expect(find.byType(QrImageView), findsNothing);
      service.snapshotGate!.complete();
      await t.pumpAndSettle();
      expect(service.codeRequests, ['8']);
      expect(find.byType(QrImageView), stale ? findsNothing : findsOneWidget);
      expect(find.text('取消预约'), stale ? findsNothing : findsOneWidget);
      expect(service.requests, hasLength(1));
    });
  }

  testWidgets(
      'late history cannot initiate a booking while the user is touching a card',
      (t) async {
    SharedPreferences.setMockInitialValues({'autoReservationEnabled': true});
    final history = _SlowHistory();
    data = RideData(service, history, clock: () => DateTime(2080, 6, 1, 8));
    service.buses = [_bus(1, '08:15'), _bus(2, '08:20')];
    await t.pumpWidget(_page(data, _Screen()));
    await t.pumpAndSettle();
    final touch = await t.startGesture(t.getCenter(find.text('预约后可查看乘车码')));
    history.gate.complete([]);
    await t.pump();
    await touch.up();
    await t.pumpAndSettle();
    expect(service.requests, isEmpty);
  });

  testWidgets('a later personal trip preserves the tab selected during lookup',
      (t) async {
    service.buses = [_bus(1, '08:15'), _bus(2, '08:20')];
    service.snapshotGate = Completer<void>();
    service.bookings = [_booking(8, '08:17'), _booking(2, '08:20')];
    await t.pumpWidget(_page(data, _Screen()));
    await t.pump();
    await t.pump();
    await t.tap(find.textContaining('08:20  燕园'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    service.snapshotGate!.complete();
    await t.pumpAndSettle();
    expect(find.text('08:20'), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);
    expect(service.snapshots, 1);
  });

  testWidgets('a new refresh invalidates the same departure’s old code',
      (t) async {
    service.bookings = [_booking(1, '08:15')];
    final stale = service.pending['1'] = Completer<String>();
    await t.pumpWidget(_page(data, _Screen()));
    await t.pump();
    service.bookings = [_booking(2, '08:15')];
    await t.tap(find.byTooltip('刷新乘车信息'));
    await t.pumpAndSettle();
    stale.complete('old-pass');
    await t.pumpAndSettle();
    expect(service.codeRequests, ['1', '2']);
    expect(t.widget<RideBoard>(find.byType(RideBoard)).cards.single['qrCode'],
        'code-2');
  });

  testWidgets(
      'partial pass is immediately usable and reused only for unchanged IDs',
      (t) async {
    service.partial = [_booking(1, '08:15')];
    service.snapshotGate = Completer<void>();
    service.bookings = [_booking(1, '08:15'), _booking(2, '08:21')];
    await t.pumpWidget(_page(data, _Screen()));
    await t.pump();
    await t.pump();
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.text('取消预约'), findsNothing);
    expect(service.codeRequests, ['1']);
    service.snapshotGate!.complete();
    await t.pumpAndSettle();
    expect(service.codeRequests, ['1', '2']);
    expect(service.requests, isEmpty);
    expect(
        t
            .widget<RideBoard>(find.byType(RideBoard))
            .cards
            .map((c) => c['qrCode']),
        ['code-2', 'code-1']);
  });

  testWidgets(
      'removing a sold-out trip does not lose a pending pass at a new index',
      (t) async {
    service.bookings = [
      {..._booking(8, '08:18'), 'resource_id': 4},
      _booking(1, '08:15'),
    ];
    service.pending['1'] = Completer<String>();
    await t.pumpWidget(_page(data, _Screen()));
    await t.pump();
    await t.pump();
    await t.tap(find.text('取消预约'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.text('取消预约')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    service.pending['1']!.complete('other-pass');
    await t.pumpAndSettle();
    expect(service.cancellations, [('8', '108')]);
    expect(t.widget<RideBoard>(find.byType(RideBoard)).cards.single['qrCode'],
        'other-pass');
  });

  testWidgets(
      'slow history never delays existing passes or picks a fallback auto-booking',
      (t) async {
    SharedPreferences.setMockInitialValues({'autoReservationEnabled': true});
    final history = _SlowHistory();
    data = RideData(service, history, clock: () => DateTime(2080, 6, 1, 8));
    service.buses = [_bus(1, '08:15'), _bus(2, '08:20')];
    service.bookings = [_booking(2, '08:20')];
    await t.pumpWidget(_page(data, _Screen()));
    await t.pumpAndSettle();
    expect(t.widget<RideBoard>(find.byType(RideBoard)).cards.last['qrCode'],
        'code-2');
    expect(service.requests, isEmpty);
    history.gate.completeError(StateError('offline'));
    await t.pumpAndSettle();
    expect(service.requests, isEmpty);
  });

  test(
      'ride recovers an invalid or stale shared schedule without booking a partial list',
      () async {
    final valid = _bus(3, '08:03');
    for (final broken in [
      4,
      '[',
      'null',
      '{}',
      '[]',
      '[false]',
      for (final fields in [
        {'abscissa': '2080-05-31'},
        {'abscissa': '2080-06-33'},
        {'yaxis': '08:60'},
        {'bus_id': null},
        {'time_id': '!'},
        {'route_name': ' '},
      ])
        jsonEncode([
          {...valid, ...fields}
        ]),
      jsonEncode([valid, _bus(5, '08:07')..remove('time_id')]),
    ]) {
      SharedPreferences.setMockInitialValues(
          {'cachedDate': _day, 'cachedBusData': broken});
      final prefs = await SharedPreferences.getInstance();
      expect(readSchedule(prefs, _day), isNull, reason: '$broken');
      final count = service.schedules;
      expect((await data.upcoming()).single.resource, '1');
      expect(service.schedules, count + 1);
      expect(readSchedule(prefs, _day)!.single['bus_id'], 1);
      expect(readSchedule(prefs, '2080-06-02'), isNull);
    }
    expect(service.requests, isEmpty);
  });

  test(
      'ride and timetable cache writes keep the whole week, even when interleaved',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final day = [_bus(1, '08:15')];
    final week = [
      ...day,
      {..._bus(2, '08:15'), 'abscissa': '2080-06-02'}
    ];
    for (final fullFirst in [true, false]) {
      await writeSchedule(prefs, _day, []);
      await Future.wait([
        if (fullFirst) writeSchedule(prefs, _day, week),
        writeSchedule(prefs, _day, day, onlyIfAbsent: true),
        if (!fullFirst) writeSchedule(prefs, _day, week),
      ]);
      expect(readSchedule(prefs, _day), week);
      expect((await data.upcoming()).single.resource, '1');
    }
    expect(service.schedules, 0);
    await expectLater(writeSchedule(prefs, _day, [{}]), throwsFormatException);
    expect(readSchedule(prefs, _day), week);
    await prefs.remove('cachedDate');
    expect(readSchedule(prefs, _day), isNull);
  });

  test('ride schedule keeps the 30 minute window, usage order and date cache',
      () async {
    service.buses = [
      _bus(1, '07:29'),
      _bus(2, '07:30'),
      _bus(3, '08:00', '燕园校区→校医院'),
      _bus(4, '08:30'),
      _bus(5, '08:31'),
      _bus(6, '08:15', _back),
    ];
    final trips = await data.upcoming();
    expect(trips.first.resource, '6');
    expect(trips.map((x) => x.resource), unorderedEquals(['2', '4', '6']));
    final tickets = await data.tickets(trips);
    expect(tickets.first.status, TicketStatus.available);
    expect(tickets.singleWhere((x) => x.departure.resource == '2').code,
        'temporary-2-$_day 07:30');
    expect((await data.upcoming()).first.resource, '6');
    expect(service.schedules, 1);
    expect(service.requests, isEmpty);
  });

  test(
      'ride QR results stay on their own routes when requests finish out of order',
      () async {
    service.buses = [
      _bus(1, '08:15'),
      _bus(2, '08:15', _back),
      _bus(3, '08:20')
    ];
    service.bookings = [
      _booking(30, '08:20'),
      _booking(10, '08:15'),
      _booking(20, '08:15', _back)
    ];
    for (final id in ['10', '20', '30']) {
      service.pending[id] = Completer<String>();
    }
    final trips = await data.upcoming();
    final future = data.tickets(trips);
    await Future<void>.delayed(Duration.zero);
    service.pending['10']!.complete('outbound');
    service.pending['30']!.completeError(StateError('private debug detail'));
    service.pending['20']!.complete('return');
    final tickets = await future;
    expect(service.snapshots, 1);
    expect(tickets.first.code, 'return');
    expect(tickets.singleWhere((p) => p.departure.resource == '1').code,
        'outbound');
    final failed = tickets.singleWhere((p) => p.departure.resource == '3');
    expect(failed.status, TicketStatus.unavailable);
    expect(failed.code, isNull);
    expect(failed.issue, isNot(contains('private')));
    expect(service.requests, isEmpty);
  });

  testWidgets('ride blocks ambiguous periods across tabs and single-trip retry',
      (t) async {
    SharedPreferences.setMockInitialValues({'autoReservationEnabled': true});
    final first = {..._bus(4, '08:15'), 'time_id': 64};
    service.buses = [
      first,
      {...first, 'time_id': 65}
    ];
    service.bookings = [
      {..._booking(3, '08:15'), 'resource_id': 4}
    ];
    await t.pumpWidget(_page(data, _Screen()));
    await t.pumpAndSettle();
    expect(find.textContaining('北大办事大厅'), findsOneWidget);
    expect(find.byType(QrImageView), findsNothing);
    expect(find.text('取消预约'), findsNothing);
    await t.tap(find.text('同步班次'));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('班次 65'));
    await t.pumpAndSettle();
    expect(find.textContaining('北大办事大厅'), findsOneWidget);
    expect(service.codeRequests, isEmpty);
    expect(service.requests, isEmpty);
    expect(service.cancellations, isEmpty);
    service.bookings = [
      {..._booking(3, '08:15'), 'resource_id': 4, 'time_id': '65'}
    ];
    await t.tap(find.text('同步班次'));
    await t.pumpAndSettle();
    expect(service.codeRequests, ['3']);
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.text('取消预约'), findsOneWidget);
    await t.tap(find.textContaining('班次 64'));
    await t.pumpAndSettle();
    expect(find.byType(QrImageView), findsNothing);
    expect(find.text('取消预约'), findsNothing);
    expect(service.codeRequests, ['3']);
  });

  test(
      'ride never infers a duplicate period from the cancellation handle or from list order',
      () async {
    final first = {..._bus(4, '08:15'), 'time_id': 101};
    service.buses = [
      first,
      {...first, 'time_id': 102}
    ];
    final trips = await data.upcoming();
    expect(trips.any(data.allowsAutomaticReservation), isFalse);
    service.bookings = [_booking(1, '08:15')]; // cancellation handle 101
    final result = await data.reserve(trips.last);
    expect(result.status, TicketStatus.unavailable);
    expect(result.reservation, isNull);
    expect(service.requests, [('4', _day, '102')]);
    service.bookings = [_booking(1, '08:15'), _booking(2, '08:15')];
    final ambiguous = await data.tickets(trips);
    expect(
        ambiguous.every(
            (ticket) => ticket.code == null && ticket.reservation == null),
        isTrue);
    expect(service.codeRequests, isEmpty);
    expect(service.cancellations, isEmpty);
  });

  test(
      'ride uses the supplied resource when distinct resources share the same name and time',
      () async {
    service.buses = [_bus(4, '08:15'), _bus(9, '08:15')];
    service.bookings = [
      {..._booking(22, '08:15'), 'resource_id': '9'}
    ];
    final tickets = await data.tickets(await data.upcoming());
    final booked = tickets.singleWhere((t) => t.status == TicketStatus.booked);
    expect(booked.departure.resource, '9');
    expect(service.codeRequests, ['22']);
  });

  test(
      'ride does not reuse a temporary code across periods for the same resource',
      () async {
    final first = {..._bus(4, '08:00'), 'time_id': 64};
    service.buses = [
      first,
      {...first, 'time_id': 65},
      _bus(5, '08:00'),
    ];
    final trips = await data.upcoming();
    final tickets = await data.tickets(trips);
    final ambiguous = tickets.where((t) => t.departure.resource == '4');
    expect(ambiguous, hasLength(2));
    expect(
        ambiguous.every((t) => t.status == TicketStatus.unavailable), isTrue);
    final retry = await data.tickets([ambiguous.first.departure]);
    expect(retry.single.code, isNull);
    expect(service.temporaryRequests, ['5']);
    expect(service.requests, isEmpty);
  });

  testWidgets(
      'a sold-out resource keeps its own code beside an identically named offer',
      (t) async {
    SharedPreferences.setMockInitialValues({'autoReservationEnabled': true});
    service.bookings = [
      {..._booking(32, '08:15'), 'resource_id': 9}
    ];
    await t.pumpWidget(_page(data, _Screen()));
    await t.pumpAndSettle();
    expect(find.textContaining('我的预约'), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);
    expect(service.codeRequests, ['32']);
    await t.tap(find.textContaining('班次 11'));
    await t.pumpAndSettle();
    expect(find.byType(QrImageView), findsNothing);
    expect(find.text('取消预约'), findsNothing);
    expect(service.codeRequests, ['32']);
    expect(service.requests, isEmpty);
    expect(service.cancellations, isEmpty);
  });

  testWidgets(
      'the departure boundary removes the booking action and allows a read-only code refresh',
      (t) async {
    var current = DateTime(2080, 6, 1, 8);
    data = RideData(service, _History(), clock: () => current);
    await t.pumpWidget(_page(data, _Screen()));
    await t.pumpAndSettle();
    expect(find.text('预约这班车'), findsOneWidget);
    current = DateTime(2080, 6, 1, 8, 15);
    await t.pump(const Duration(minutes: 15));
    await t.pumpAndSettle();
    expect(find.text('预约这班车'), findsNothing);
    expect(find.text('待预约'), findsNothing);
    expect(service.snapshots, 1);
    await t.tap(find.text('同步班次'));
    await t.pumpAndSettle();
    expect(find.byType(QrImageView), findsOneWidget);
    expect(service.temporaryRequests, ['1']);
    expect(service.requests, isEmpty);
    expect(service.cancellations, isEmpty);
  });

  testWidgets(
      'ride resume renews yesterday’s pass read-only and a failed renewal cannot auto-book on retry',
      (t) async {
    SharedPreferences.setMockInitialValues({'autoReservationEnabled': true});
    var current = DateTime(2080, 6, 1, 8);
    data = RideData(service, _History(), clock: () => current);
    service.bookings = [_booking(1, '08:15')];
    await t.pumpWidget(_page(data, _Screen()));
    await t.pumpAndSettle();
    expect(find.byType(QrImageView), findsOneWidget);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    current = DateTime(2080, 6, 2, 8);
    service.expectedDay = '2080-06-02';
    service.buses = [
      {..._bus(5, '08:20'), 'abscissa': service.expectedDay}
    ];
    service.bookings = [];
    service.unavailable = true;
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(find.byType(QrImageView), findsNothing);
    expect(find.text('重新加载'), findsOneWidget);
    expect(service.schedules, 2);
    expect(service.snapshots, 2);
    expect(
        readSchedule(
            await SharedPreferences.getInstance(), service.expectedDay),
        service.buses);
    service.unavailable = false;
    await t.tap(find.text('重新加载'));
    await t.pumpAndSettle();
    expect(find.text('08:20'), findsOneWidget);
    expect(find.textContaining('6月2日'), findsOneWidget);
    expect(find.text('预约这班车'), findsOneWidget);
    expect(service.requests, isEmpty);
    expect(service.cancellations, isEmpty);
    expect(service.schedules, 2);
  });

  testWidgets(
      'ride expiry hides the expanded code without polling or booking the next trip',
      (t) async {
    SharedPreferences.setMockInitialValues(
        {'autoReservationEnabled': true, 'safariStyleEnabled': true});
    var current = DateTime(2080, 6, 1, 8);
    data = RideData(service, _History(), clock: () => current);
    service.buses = [_bus(1, '08:15'), _bus(2, '08:50')];
    service.bookings = [_booking(1, '08:15')];
    await t.pumpWidget(_page(data, _Screen()));
    await t.pumpAndSettle();
    await t.tap(find.byType(QrImageView));
    await t.pumpAndSettle();
    expect(find.textContaining('$_day 08:15'), findsOneWidget);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    current = DateTime(2080, 6, 1, 8, 15);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(service.snapshots, 1);
    expect(find.byType(QrImageView), findsOneWidget);
    current = DateTime(2080, 6, 1, 8, 46);
    await t.pump(const Duration(minutes: 31));
    await t.pumpAndSettle();
    expect(find.byType(QrImageView, skipOffstage: false), findsNothing);
    expect(find.text('乘车时段已更新，请返回查看'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('08:50'), findsOneWidget);
    expect(service.snapshots, 2);
    expect(service.requests, isEmpty);
    expect(service.cancellations, isEmpty);
  });

  testWidgets('expanded code leaves the ride window when the clock is set back',
      (t) async {
    SharedPreferences.setMockInitialValues({'safariStyleEnabled': true});
    var current = DateTime(2080, 6, 1, 8);
    data = RideData(service, _History(), clock: () => current);
    service.bookings = [_booking(1, '08:15')];
    await t.pumpWidget(_page(data, _Screen()));
    await t.pumpAndSettle();
    await t.tap(find.byType(QrImageView));
    await t.pumpAndSettle();
    expect(find.textContaining('$_day 08:15'), findsOneWidget);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    current = DateTime(2080, 6, 1, 7, 44);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(find.byType(QrImageView, skipOffstage: false), findsNothing);
    expect(find.text('乘车时段已更新，请返回查看'), findsOneWidget);
    expect(service.codeRequests, ['1']);
    expect(service.requests, isEmpty);
  });

  testWidgets(
      'expanded pass still expires if a different slot drops out and the next read fails',
      (t) async {
    SharedPreferences.setMockInitialValues({'safariStyleEnabled': true});
    var current = DateTime(2080, 6, 1, 8);
    data = RideData(service, _History(), clock: () => current);
    service.buses = [_bus(1, '08:15', _back), _bus(2, '07:35')];
    service.bookings = [_booking(1, '08:15', _back)];
    await t.pumpWidget(_page(data, _Screen()));
    await t.pumpAndSettle();
    await t.tap(find.byType(QrImageView).first);
    await t.pumpAndSettle();
    expect(find.textContaining('$_day 08:15'), findsOneWidget);
    service.unavailable = true;
    current = DateTime(2080, 6, 1, 8, 6);
    await t.pump(const Duration(minutes: 6));
    await t.pumpAndSettle();
    expect(service.snapshots, 2);
    expect(find.textContaining('$_day 08:15'), findsOneWidget);
    current = DateTime(2080, 6, 1, 8, 46);
    await t.pump(const Duration(minutes: 40));
    await t.pumpAndSettle();
    expect(find.byType(QrImageView, skipOffstage: false), findsNothing);
    expect(find.text('乘车时段已更新，请返回查看'), findsOneWidget);
    expect(service.snapshots, 2);
    expect(service.requests, isEmpty);
  });

  testWidgets(
      'the foreground ride clock advances across midnight and discards a late code',
      (t) async {
    SharedPreferences.setMockInitialValues({'autoReservationEnabled': true});
    var current = DateTime(2080, 6, 1, 23, 59, 58);
    data = RideData(service, _History(), clock: () => current);
    service.buses = [_bus(1, '23:50')];
    service.bookings = [_booking(1, '23:50')];
    final firstResult = Completer<String>();
    service.pending['1'] = firstResult;
    await t.pumpWidget(_page(data, _Screen()));
    await t.pump();
    expect(service.codeRequests, ['1']);
    current = DateTime(2080, 6, 2);
    service.expectedDay = '2080-06-02';
    service.buses = [
      {..._bus(5, '00:20'), 'abscissa': service.expectedDay}
    ];
    service.bookings = [];
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
    firstResult.complete('expired-code');
    await t.pumpAndSettle();
    expect(find.byType(QrImageView), findsNothing);
    expect(find.text('00:20'), findsOneWidget);
    expect(service.requests, isEmpty);
    expect(service.schedules, 2);
    expect(service.snapshots, 2);
  });

  testWidgets(
      'an overnight reservation write finishes once before the passive refresh',
      (t) async {
    var current = DateTime(2080, 6, 1, 8);
    data = RideData(service, _History(), clock: () => current);
    service.writing = Completer<void>();
    await t.pumpWidget(_page(data, _Screen()));
    await t.pumpAndSettle();
    await t.tap(find.text('预约这班车'));
    await t.pump();
    expect(service.requests, hasLength(1));
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    current = DateTime(2080, 6, 2, 8);
    service.expectedDay = '2080-06-02';
    service.buses = [
      {..._bus(5, '08:20'), 'abscissa': service.expectedDay}
    ];
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    expect(service.schedules, 1);
    expect(find.text('08:15'), findsNothing);
    service.writing!.complete();
    await t.pumpAndSettle();
    expect(find.text('08:20'), findsOneWidget);
    expect(service.requests, hasLength(1));
    expect(service.schedules, 2);
    expect(service.cancellations, isEmpty);
  });

  testWidgets(
      'ride auto-booking runs only once for the preferred trip across resize and retry',
      (t) async {
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({'autoReservationEnabled': true});
    service.buses = [_bus(1, '08:15'), _bus(2, '08:15', _back)];
    service.writing = Completer<void>();
    await t.pumpWidget(_page(data, _Screen()));
    await t.pump();
    expect(service.requests, [('2', _day, '12')]);
    expect(find.text('正在预约班车'), findsOneWidget);
    t.view.physicalSize = const Size(951, 669);
    t.view.devicePixelRatio = 1;
    await t.pump(const Duration(seconds: 3));
    expect(find.text('刷新登录状态'), findsNothing);
    service.writing!.completeError(StateError('response lost'));
    await t.pumpAndSettle();
    expect(find.text('同步班次'), findsOneWidget);
    service.bookings = [_booking(20, '08:15', _back)];
    await t.tap(find.text('同步班次'));
    await t.pumpAndSettle();
    expect(find.byType(QrImageView), findsOneWidget);
    expect(service.requests, hasLength(1));
    expect(service.cancellations, isEmpty);
  });

  testWidgets('Duo shows a brightness toggle only in manual mode', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(466, 678);
    t.view.padding = const FakeViewPadding(right: 84, bottom: 34);
    addTearDown(t.view.reset);
    final screen = _Screen();
    await t.pumpWidget(_page(data, screen));
    await t.pumpAndSettle();
    expect(find.byTooltip('使用乘车亮度'), findsNothing);
    expect(screen.value, isNull);

    final prefs = await SharedPreferences.getInstance();
    final ride = t.state<RidePageState>(find.byType(RidePage));
    for (final mode in BrightnessControlMode.values) {
      await prefs.setInt('brightnessMode', mode.index);
      await ride.refreshSettings();
      await t.pumpAndSettle();
      final toggle = find.byTooltip('使用乘车亮度');
      final refresh = find.byTooltip('刷新乘车信息');
      expect(refresh.hitTestable(), findsOneWidget);
      expect(screen.value != null, mode == BrightnessControlMode.auto);
      if (mode == BrightnessControlMode.manual) {
        expect(toggle.hitTestable(), findsOneWidget);
        expect(t.getCenter(toggle).dx, lessThan(t.getCenter(refresh).dx));
      } else {
        expect(toggle, findsNothing);
        expect(find.byTooltip('恢复系统亮度'), findsNothing);
      }
    }
  });

  testWidgets(
      'manual ride booking and cancellation use exact ids and guard duplicate taps',
      (t) async {
    SharedPreferences.setMockInitialValues({'brightnessMode': 1});
    final screen = _Screen();
    await t.pumpWidget(_page(data, screen));
    await t.pumpAndSettle();
    expect(service.requests, isEmpty);
    await t.tap(find.byTooltip('使用乘车亮度'));
    await t.pumpAndSettle();
    expect(screen.value, isNotNull);
    await t.tap(find.byTooltip('恢复系统亮度'));
    await t.pumpAndSettle();
    expect(screen.value, isNull);
    service.writing = Completer<void>();
    await t.tap(find.text('预约这班车'));
    await t.tap(find.text('预约这班车'));
    await t.pump();
    expect(service.requests, [('1', _day, '11')]);
    expect(find.byTooltip('刷新乘车信息'), findsNothing);
    service.bookings = [_booking(80, '08:15')];
    service.writing!.complete();
    await t.pumpAndSettle();
    await t.tap(find.text('取消预约'));
    await t.pumpAndSettle();
    expect(service.cancellations, isEmpty);
    await t.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.text('取消预约')));
    await t.pumpAndSettle();
    expect(service.cancellations, [('80', '180')]);
    expect(find.byType(QrImageView), findsNothing);
    expect(find.text('预约这班车'), findsOneWidget);
    expect(service.requests, hasLength(1));
  });

  testWidgets('ride reservation read failure never initiates auto-booking',
      (t) async {
    SharedPreferences.setMockInitialValues({'autoReservationEnabled': true});
    service.unavailable = true;
    await t.pumpWidget(_page(data, _Screen()));
    await t.pumpAndSettle();
    expect(find.text('暂时无法加载班车'), findsOneWidget);
    expect(find.textContaining('private'), findsNothing);
    expect(find.text('刷新登录状态'), findsOneWidget);
    expect(service.requests, isEmpty);
    service.unavailable = false;
    service.bookings = [_booking(80, '08:15')];
    await t.tap(find.text('重新加载'));
    await t.pumpAndSettle();
    expect(find.byType(QrImageView), findsOneWidget);
    expect(service.requests, isEmpty);
  });

  testWidgets(
      'ride shows a fully booked personal trip without exposing it as an available departure',
      (t) async {
    SharedPreferences.setMockInitialValues({'autoReservationEnabled': true});
    service.buses = [];
    service.bookings = [
      {..._booking(8, '08:15'), 'resource_id': 4},
      {..._booking(12, '09:00'), 'resource_id': 6},
    ];
    await t.pumpWidget(_page(data, _Screen()));
    await t.pumpAndSettle();
    expect(service.snapshots, 1);
    expect(find.byType(QrImageView), findsOneWidget);
    expect(service.requests, isEmpty);
    expect((await SharedPreferences.getInstance()).getString('cachedBusData'),
        isNull);
    await t.tap(find.text('取消预约'));
    await t.pumpAndSettle();
    expect(service.cancellations, isEmpty);
    await t.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.text('取消预约')));
    await t.pumpAndSettle();
    expect(find.text('当前时段暂无班车'), findsOneWidget);
    expect(service.cancellations, [('8', '108')]);
    expect(service.requests, isEmpty);
  });

  test(
      'ride keeps an unlisted booked variant ahead of another offer and never sends an empty period',
      () async {
    service.bookings = [_booking(2, '08:15', _back)];
    final trips = await data.upcoming();
    final tickets = await data.tickets(trips, includeUnlisted: true);
    expect(tickets.map((t) => t.status),
        [TicketStatus.booked, TicketStatus.available]);
    final full = tickets.first;
    expect(full.cardState['canCancel'], isFalse);
    expect(data.allowsAutomaticReservation(full.departure), isFalse);
    await expectLater(data.reserve(full.departure), throwsStateError);
    expect(service.requests, isEmpty);
    expect(service.snapshots, 1);
  });

  testWidgets('empty ride board can open the timetable', (t) async {
    int opens = 0;
    await t.pumpWidget(MaterialApp(
        home: RideBoard(cards: const [], onOpenSchedule: () => opens++)));
    await t.pumpAndSettle();
    await t.tap(find.text('查看班次'));
    expect(opens, 1);
  });

  testWidgets('ride rejects malformed service rows before any auto-booking',
      (t) async {
    SharedPreferences.setMockInitialValues({'autoReservationEnabled': true});
    service.buses = [
      _bus(1, '08:15'),
      _bus(2, '08:15', _back)..remove('bus_id')
    ];
    await t.pumpWidget(_page(data, _Screen()));
    await t.pumpAndSettle();
    expect(find.text('重新加载'), findsOneWidget);
    expect(service.requests, isEmpty);
    // The personal read runs in parallel, but a broken timetable still
    // blocks all actions, even if a booking response arrives first.
    expect(service.snapshots, 1);
    service.buses = [];
    await t.tap(find.text('重新加载'));
    await t.pumpAndSettle();
    expect(find.text('当前时段暂无班车'), findsOneWidget);
    expect(service.requests, isEmpty);
  });

  testWidgets(
      'ride missing QR offers a read-only retry and keeps the tabletop controls below the hinge',
      (t) async {
    addTearDown(t.view.reset);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(669, 951);
    t.view.padding = const FakeViewPadding(top: 82, bottom: 34);
    const fold = Rect.fromLTRB(0, 455.5, 669, 495.5);
    t.view.displayFeatures = [
      const ui.DisplayFeature(
          bounds: fold,
          type: ui.DisplayFeatureType.fold,
          state: ui.DisplayFeatureState.postureHalfOpened),
    ];
    service.bookings = [_booking(10, '08:15')];
    service.pending['10'] = Completer<String>()..complete('');
    await t.pumpWidget(_page(data, _Screen()));
    await t.pumpAndSettle();
    expect(find.byType(QrImageView), findsNothing);
    expect(t.getRect(find.text('同步班次')).top, greaterThan(fold.bottom));
    service.pending.clear();
    await t.tap(find.text('同步班次'));
    await t.pumpAndSettle();
    expect(t.getRect(find.byType(QrImageView)).bottom, lessThan(fold.top));
    expect(t.getRect(find.text('取消预约')).top, greaterThan(fold.bottom));
    expect(service.requests, isEmpty);
    expect(service.cancellations, isEmpty);
  });

  testWidgets(
      'ride selection and QR survive actual Duo rotations with large text and opposing safe edges',
      (t) async {
    addTearDown(t.view.reset);
    t.view.devicePixelRatio = 1;
    final selected = <int>[];
    const book = Rect.fromLTRB(455.5, 0, 495.5, 669);
    const table = Rect.fromLTRB(0, 455.5, 669, 495.5);
    for (final layout in [
      (
        const Size(466, 678),
        const FakeViewPadding(right: 84, bottom: 34),
        null
      ),
      (
        const Size(951, 669),
        const FakeViewPadding(right: 84, bottom: 34),
        book
      ),
      (const Size(951, 669), const FakeViewPadding(left: 84, bottom: 34), book),
      (const Size(669, 951), const FakeViewPadding(top: 82, bottom: 34), table),
      (const Size(320, 520), const FakeViewPadding(top: 24, bottom: 24), null),
    ]) {
      final (size, insets, fold) = layout;
      final barHeight = (size.width == 669 || size.width == 320) ? 68.0 : 0.0;
      final bounds = Rect.fromLTRB(
          insets.left, 0, size.width - insets.right, size.height - barHeight);
      t.view.physicalSize = size;
      t.view.padding = insets;
      t.view.viewPadding = insets;
      t.view.displayFeatures = [
        if (fold != null)
          ui.DisplayFeature(
            bounds: fold,
            type: ui.DisplayFeatureType.fold,
            state: ui.DisplayFeatureState.postureHalfOpened,
          )
      ];
      await t.pumpWidget(MaterialApp(
        theme: shuttleTheme(Colors.blue,
            size.width == 951 ? Brightness.light : Brightness.dark),
        home: Builder(
            builder: (context) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                      textScaler:
                          TextScaler.linear(size.width == 320 ? 2 : 1.3)),
                  child: Padding(
                    padding: EdgeInsets.only(bottom: barHeight),
                    child: ShuttleViewport(
                        bounds: bounds,
                        child: RideBoard(
                          cards: const [_code, _long],
                          onSelect: selected.add,
                          onRefresh: () async {},
                          onToggleBrightness: () {},
                        )),
                  ),
                )),
      ));
      await t.pumpAndSettle();
      if (selected.isEmpty) {
        await t.drag(find.byType(TabBarView), const Offset(-330, 0));
        await t.pumpAndSettle();
      }
      expect(selected, [1], reason: '$size');
      final code = find.byType(QrImageView);
      expect(code, findsOneWidget);
      expect(t.widget<QrImageView>(code).backgroundColor, Colors.white);
      final qr = t.getRect(code);
      expect(qr.width, closeTo(qr.height, 0.001));
      expect(qr.width, greaterThanOrEqualTo(200));
      expect(qr.left, greaterThan(bounds.left));
      expect(qr.right, lessThan(bounds.right));
      if (size.width != 320) {
        expect(qr.top, greaterThan(insets.top));
        expect(qr.bottom, lessThan(bounds.bottom - insets.bottom));
      }
      if (fold == book) expect(qr.left, greaterThan(book.right));
      if (fold == table) expect(qr.bottom, lessThan(table.top));
      expect(t.takeException(), isNull);
    }
  });
}
