import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:marchkov_helper/models/ride_info.dart';
import 'package:marchkov_helper/providers/auth_provider.dart';
import 'package:marchkov_helper/providers/ride_history_provider.dart';
import 'package:marchkov_helper/providers/visualization_settings_provider.dart';
import 'package:marchkov_helper/screens/visualization/check_in_time_histogram.dart';
import 'package:marchkov_helper/screens/visualization/checked_in_reserved_pie_chart.dart';
import 'package:marchkov_helper/screens/visualization/departure_time_bar_chart.dart';
import 'package:marchkov_helper/screens/visualization/history_data.dart';
import 'package:marchkov_helper/screens/visualization/history_layout.dart';
import 'package:marchkov_helper/screens/visualization/ride_calendar_card.dart';
import 'package:marchkov_helper/screens/visualization/ride_heatmap.dart';
import 'package:marchkov_helper/screens/visualization/visualization_page.dart';
import 'package:marchkov_helper/screens/visualization/yearly_summary/annual_data.dart';
import 'package:marchkov_helper/screens/visualization/yearly_summary/annual_summary_card.dart';
import 'package:marchkov_helper/screens/visualization/yearly_summary/campus_panorama.dart';
import 'package:marchkov_helper/services/ride_history_service.dart';
import 'package:marchkov_helper/widgets/display_division.dart';
import 'package:marchkov_helper/widgets/shuttle_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _out = '新燕园校区→燕园校区';
const _back = '燕园校区→新燕园校区';

RideInfo _ride(
  int id,
  String time, {
  String route = _out,
  String status = '已签到',
  String? sign,
}) =>
    RideInfo(
        id: id,
        appointmentTime: time,
        resourceName: route,
        statusName: status,
        appointmentSignTime: sign);

final _today = DateTime(2026, 12, 21, 14);
final _samples = [
  _ride(1, '2026-11-10 08:30', sign: '2026-11-10 08:28'),
  _ride(2, '2026-11-11 08:30', sign: '2026-11-11 08:32'),
  _ride(3, '2026-12-18 08:30', route: _back, status: '已预约'),
  _ride(4, '2026-12-18 17:30', route: _back, sign: '2026-12-18 17:26'),
  _ride(5, '2026-12-20 17:29', sign: '2026-12-20 17:25'),
];

List<RideInfo> _recent() => [
      for (int i = 1; i <= 26; i++)
        _ride(
            i,
            shiftDay(DateTime.now(), -i)
                .add(const Duration(hours: 8))
                .toString(),
            status: i % 7 == 0 ? '已预约' : '已签到',
            sign: shiftDay(DateTime.now(), -i)
                .add(const Duration(hours: 7, minutes: 58))
                .toString(),
            route: i.isEven ? _out : _back),
    ];

class _Session extends AuthProvider {
  @override
  bool isLoggedIn = true;
  @override
  String username = 'offline';
  @override
  Future<String> getLatestCookies() async => '';
  void end() {
    isLoggedIn = false;
    notifyListeners();
  }

  void start() {
    isLoggedIn = true;
    notifyListeners();
  }

  bool get observing => hasListeners;
}

