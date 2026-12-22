import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:marchkov_helper/models/auth_challenge.dart';
import 'package:marchkov_helper/models/auth_exception.dart';
import 'package:marchkov_helper/providers/auth_provider.dart';
import 'package:marchkov_helper/repositories/auth_repository.dart';
import 'package:marchkov_helper/services/reservation_service.dart';
import 'package:marchkov_helper/services/ride_history_service.dart';
import 'package:marchkov_helper/services/user_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _date = '2080-06-01';
const _time = '$_date 16:30';
const _old = 'session=1';
const _fresh = 'session=2';

/// The first login creates a session today. A 10042 must still trigger
/// recovery even though the daily background refresh isn't due.
class _Repository extends Fake implements AuthRepository {
  int logins = 0, logouts = 0, restores = 0;
  AuthFailure? failure;
  Completer<void>? renewing;
  Completer<void>? release;
  String _cookie = '';

  @override
  String username = '';
  @override
  String password = '';
  @override
  String get loginResponse => '登录成功';
  @override
  Future<String> get cookies async => _cookie;

  @override
  Future<void> loadCredentials() async {
    restores++;
  }

  @override
  Future<void> login(String username, String password,
      {AuthVerification? verification}) async {
    logins++;
    if (logins > 1) {
      if (renewing != null && !renewing!.isCompleted) renewing!.complete();
      if (release != null) await release!.future;
      if (failure != null) throw AuthException.failure(failure!);
    }
    this.username = username;
    this.password = password;
    _cookie = 'session=$logins';
  }

  @override
  Future<void> logout() async {
    logouts++;
    username = password = _cookie = '';
  }
}

