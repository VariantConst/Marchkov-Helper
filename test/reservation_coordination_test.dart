import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:marchkov_helper/providers/auth_provider.dart';
import 'package:marchkov_helper/screens/reservation/reservation_data.dart';
import 'package:marchkov_helper/screens/ride/ride_data.dart';
import 'package:marchkov_helper/services/reservation_service.dart';
import 'package:marchkov_helper/services/ride_history_service.dart';

const _day = '2080-06-01';
const _bus = {
  'bus_id': 4,
  'abscissa': _day,
  'time_id': 34,
  'yaxis': '16:30',
  'route_name': '新燕园校区→燕园校区',
};
const _booked = {
  'id': 90,
  'hall_appointment_data_id': 701,
  'status': 7,
  'resource_id': 4,
  'appointment_tim': '$_day 16:30',
  'resource_name': '新燕园校区→燕园校区',
};

class _User extends AuthProvider {
  String _name = 'test-user';
  Completer<String>? pendingCookie;
  @override
  String get username => _name;
  @override
  bool get isLoggedIn => _name.isNotEmpty;
  @override
  Future<String> getLatestCookies() async =>
      pendingCookie?.future ?? 'fixture-only';
  void change(String name) {
    _name = name;
    notifyListeners();
  }
}

class _History extends Fake implements RideHistoryService {}

class _ObservedClient extends MockClient {
  _ObservedClient(super.handler);
  bool closed = false;

  @override
  void close() {
    closed = true;
    super.close();
  }
}