http.Response _response([RideInfo? sample]) => http.Response.bytes(
    utf8.encode(jsonEncode({
      'e': 0,
      'd': {
        'data': [(sample ?? _samples.first).toJson()]
      }
    })),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'});

class _History with ChangeNotifier implements RideHistoryProvider {
  @override
  bool isLoading = false;
  @override
  bool isInitialized = true;
  @override
  String? error;
  @override
  List<RideInfo> rides = _recent();
  int calls = 0;
  @override
  Future<void> loadRideHistory() async {
    calls++;
    if (calls > 1) {
      error = null;
      notifyListeners();
    }
  }
}

Widget _screen(_History source,
        {double scale = 1, Brightness brightness = Brightness.light}) =>
    MultiProvider(
        providers: [
          ChangeNotifierProvider<RideHistoryProvider>.value(value: source),
          ChangeNotifierProvider(
              create: (_) => VisualizationSettingsProvider()),
        ],
        child: MaterialApp(
          theme: shuttleTheme(Colors.blue, brightness),
          builder: (context, child) {
            final query = MediaQuery.of(context);
            final bar = query.padding.right >= 80
                ? Rect.fromLTWH(query.size.width - 70, 210, 54, 54)
                : query.padding.left >= 80
                    ? const Rect.fromLTWH(16, 210, 54, 54)
                    : null;
            return VerticalBarRegion(
                bounds: bar,
                child: MediaQuery(
                  data: query.copyWith(
                      textScaler: TextScaler.linear(scale),
                      highContrast: scale > 1),
                  child: child!,
                ));
          },
          home: const VisualizationSettingsPage(),
        ));

const _tabs = ['预约日历', '热力图', '违约统计', '出发时间', '签到时间'];

Future<void> _tab(WidgetTester tester, String title) async {
  final key = find.byKey(ValueKey(title));
  final button = key.evaluate().isEmpty ? find.text(title).first : key;
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull, reason: title);
}