http.Response _json(Map<String, Object?> body) => http.Response(
      jsonEncode(body),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

http.Response _expired(Object code) => _json({'e': code});

String _route(http.Request request) {
  final name = request.url.pathSegments.last;
  final query = request.url.queryParameters;
  return switch (name) {
    'my-list-time' => '$name:${query['status']}',
    'get-sign-qrcode' => '$name:${query['type']}',
    _ => name,
  };
}

http.Response _success(http.Request request) {
  final payload = switch (request.url.pathSegments.last) {
    'list-page' => {
        'list': [
          {
            'id': 4,
            'name': '新燕园→燕园',
            'table': {
              'date': [
                {
                  'row': {'margin': 1, 'status': 1},
                  'abscissa': _date,
                  'yaxis': '16:30',
                  'time_id': 34,
                }
              ]
            }
          }
        ]
      },
    'my-list-time' => {
        'data': [
          {
            'id': 90,
            'status_name': '已签到',
            'resource_name': '新燕园→燕园',
            'appointment_tim': _time,
          }
        ]
      },
    'get-sign-qrcode' => {
        'code': 'test-code',
        'name': 'Test\r\n000001\r\nScience',
      },
    _ => throw StateError('Unexpected route ${request.url.path}'),
  };
  return _json({'e': '0', 'd': payload});
}

typedef _Read = Future<Object?> Function(AuthProvider auth);

/// Only the particular status that expired may be repeated.
Future<List<int>> _readHistory(AuthProvider auth) async =>
    (await RideHistoryService(auth).getRideHistory())
        .map((ride) => ride.id)
        .toList();

final _reads = <String, ({String route, _Read read, Object value})>{
  'bus routes': (
    route: 'list-page',
    read: (a) async =>
        (await ReservationService(a).fetchBusRoutes(1, _date)).single.id,
    value: 4,
  ),
  'raw timetable': (
    route: 'list-page',
    read: (a) async => jsonDecode(
        await ReservationService(a).fetchReservationData(_date))['e'],
    value: '0',
  ),
  'scheduled buses': (
    route: 'list-page',
    read: (a) async =>
        (await ReservationService(a).getAllBuses([_date])).single['time_id'],
    value: 34,
  ),
  'current reservations': (
    route: 'my-list-time:2',
    read: (a) async =>
        (await ReservationService(a).fetchMyReservations()).single['id'],
    value: 90,
  ),
  'recent reservations': (
    route: 'my-list-time:0',
    read: (a) async =>
        (await ReservationService(a).fetchRecentReservations()).single['id'],
    value: 90,
  ),
  'booked code': (
    route: 'get-sign-qrcode:0',
    read: (a) => ReservationService(a).getReservationQRCode('90', '701'),
    value: 'test-code',
  ),
  'temporary code': (
    route: 'get-sign-qrcode:1',
    read: (a) => ReservationService(a).getTempQRCode('4', _time),
    value: 'test-code',
  ),
  'profile': (
    route: 'get-sign-qrcode:1',
    read: (a) => UserService(a).fetchUserInfo(),
    value: {'name': 'Test', 'studentId': '000001', 'college': 'Science'},
  ),
  for (final status in [4, 5])
    'history $status': (
      route: 'my-list-time:$status',
      read: _readHistory,
      value: [90]
    ),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Repository repo;
  late AuthProvider auth;
  late ReservationService service;
  late List<http.Request> calls;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    repo = _Repository();
    auth = AuthProvider(repository: repo);
    await auth.login('test-user', 'old');
    service = ReservationService(auth);
    calls = [];
  });
  tearDown(() => auth.dispose());

  Future<void> offline(
    FutureOr<http.Response> Function(http.Request) respond,
    Future<void> Function() run,
  ) =>
      http.runWithClient(
          run,
          () => MockClient((request) async {
                calls.add(request);
                return respond(request);
              }));

  void expectRecovery({required bool signedOut}) {
    expect(repo.restores, 1);
    expect(repo.logins, 2);
    expect(repo.logouts, signedOut ? 1 : 0);
    expect(auth.isLoggedIn, !signedOut);
    expect(auth.expirationCount, signedOut ? 1 : 0);
    if (!signedOut) expect(auth.cookies, _fresh);
  }

  Future<void> submit({required bool cancel}) async {
    if (cancel) {
      await service.cancelReservation('90', '701',
          resourceId: '4', date: _date, period: '34', departureTime: '16:30');
    } else {
      await service.makeReservation('4', _date, '34', departureTime: '16:30');
    }
  }

  for (final entry in _reads.entries) {
    final route = entry.value.route;
    final history = route == 'my-list-time:4' || route == 'my-list-time:5';
    for (final denied in [false, true]) {
      final outcome = denied ? 'E01 signs out' : 'only the expired GET retries';
      test('${entry.key}: $outcome', () async {
        if (denied) repo.failure = AuthFailure.credentials;
        await offline((req) {
          if (_route(req) == route && req.headers['cookie'] == _old) {
            return _expired(denied ? '10042' : 10042);
          }
          return _success(req);
        }, () async {
          final result = entry.value.read(auth);
          if (!denied) {
            expect(await result, entry.value.value);
          } else if (history || entry.key == 'profile') {
            // These services drop in-flight results when the user signs out.
            expect(await result, isEmpty);
          } else {
            await expectLater(result, throwsA(isA<AuthException>()));
          }
        });
        final requests = calls.where((r) => _route(r) == route).toList();
        expect(requests.map((r) => r.headers['cookie']),
            [_old, if (!denied) _fresh]);
        expect(requests.map((r) => r.url).toSet(), hasLength(1));
        expect(calls.every((r) => r.method == 'GET'), isTrue);
        expect(calls.map(_route), [
          if (history) ...['my-list-time:4', 'my-list-time:5'] else route,
          if (!denied) route,
        ]);
        expectRecovery(signedOut: denied);
      });
    }
  }

  for (final cancel in [false, true]) {
    final route = cancel ? 'single-time-cancel' : 'launch';
    for (final denied in [false, true]) {
      test('$route: never replay POST after ${denied ? 'E01' : 'renewal'}',
          () async {
        if (denied) repo.failure = AuthFailure.credentials;
        await offline((_) => _expired(cancel ? '10042' : 10042), () async {
          await expectLater(submit(cancel: cancel),
              denied ? throwsA(isA<AuthException>()) : throwsStateError);
        });
        expect(calls.single.method, 'POST');
        expect(_route(calls.single), route);
        expect(calls.single.headers['cookie'], _old);
        expectRecovery(signedOut: denied);
        if (!denied) {
          expect(service.allowsAutomaticReservation('4', _date, '34', '16:30'),
              isFalse);
        }
      });
    }
  }

  for (final denied in [false, true]) {
    test(
        'parallel 10042 replies share one ${denied ? 'failed' : 'successful'} renewal',
        () async {
      final started = Completer<void>();
      repo.renewing = Completer<void>();
      repo.release = Completer<void>();
      if (denied) repo.failure = AuthFailure.credentials;
      await offline((request) async {
        if (request.headers['cookie'] != _old) return _success(request);
        if (calls.length == 2) started.complete();
        await started.future;
        return _expired('10042');
      }, () async {
        final reads = [
          service.getReservationQRCode('90', '701'),
          ReservationService(auth).getTempQRCode('4', _time),
        ];
        try {
          await repo.renewing!.future.timeout(const Duration(seconds: 3));
          await Future<void>.delayed(Duration.zero);
          expect(repo.logins, 2);
        } finally {
          repo.release!.complete();
        }
        if (denied) {
          await Future.wait(
              reads.map((f) => expectLater(f, throwsA(isA<AuthException>()))));
        } else {
          expect(await Future.wait(reads), ['test-code', 'test-code']);
        }
      });
      expect(calls.map((r) => r.headers['cookie']), [
        _old,
        _old,
        if (!denied) ...[_fresh, _fresh]
      ]);
      expectRecovery(signedOut: denied);
    });
  }

  test('a second 10042 after recovery stops after one retry and signs out',
      () async {
    await offline((_) => _expired(10042), () async {
      await expectLater(
          service.fetchMyReservations(), throwsA(isA<AuthException>()));
    });
    expect(calls.map((r) => r.headers['cookie']), [_old, _fresh]);
    expectRecovery(signedOut: true);
    expect(auth.expirationReason, AuthFailure.expired);
  });

  for (final next in ['test-user', 'other-user']) {
    test('a prior session cannot sign out a new login as $next', () async {
      final started = Completer<void>();
      final reply = Completer<http.Response>();
      await offline((_) {
        started.complete();
        return reply.future;
      }, () async {
        final oldRequest = service.getTempQRCode('4', _time);
        await started.future;
        await auth.logout();
        await auth.login(next, 'new');
        reply.complete(_expired('10042'));
        await expectLater(oldRequest, throwsA(isA<AuthException>()));
      });
      expect(calls, hasLength(1));
      expect(repo.restores, 0);
      expect(repo.logins, 2);
      expect(repo.logouts, 1);
      expect(auth.username, next);
      expect(auth.isLoggedIn, isTrue);
      expect(auth.expirationCount, 0);
    });
  }

  test('a late 10042 for an old cookie reuses a sibling request’s renewal',
      () async {
    final started = Completer<void>();
    final reply = Completer<http.Response>();
    await offline((request) {
      if (request.headers['cookie'] == _fresh) return _success(request);
      if (_route(request) == 'get-sign-qrcode:0') {
        started.complete();
        return reply.future;
      }
      return _expired(10042);
    }, () async {
      final late = service.getReservationQRCode('90', '701');
      await started.future;
      expect(await service.getTempQRCode('4', _time), 'test-code');
      reply.complete(_expired('10042'));
      expect(await late, 'test-code');
    });
    expect(calls.map((r) => r.headers['cookie']), [_old, _old, _fresh, _fresh]);
    expectRecovery(signedOut: false);
  });

  test('a late POST rejection after a successful GET renewal is never retried',
      () async {
    final sending = Completer<void>();
    final reply = Completer<http.Response>();
    await offline((request) {
      if (request.method == 'POST') {
        sending.complete();
        return reply.future;
      }
      return request.headers['cookie'] == _old
          ? _expired(10042)
          : _success(request);
    }, () async {
      final mutation = submit(cancel: false);
      await sending.future;
      expect(await service.getTempQRCode('4', _time), 'test-code');
      reply.complete(_expired('10042'));
      await expectLater(mutation, throwsStateError);
    });
    expect(calls.map((r) => r.method), ['POST', 'GET', 'GET']);
    expect(calls.map((r) => r.headers['cookie']), [_old, _old, _fresh]);
    expectRecovery(signedOut: false);
  });

  test('a temporary network failure during renewal preserves the session',
      () async {
    repo.failure = AuthFailure.network;
    await offline((_) => _expired('10042'), () async {
      await expectLater(
          service.getTempQRCode('4', _time), throwsA(isA<AuthException>()));
    });
    expect(repo.logins, 2);
    expect(repo.logouts, 0);
    expect(auth.isLoggedIn, isTrue);
    expect(calls, hasLength(1));
  });

  final failures = <String, http.Response Function()>{
    'ordinary business rejection': () => _json({'e': 7, 'm': '没有余票'}),
    '10042 outside the error field': () => _json({'e': 7, 'm': '10042'}),
    'malformed response': () =>
        http.Response('<html>Gateway unavailable</html>', 200),
    'server failure': () => http.Response('Unavailable', 503),
    'timeout': () => throw TimeoutException('offline'),
    'network failure': () => throw http.ClientException('offline'),
  };
  for (final entry in failures.entries) {
    for (final method in ['GET', 'POST']) {
      test('$method ${entry.key} neither refreshes nor signs out', () async {
        await offline((_) => entry.value(), () async {
          final result = method == 'GET'
              ? service.fetchMyReservations()
              : submit(cancel: false);
          await expectLater(result, throwsA(isA<Exception>()));
        });
        expect(calls.single.method, method);
        expect(repo.restores, 0);
        expect(repo.logins, 1);
        expect(repo.logouts, 0);
        expect(auth.isLoggedIn, isTrue);
      });
    }
  }
}