http.Response _response({List<dynamic>? rows}) => http.Response(
      jsonEncode({
        'e': 0,
        'm': '操作成功',
        'd': rows == null ? _booked : {'data': rows},
      }),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Future<void> _offline(
  Future<http.Response> Function(http.Request) responder,
  Future<void> Function() action,
) =>
    http.runWithClient(action, () => MockClient(responder));

void main() {
  late _User auth;
  late ReservationService service;
  late CampusSchedule timetable;
  late RideData ride;
  final now = DateTime(2080, 6, 1, 16, 10);
  final trip = Departure.fromBus(_bus);

  setUp(() {
    auth = _User();
    timetable = CampusSchedule(auth);
    service = ReservationService(auth);
    ride = RideData(service, _History(), clock: () => now);
  });
  tearDown(() => auth.dispose());

  test('booking one departure releases other passes before POST completion',
      () async {
    final started = Completer<void>(), release = Completer<void>();
    final preview = Completer<List<dynamic>>();
    final other = {..._booked, 'id': 92, 'appointment_tim': '$_day 16:28'};
    final parallel = {..._booked, 'id': 93, 'resource_id': 9};
    var reads = 0;
    await _offline((request) async {
      if (request.method == 'POST') {
        started.complete();
        await release.future;
        return _response();
      }
      reads++;
      return _response(rows: [_booked, other, parallel]);
    }, () async {
      final write = timetable.reserve(_bus);
      await started.future;
      final board = service.fetchMyReservations(
          nearby: now, onUnchanged: preview.complete);
      expect(await preview.future, [other, parallel]);
      expect(reads, 1);
      release.complete();
      await write;
      expect(await board, [_booked, other, parallel]);
      expect(reads, 2);
    });
  });

  test('a stale partial list can never replace the final booking list',
      () async {
    final early = Completer<http.Response>(), release = Completer<void>();
    final requested = Completer<void>();
    var previews = 0;
    await _offline((request) async {
      if (request.method == 'POST') {
        await release.future;
        return _response();
      }
      if (!requested.isCompleted) {
        requested.complete();
        return early.future;
      }
      return _response(rows: [_booked]);
    }, () async {
      final write = timetable.reserve(_bus);
      final board = service.fetchMyReservations(
          nearby: now, onUnchanged: (_) => previews++);
      await requested.future;
      release.complete();
      await write;
      expect(await board, [_booked]);
      early.complete(_response(rows: [
        {..._booked, 'id': 92, 'appointment_tim': '$_day 16:28'},
      ]));
      await Future<void>.delayed(Duration.zero);
      expect(previews, 0);
    });
  });

  test('a write outside the ride window cannot hold current passes', () async {
    final release = Completer<void>();
    var reads = 0;
    await _offline((request) async {
      if (request.method == 'POST') {
        await release.future;
        return _response();
      }
      reads++;
      return _response(rows: [
        _booked,
        {..._booked, 'appointment_tim': '$_day 18:30'}
      ]);
    }, () async {
      final write =
          timetable.reserve({..._bus, 'time_id': 42, 'yaxis': '18:30'});
      expect(await service.fetchMyReservations(nearby: now), [_booked]);
      expect(reads, 1);
      release.complete();
      await write;
    });
  });

  test('concurrent list reads share only the current in-flight request',
      () async {
    var reads = 0;
    await _offline((request) async {
      reads++;
      return _response(rows: [_booked]);
    }, () async {
      final other = ReservationService(auth);
      final results = await Future.wait([
        service.fetchMyReservations(),
        other.fetchMyReservations(nearby: now)
      ]);
      expect(results, [
        [_booked],
        [_booked]
      ]);
      expect(reads, 1);
      await other.fetchMyReservations();
      expect(reads, 2);
    });
  });

  test(
      'a stale tab cannot rebook until a new live list confirms external cancellation',
      () async {
    var posts = 0;
    await _offline((request) async {
      if (request.method == 'POST') {
        posts++;
        return _response();
      }
      return _response(rows: []);
    }, () async {
      await timetable.reserve(_bus);
      await expectLater(
          service.makeReservation('4', _day, '34'), throwsStateError);
      await timetable.reservations(now);
      await expectLater(
          service.makeReservation('4', _day, '34'), throwsStateError);
      await timetable.reservations(now);
      await service.makeReservation('4', _day, '34');
      expect(posts, 2);
    });
  });

  for (final cancel in [false, true]) {
    testWidgets(
        'stalled ${cancel ? "cancellation" : "reservation"} closes only its own client and releases waiting reads',
        (tester) async {
      final delayed = Completer<http.Response>();
      var attempts = 0;
      final clients = <_ObservedClient>[];
      await http.runWithClient(() async {
        final mutation = cancel
            ? timetable.cancel({..._bus, ..._booked})
            : timetable.reserve(_bus);
        final timeout = expectLater(mutation, throwsA(isA<TimeoutException>()));
        await tester.pump();
        expect(attempts, 1);
        final reading = service.fetchMyReservations();
        await tester.pump(const Duration(seconds: 17));
        expect(clients, hasLength(1));
        expect(clients.first.closed, isFalse);
        await tester.pump(const Duration(seconds: 2));
        await timeout;
        expect(clients.first.closed, isTrue);
        expect(await reading, [_booked]);
        expect(ride.allowsAutomaticReservation(trip), isFalse);
        delayed.complete(_response());
        await tester.pump();
        expect(attempts, 1);
      }, () {
        final client = _ObservedClient((request) async {
          if (request.method == 'POST') {
            attempts++;
            return delayed.future;
          }
          return _response(rows: [_booked]);
        });
        clients.add(client);
        return client;
      });
    });
  }

  testWidgets('a late cookie never dispatches a timed-out booking',
      (tester) async {
    var attempts = 0;
    await _offline((request) async {
      attempts++;
      return _response();
    }, () async {
      auth.pendingCookie = Completer<String>();
      final result = expectLater(
          timetable.reserve(_bus), throwsA(isA<TimeoutException>()));
      await tester.pump(const Duration(seconds: 19));
      await result;
      auth.pendingCookie!.complete('fixture-only');
      await tester.pump();
      expect(attempts, 0);
      expect(ride.allowsAutomaticReservation(trip), isFalse);
    });
  });

  test(
      'both tabs wait for the original write after a caller times out, other departures remain independent',
      () async {
    final started = Completer<void>(), release = Completer<void>();
    var posts = 0, gets = 0;
    await _offline((request) async {
      if (request.method == 'POST') {
        posts++;
        if (request.bodyFields['resource_id'] == '4') {
          started.complete();
          await release.future;
        }
        return _response();
      }
      gets++;
      return _response(rows: [_booked]);
    }, () async {
      final first = timetable.reserve(_bus);
      await started.future;
      await expectLater(
          first.timeout(Duration.zero), throwsA(isA<TimeoutException>()));
      expect(ride.allowsAutomaticReservation(trip), isFalse);
      await expectLater(
          service.makeReservation('4', _day, '34'), throwsStateError);
      await expectLater(
          timetable.cancel({..._bus, ..._booked}), throwsStateError);
      await timetable.reserve({..._bus, 'bus_id': 3});
      final qrRead = service.fetchMyReservations();
      final statusRead = timetable.reservations(now);
      await Future<void>.delayed(Duration.zero);
      expect(gets, 0);
      release.complete();
      await first;
      expect(await qrRead, [_booked]);
      expect((await statusRead).keys, ['4$_day 16:30']);
      expect(posts, 2);
      expect(gets, 2);
    });
  });

  test(
      'manual cancellation of a full bus suppresses only that automatic reservation and permits a deliberate rebooking',
      () async {
    final paths = <String>[];
    await _offline((request) async {
      paths.add(request.url.pathSegments.last);
      return _response();
    }, () async {
      final full = {..._bus, ..._booked}..remove('time_id');
      await timetable.cancel(full);
      expect(ride.allowsAutomaticReservation(trip), isFalse);
      expect(
          service.allowsAutomaticReservation('4', _day, '35', '17:30'), isTrue);
      expect(
          service.allowsAutomaticReservation('3', _day, '34', '16:30'), isTrue);
      await timetable.reserve(_bus);
      expect(paths, ['single-time-cancel', 'launch']);
    });
  });

  test(
      'a stale GET overlapping a write is replaced by a fresh GET without repeating the write',
      () async {
    final started = Completer<void>(), release = Completer<void>();
    int reads = 0, posts = 0;
    await _offline((request) async {
      if (request.method == 'POST') {
        posts++;
        return _response();
      }
      if (++reads == 1) {
        started.complete();
        await release.future;
        return _response(rows: []);
      }
      return _response(rows: [_booked]);
    }, () async {
      final reading = service.fetchMyReservations();
      await started.future;
      await timetable.reserve(_bus);
      release.complete();
      expect(await reading, [_booked]);
      expect(reads, 2);
      expect(posts, 1);
    });
  });

  test(
      'a lost response never triggers automatic resubmission, even after switching tabs',
      () async {
    int posts = 0;
    await _offline((request) async {
      posts++;
      throw http.ClientException('fixture-only');
    }, () async {
      await expectLater(
          timetable.reserve(_bus), throwsA(isA<http.ClientException>()));
      final fresh = ReservationService(auth);
      expect(
          fresh.allowsAutomaticReservation('4', _day, '34', '16:30'), isFalse);
      expect(posts, 1);
      auth.change('');
      auth.change('test-user');
      expect(
          ReservationService(auth)
              .allowsAutomaticReservation('4', _day, '34', '16:30'),
          isTrue);
      await expectLater(
          fresh.makeReservation('4', _day, '34'), throwsStateError);
      expect(posts, 1);
    });
  });

  test(
      'account change while resolving a request prevents dispatch under the new account',
      () async {
    int posts = 0;
    await _offline((request) async {
      posts++;
      return _response();
    }, () async {
      final gate = Completer<String>();
      auth.pendingCookie = gate;
      final action = timetable.reserve(_bus);
      auth.change('other-user');
      gate.complete('offline');
      await expectLater(action, throwsStateError);
      expect(posts, 0);
    });
  });
}