void _viewport(WidgetTester t, Size size, FakeViewPadding pad, [Rect? fold]) {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  t.view.padding = pad;
  t.view.viewPadding = pad;
  t.view.displayFeatures = [
    if (fold != null)
      ui.DisplayFeature(
          bounds: fold,
          type: ui.DisplayFeatureType.fold,
          state: ui.DisplayFeatureState.postureHalfOpened),
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({'isLoggedIn': true}));

  group('history session', () {
    test('an uninterrupted fetch still merges and persists responses',
        () async {
      final session = _Session();
      int count = 0;
      final result = await http.runWithClient(
        RideHistoryService(session).getRideHistory,
        () => MockClient((request) async {
          count++;
          return _response();
        }),
      );
      expect(result.single.id, 1);
      expect(count, 2);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('cachedRideHistory'), isNotNull);
      expect(session.observing, isFalse);
    });

    test('the two statuses run in parallel and pages share one refresh',
        () async {
      final session = _Session();
      final service = RideHistoryService(session);
      final release = Completer<void>();
      final calls = <String>[];
      await http.runWithClient(() async {
        final boarding = service.getRideHistory();
        final history = RideHistoryService(session).getRideHistory();
        await Future<void>.delayed(Duration.zero);
        expect(calls, unorderedEquals(['4', '5']));
        // Reading the cache is independent of a pending refresh.
        expect(await service.cachedRideHistory(), isEmpty);
        release.complete();
        for (final rows in await Future.wait([boarding, history])) {
          expect(rows.single.statusName, '已签到');
        }
        expect((await service.cachedRideHistory()).single.statusName, '已签到');
        expect(calls, hasLength(2));
        await service.getRideHistory();
        expect(calls, hasLength(4));
      },
          () => MockClient((request) async {
                final status = request.url.queryParameters['status']!;
                calls.add(status);
                if (status == '4') await release.future;
                // Status 5 wins when the same record appears twice, even if first back.
                return _response(_ride(1, '2025-03-01 08:20',
                    status: status == '4' ? '已预约' : '已签到'));
              }));
      expect(session.observing, isFalse);
    });

    test('a new login never joins or accepts a previous in-flight request',
        () async {
      final session = _Session();
      final service = RideHistoryService(session);
      final release = Completer<void>();
      int requests = 0;
      await http.runWithClient(() async {
        final old = service.getRideHistory();
        await Future<void>.delayed(Duration.zero);
        expect(requests, 2);
        session.end();
        session.start();
        final fresh = await service.getRideHistory();
        expect(fresh.single.id, 2);
        release.complete();
        expect(await old, isEmpty);
        expect((await service.cachedRideHistory()).single.id, 2);
      },
          () => MockClient((request) async {
                if (++requests > 2) return _response(_samples[1]);
                await release.future;
                return _response();
              }));
      expect(requests, 4);
      expect(session.observing, isFalse);
    });

    test('a failed page cannot partially replace history or block a retry',
        () async {
      final session = _Session();
      final service = RideHistoryService(session);
      int calls = 0;
      final prefs = await SharedPreferences.getInstance();
      await http.runWithClient(() async {
        await service.getRideHistory();
        final cache = prefs.getString('cachedRideHistory');
        await expectLater(service.getRideHistory(), throwsException);
        expect(prefs.getString('cachedRideHistory'), cache);
        await service.getRideHistory();
      },
          () => MockClient((request) async {
                if (++calls == 4) return http.Response('offline', 503);
                return _response(calls == 3 ? _samples[1] : _samples.first);
              }));
      expect(calls, 6);
      expect((await service.cachedRideHistory()).single.id, 1);
      expect(session.observing, isFalse);
    });

    test('history cache validates ownership and migrates dated legacy rides',
        () async {
      final session = _Session();
      final service = RideHistoryService(session);
      final prefs = await SharedPreferences.getInstance();
      final legacy = jsonEncode(CachedRideHistory(
          lastFetchDate: DateTime(2023, 2, 1),
          rides: [_ride(2, '2021-04-01 09:25')]).toJson());
      await prefs.setString('cachedRideHistory', legacy);
      expect(await service.cachedRideHistory(), isEmpty);
      await prefs.setString('username', session.username);
      expect((await service.cachedRideHistory()).single.id, 2);
      expect(prefs.getString('cachedRideHistory'), legacy);
      final result = await http.runWithClient(service.getRideHistory,
          () => MockClient((request) async => _response()));
      expect(result.map((ride) => ride.id), [1, 2]);
      session.username = 'other';
      await prefs.setString('username', 'other');
      expect(await service.cachedRideHistory(), isEmpty);
      final next = await http.runWithClient(service.getRideHistory,
          () => MockClient((request) async => _response()));
      expect(next.single.id, 1);
      session.end();
      expect(await service.cachedRideHistory(), isEmpty);
    });

    test('corrupt preferences do not prevent a full history refresh', () async {
      final session = _Session();
      final service = RideHistoryService(session);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('username', session.username);
      for (final bad in [
        '{',
        '{"rides": []}',
        '{"lastFetchDate":"2023-01-01","rides":42}',
        jsonEncode(CachedRideHistory(
            lastFetchDate: DateTime(2023), rides: [_ride(1, 'bad')]).toJson()),
      ]) {
        await prefs.setString('cachedRideHistory', bad);
        expect(await service.cachedRideHistory(), isEmpty);
        expect(prefs.getString('cachedRideHistory'), bad);
      }
      final result = await http.runWithClient(service.getRideHistory,
          () => MockClient((request) async => _response()));
      expect(result.single.id, 1);
      expect((await service.cachedRideHistory()).single.id, 1);
    });

    for (final phase in [
      'clearing preferences',
      'provider signed out',
      'same account signed in again',
      'switched account'
    ]) {
      test('stale response is discarded after $phase', () async {
        final session = _Session();
        final prefs = await SharedPreferences.getInstance();
        final started = Completer<void>();
        final answer = Completer<http.Response>();
        int requests = 0;
        final result = http.runWithClient(
            RideHistoryService(session).getRideHistory,
            () => MockClient((request) async {
                  if (++requests == 1) return _response();
                  started.complete();
                  return answer.future;
                }));
        await started.future;
        if (phase == 'clearing preferences') {
          await prefs.remove('isLoggedIn');
          await prefs.remove('cachedRideHistory');
        } else if (phase == 'provider signed out') {
          session.end();
        } else if (phase == 'same account signed in again') {
          session.end();
          session.start();
        } else {
          session.username = 'other';
        }
        answer.complete(_response());
        expect(await result, isEmpty);
        expect(prefs.getString('cachedRideHistory'), isNull);
        expect(session.observing, isFalse);
      });
    }

    test('disposing a history provider while loading does not notify again',
        () async {
      final session = _Session();
      final provider = RideHistoryProvider(session);
      int changes = 0;
      provider.addListener(() => changes++);
      await http.runWithClient(
          provider.loadRideHistory,
          () => MockClient((request) async {
                provider.dispose();
                session.end();
                return _response();
              }));
      expect(changes, 1);
      expect(provider.rides, isEmpty);
      expect(provider.isInitialized, isFalse);
      expect(session.observing, isFalse);
    });
  });

  group('history measures', () {
    test('dates are normalized and invalid or future departures stay out', () {
      final report = RideHistory([
        ..._samples.reversed,
        _ride(6, '2026-02-31 08:30'),
        _ride(7, 'not a date'),
        _ride(8, '2026-11-01 25:00'),
        _ride(9, '2026-12-21 15:00'),
        _ride(10, '2026-10-12 17:00', status: '其他状态'),
      ], now: _today);
      expect(report.trips.map((e) => e.ride.id), [10, 1, 2, 3, 4, 5]);
      expect(report.days[DateTime(2026, 12, 18)], hasLength(2));
      expect(report.classified, 5);
      expect(report.checked, 4);
      expect(report.missed, 1);
      expect(report.trips.first.status, '其他状态');
      expect(percentage(0, 0), '—');
    });

    test('day filters include the whole first day and the current day', () {
      final today = DateTime(2024, 3, 2, 17);
      final records = RideHistory([
        for (int age in [0, 2, 89, 90, 179, 180, 364, 365])
          _ride(age, shiftDay(today, -age).toString()),
      ], now: today);
      for (final (range, expected) in [
        (TimeRange.threeMonths, 3),
        (TimeRange.sixMonths, 5),
        (TimeRange.oneYear, 7),
        (TimeRange.all, 8)
      ]) {
        expect(records.filtered(range).trips, hasLength(expected));
      }
      expect(records.trips[6].date, DateTime(2024, 2, 29));
    });

    test('a rolling rate counts bookings, including repeated days and gaps',
        () {
      final report = RideHistory([
        _ride(1, '2026-01-01 08:00', status: '已预约'),
        _ride(2, '2026-01-01 09:00', status: '已违约'),
        _ride(3, '2026-01-30 12:00'),
        _ride(4, '2026-01-31 12:00'),
        _ride(5, '2026-03-31 09:30', status: '已预约'),
      ], now: _today);
      expect(report.trend.map((p) => (p.missed, p.total)),
          [(2, 2), (2, 3), (0, 2), (1, 1)]);
    });

    test(
        'directions, unclassified routes and signed minute edges stay distinct',
        () {
      final report = RideHistory([
        _ride(1, '2026-01-01 06:00', sign: '2026-01-01 05:47'),
        _ride(2, '2026-01-01 23:00', route: _back, sign: '2026-01-01 23:10'),
        _ride(3, '2026-01-01 04:00',
            route: '新燕园校区→200号校区', sign: '2026-01-01 03:59:30'),
        _ride(4, '2026-01-01 09:30',
            route: '200号校区→新燕园校区→西二旗→燕园校区', sign: 'unknown'),
        _ride(5, '2026-01-01 09:45',
            route: '校医院', status: '已预约', sign: '2026-01-01 09:45'),
      ], now: _today);
      final depart = DepartureCounts(report);
      expect(depart.firstHour, 4);
      expect(depart.totals, [2, 1, 2]);
      expect(depart.countAt(9), 2);
      final signs = SignCounts(report);
      expect(signs.total, 3);
      expect([signs.minutes.first, signs.near, signs.minutes.last], [1, 1, 1]);
      expect(SignCounts.label(0), '相差不足 1 分钟');
    });

    test(
        'annual highlights count exact time and route, with no invented ranking',
        () {
      final report = AnnualData(
          RideHistory([
            ..._samples,
            _ride(6, '2025-12-31 08:30'),
          ], now: _today),
          2026);
      expect(summaryYear(DateTime(2027, 1)), 2026);
      expect(summaryYear(DateTime(2026, 12)), 2026);
      expect(summaryYear(DateTime(2027, 2)), isNull);
      expect(report.days, hasLength(4));
      expect(report.months.last, 3);
      expect(report.activeMonths, 2);
      expect(report.favourite!.key, (route: _out, time: '08:30'));
      expect(report.favourite!.value, 2);
      expect(report.morning!.value, 3);
      expect(report.evening!.key, '17:30');
      expect(report.evening!.value, 1);
      expect(report.shareText, contains('5 次'));
      expect(report.shareText, isNot(contains('%')));
    });
  });
  testWidgets('history masks errors, retries and restores a date range',
      (t) async {
    addTearDown(t.view.reset);
    _viewport(
        t, const Size(466, 678), const FakeViewPadding(right: 84, bottom: 34));
    final source = _History()..error = 'private service detail';
    await t.pumpWidget(_screen(source));
    await t.pumpAndSettle();
    expect(find.text('预约历史加载失败'), findsOneWidget);
    expect(find.text('private service detail'), findsNothing);
    await t.tap(find.text('重新加载'));
    await t.pumpAndSettle();
    expect(source.calls, 2);
    await _tab(t, '预约日历');
    await t.tap(find.byTooltip('时间范围'));
    await t.pumpAndSettle();
    await t.tap(find.text('过去半年'));
    await t.pumpAndSettle();
    expect(find.text('半年'), findsOneWidget);
    expect(
        (await SharedPreferences.getInstance())
            .getString('selected_time_range'),
        TimeRange.sixMonths.toString());
    expect(find.byType(RideCalendarCard), findsOneWidget);
  });

  testWidgets('empty history has useful calendar and no fabricated charts',
      (t) async {
    addTearDown(t.view.reset);
    _viewport(
        t, const Size(320, 520), const FakeViewPadding(top: 28, bottom: 20));
    await t.pumpWidget(_screen(_History()..rides = []));
    await t.pumpAndSettle();
    if (find.text('查看预约日历').evaluate().isNotEmpty) {
      await t.tap(find.text('查看预约日历'));
      await t.pumpAndSettle();
    }
    expect(find.text('这一天没有乘车记录'), findsOneWidget);
    for (final (tab, message) in [
      ('热力图', '所选时段没有预约'),
      ('违约统计', '暂无可统计的预约'),
      ('出发时间', '所选时段没有预约'),
      ('签到时间', '暂无签到时间记录'),
    ]) {
      await _tab(t, tab);
      expect(find.text(message), findsOneWidget);
    }
  });

  testWidgets(
      'calendar and heatmap skip empty days and open both rides on a day',
      (t) async {
    addTearDown(t.view.reset);
    _viewport(t, const Size(812, 620), const FakeViewPadding());
    final report = RideHistory(_samples, now: _today);
    for (final calendar in [
      RideCalendarCard.fromHistory(report),
      RideHeatmap.fromHistory(report)
    ]) {
      await t.pumpWidget(MaterialApp(home: Scaffold(body: calendar)));
      await t.pumpAndSettle();
      expect(find.text('17:29'), findsOneWidget);
      await t.tap(find.byTooltip('上一个预约日'));
      await t.pumpAndSettle();
      expect(find.text('17:30'), findsOneWidget);
      expect(find.text('08:30'), findsOneWidget);
      expect(find.text('已违约'), findsOneWidget);
      await t.tap(find.byTooltip('上一个预约日'));
      await t.pumpAndSettle();
      expect(find.text('签到  08:32'), findsOneWidget);
      if (calendar is RideCalendarCard) {
        expect(find.text('2026 年 11 月'), findsOneWidget);
        await t.tap(find.text('今天'));
        await t.pumpAndSettle();
        expect(find.text('这一天没有乘车记录'), findsOneWidget);
      }
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('Duo places each history surface clear of both axes of the hinge',
      (t) async {
    addTearDown(t.view.reset);
    final source = _History();
    const book = Rect.fromLTRB(455.5, 0, 495.5, 669);
    const table = Rect.fromLTRB(0, 455.5, 669, 495.5);
    const poses = [
      (Size(466, 678), FakeViewPadding(right: 84, bottom: 34), null),
      (Size(951, 669), FakeViewPadding(right: 84, bottom: 34), book),
      (Size(951, 669), FakeViewPadding(left: 84, bottom: 34), book),
      (Size(669, 951), FakeViewPadding(top: 82, bottom: 34), table),
      (Size(951, 669), FakeViewPadding(right: 84, bottom: 34), null),
    ];
    for (final (size, pad, fold) in poses) {
      _viewport(t, size, pad, fold);
      await t.pumpWidget(_screen(source,
          brightness: fold == table ? Brightness.dark : Brightness.light));
      await t.pumpAndSettle();
      for (final tab in _tabs) {
        await _tab(t, tab);
        final title = t.getRect(find.text('预约历史'));
        expect(title.left, greaterThanOrEqualTo(pad.left));
        expect(title.top, greaterThanOrEqualTo(pad.top));
        final pane = t.getRect(find.byType(ReportPaper).first);
        expect(pane.left, greaterThanOrEqualTo(pad.left));
        expect(pane.right, lessThanOrEqualTo(size.width - pad.right));
        if (fold != null) {
          expect(pane.overlaps(fold), isFalse, reason: '$tab, $pane and $fold');
          final second = t.getRect(find.byType(ReportPaper).at(1));
          expect(second.overlaps(fold), isFalse,
              reason: '$tab, $second and $fold');
          if (fold == table) {
            expect(second.top, greaterThanOrEqualTo(fold.bottom));
          } else {
            expect(second.left, greaterThanOrEqualTo(fold.right));
          }
        }
      }
    }
    expect(source.calls, 1);
  });

  testWidgets('calendar selection survives posture changes', (t) async {
    addTearDown(t.view.reset);
    _viewport(t, const Size(380, 760), const FakeViewPadding());
    final report = RideHistory(_samples, now: _today);
    final app =
        MaterialApp(home: Scaffold(body: RideCalendarCard.fromHistory(report)));
    await t.pumpWidget(app);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('上个月'));
    await t.pumpAndSettle();
    expect(find.text('2026 年 11 月'), findsOneWidget);
    _viewport(t, const Size(856, 672), const FakeViewPadding());
    await t.pumpAndSettle();
    expect(find.text('签到  08:32'), findsOneWidget);
    expect(find.bySemanticsLabel('2026年11月11日，1 次预约'), findsOneWidget);
    await t.tap(find.byTooltip('下个月'));
    await t.pumpAndSettle();
    expect(find.text('2026 年 12 月'), findsOneWidget);
  });

  testWidgets('histograms and rolling rate inspect neighboring samples',
      (t) async {
    addTearDown(t.view.reset);
    _viewport(t, const Size(850, 660), const FakeViewPadding());
    final report = RideHistory(_samples, now: _today);
    for (final (page, before, next) in <(Widget, String, String)>[
      (
        DepartureTimeBarChart.fromHistory(report),
        '08:00 – 08:59',
        '09:00 – 09:59'
      ),
      (CheckInTimeHistogram.fromHistory(report), '提前 4 分钟', '提前 3 分钟'),
    ]) {
      await t.pumpWidget(MaterialApp(home: Scaffold(body: page)));
      await t.pumpAndSettle();
      expect(find.text(before), findsOneWidget);
      await t.tap(find.byTooltip('后一组'));
      await t.pumpAndSettle();
      expect(find.text(next), findsOneWidget);
    }
    await t.pumpWidget(MaterialApp(
        home: Scaffold(body: CheckedInReservedPieChart.fromHistory(report))));
    await t.pumpAndSettle();
    expect(find.text('2026年12月20日'), findsOneWidget);
    await t.tap(find.byTooltip('上一个日期'));
    await t.pumpAndSettle();
    expect(find.text('2026年12月18日'), findsOneWidget);
    expect(find.text('50.0%'), findsOneWidget);
    await t.tap(find.text('已签到'));
    await t.pumpAndSettle();
    expect(find.text('签到率'), findsOneWidget);
    expect(find.text('80.0%'), findsOneWidget);
  });

  testWidgets('annual report remembers real data and exposes share', (t) async {
    addTearDown(t.view.reset);
    _viewport(t, const Size(390, 740), const FakeViewPadding());
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: AnnualSummaryCard.fromHistory(
                year: 2026, history: RideHistory(_samples, now: _today)))));
    await t.pumpAndSettle();
    expect(find.byType(CampusPanorama), findsOneWidget);
    expect(find.text('2026 年班车手记'), findsOneWidget);
    expect(find.text('分享我的年度总结'), findsOneWidget);
    final shuffle = find.text('随机回顾一次预约');
    await t.ensureVisible(shuffle);
    await t.pumpAndSettle();
    await t.tap(shuffle);
    await t.pumpAndSettle();
    expect(find.byType(DayItinerary), findsOneWidget);
    expect(
        _samples,
        contains(t
            .widget<DayItinerary>(find.byType(DayItinerary))
            .trips
            .single
            .ride));
    expect(find.text('再看一次预约'), findsOneWidget);
  });

  testWidgets('narrow high contrast history works at double type size',
      (t) async {
    addTearDown(t.view.reset);
    _viewport(
        t, const Size(320, 568), const FakeViewPadding(top: 26, bottom: 20));
    await t
        .pumpWidget(_screen(_History(), scale: 2, brightness: Brightness.dark));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    for (final tab in _tabs) {
      await _tab(t, tab);
    }
  });
  testWidgets('history loading and retry never put a control on a folded seam',
      (t) async {
    addTearDown(t.view.reset);
    const book = Rect.fromLTRB(455.5, 0, 495.5, 669);
    const table = Rect.fromLTRB(0, 455.5, 669, 495.5);
    final source = _History()..isLoading = true;
    _viewport(t, const Size(951, 669),
        const FakeViewPadding(right: 84, bottom: 34), book);
    await t.pumpWidget(_screen(source));
    await t.pump();
    expect(t.getRect(find.byType(CircularProgressIndicator)).right,
        lessThan(book.left));
    expect(find.byType(DayItinerary), findsNothing);
    source.isLoading = false;
    source.error = 'Offline';
    _viewport(t, const Size(669, 951),
        const FakeViewPadding(top: 82, bottom: 34), table);
    await t.pumpWidget(_screen(source));
    await t.pumpAndSettle();
    expect(t.getRect(find.text('重新加载')).top, greaterThan(table.bottom));
  });

  testWidgets('the heatmap opens on a sparse older record', (t) async {
    addTearDown(t.view.reset);
    _viewport(t, const Size(840, 650), const FakeViewPadding());
    final history = RideHistory([
      _ride(1, '2023-02-18 08:30'),
      _ride(2, '2024-04-10 17:30'),
    ], now: _today);
    await t.pumpWidget(
        MaterialApp(home: Scaffold(body: RideHeatmap.fromHistory(history))));
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel('2024年4月10日，1 次预约').hitTestable(),
        findsOneWidget);
    await t.tap(find.byTooltip('上一个预约日'));
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel('2023年2月18日，1 次预约').hitTestable(),
        findsOneWidget);
    expect(find.text('08:30'), findsOneWidget);
  });

  testWidgets(
      'single-status records have well-defined rates and no phantom trend',
      (t) async {
    addTearDown(t.view.reset);
    _viewport(t, const Size(810, 590), const FakeViewPadding());
    for (final (status, rate) in [('已签到', '0.0%'), ('已预约', '100.0%')]) {
      final report = RideHistory([_ride(1, '2026-09-29 08:30', status: status)],
          now: _today);
      await t.pumpWidget(MaterialApp(
          home: Scaffold(body: CheckedInReservedPieChart.fromHistory(report))));
      await t.pumpAndSettle();
      expect(find.text(rate), findsNWidgets(2));
      expect(find.text('NaN%'), findsNothing);
      expect(t.takeException(), isNull);
    }
  });
}
