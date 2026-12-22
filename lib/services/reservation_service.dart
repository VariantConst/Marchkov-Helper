import 'dart:async';
import 'wproc_client.dart';
import '../models/bus_route.dart';
import '../models/reservation.dart';
import 'package:http/http.dart' as http;
import '../providers/auth_provider.dart';
import 'package:intl/intl.dart';
import '../utils/iaaa_response_parser.dart';

bool _inWindow(DateTime start, DateTime now) =>
    start.difference(now).abs() < rideWindowEdge;

typedef _Slot = ({String resource, String date, String? period, String? time});

// Full departures can be absent from the public timetable. A cancellation
// then has the departure time but no timetable period ID.
bool _sameSlot(_Slot a, _Slot b) =>
    a.resource == b.resource &&
    a.date == b.date &&
    (a.period != null && b.period != null
        ? a.period == b.period
        : a.time == b.time);

/// Ride and schedule create different services, but use one signed-in account.
/// Keep only in-flight keys and per-departure intent in memory. No codes,
/// credentials or booking responses are held here.
class _ReservationSession {
  static final _sessions = Expando<_ReservationSession>();

  factory _ReservationSession(AuthProvider auth) {
    final previous = _sessions[auth];
    if (previous != null && previous._active) return previous;
    if (!auth.isLoggedIn || auth.username.isEmpty) {
      throw StateError('登录状态已失效');
    }
    return _sessions[auth] = _ReservationSession._(auth);
  }

  _ReservationSession._(this._auth)
      : _owner = _auth.username,
        _login = _auth.sessionId {
    _auth.addListener(_observeLogin);
  }

  final AuthProvider _auth;
  final String _owner;
  final int _login;
  final _pending = <_Slot, Completer<void>>{};
  final _attempted = <_Slot>{};
  // Protect a just-created reservation against another tab's stale cache.
  // The first read may lag the POST; subsequent live snapshots also reflect
  // changes made on the university website.
  final _booked = <_Slot, bool>{};
  final _reads = <(Uri, int), Future<WprocResponse>>{};
  int _revision = 0;
  bool _ended = false;
  bool get _active =>
      !_ended &&
      _auth.isLoggedIn &&
      _auth.username == _owner &&
      _auth.sessionId == _login;

  void _observeLogin() {
    if (_active) return;
    _ended = true;
    _auth.removeListener(_observeLogin);
    _attempted.clear();
    _booked.clear();
    _reads.clear();
  }

  void _check() {
    if (!_active) throw StateError('登录状态已改变，请重新加载');
  }

  Future<String> cookies() async {
    _check();
    final value = await _auth.getLatestCookies();
    _check();
    return value;
  }

  // Once a user cancels, or any attempt is made, reopening the ride tab
  // must never send another automatic request for the same departure.
  bool allowsAuto(_Slot slot) =>
      _active && !_attempted.any((other) => _sameSlot(other, slot));

  Future<T> write<T>(_Slot slot, Future<T> Function() send,
      {required bool cancel}) async {
    _check();
    if (_pending.keys.any((other) => _sameSlot(other, slot))) {
      throw StateError('该班次正在处理，请稍后刷新');
    }
    if (!cancel && _booked.keys.any((other) => _sameSlot(other, slot))) {
      throw StateError('该班次已预约，正在同步预约');
    }
    _pending[slot] = Completer<void>();
    _revision++;
    final today = DateTime.now().toIso8601String().split('T').first;
    _attempted.removeWhere((item) => item.date.compareTo(today) < 0);
    _booked.removeWhere((item, _) => item.date.compareTo(today) < 0);
    if (slot.date.length == 10) _attempted.add(slot);
    try {
      final result = await send();
      _check();
      _booked.removeWhere((other, _) => _sameSlot(other, slot));
      if (!cancel) _booked[slot] = false;
      return result;
    } finally {
      _revision++;
      _pending.remove(slot)!.complete();
    }
  }

  // Only concurrent reads of the same snapshot are shared. In particular
  // never join a request sent before the current write, or retain QR data.
  Future<WprocResponse> get(WprocClient client, Uri uri) {
    _check();
    final key = (uri, _revision);
    return _reads.putIfAbsent(
        key,
        () => client.get(uri).whenComplete(() {
              _reads.remove(key);
            }));
  }

  void _reconcile(List<dynamic> rows) {
    if (_booked.isEmpty) return;
    final active = <_Slot>[];
    for (final row in rows.whereType<Map>()) {
      if (row['status'].toString() != '7' || row['resource_id'] == null) {
        continue;
      }
      final start = DateTime.tryParse(row['appointment_tim'].toString().trim());
      if (start == null) continue;
      active.add((
        resource: row['resource_id'].toString(),
        date: DateFormat('yyyy-MM-dd').format(start),
        time: DateFormat('HH:mm').format(start),
        period: row['time_id']?.toString()
      ));
    }
    _booked.removeWhere((slot, checked) =>
        checked && !active.any((other) => _sameSlot(slot, other)));
    _booked.updateAll((slot, checked) => true);
  }

  // A ride window only depends on writes inside it. The full personal list
  // still waits for every relevant POST, including after a caller times out.
  Future<List<dynamic>> read(Future<List<dynamic>> Function() fetch,
      {DateTime? nearby,
      void Function(List<dynamic>)? onUnchanged,
      bool reconcile = false}) async {
    DateTime? startOf(_Slot slot) =>
        DateTime.tryParse('${slot.date} ${slot.time}');
    bool relevant(_Slot slot) {
      final start = startOf(slot);
      return nearby == null || start == null || _inWindow(start, nearby);
    }

    bool inScope(dynamic row) {
      if (nearby == null) return true;
      final start = DateTime.parse(row['appointment_tim'].toString().trim());
      return _inWindow(start, nearby);
    }

    while (true) {
      _check();
      final revision = _revision;
      final pending = _pending.entries.where((e) => relevant(e.key)).toList();
      if (pending.isNotEmpty) {
        // Release unaffected passes while a nearby departure is changing.
        // Never infer availability, issue a temporary code or permit a write
        // from this partial result. Recheck after the actual POST settles.
        if (onUnchanged != null &&
            pending.every((e) => startOf(e.key) != null)) {
          final busy = pending.map((e) => e.key).toList();
          unawaited(fetch().then((rows) {
            if (!_active || revision != _revision) return;
            final unchanged = rows.where(inScope).where((row) {
              final start =
                  DateTime.parse(row['appointment_tim'].toString().trim());
              final resource = int.tryParse(row['resource_id'].toString());
              return !busy.any((slot) =>
                  startOf(slot) == start &&
                  (resource == null || slot.resource == resource.toString()));
            }).toList();
            if (unchanged.isNotEmpty) onUnchanged(unchanged);
          }).catchError((Object _) {
            // The authoritative read below handles errors and recovery.
          }));
        }
        await Future.wait(pending.map((e) => e.value.future));
        continue;
      }
      final value = await fetch();
      _check();
      if (_revision != revision) continue;
      if (reconcile) _reconcile(value);
      return nearby == null ? value : value.where(inScope).toList();
    }
  }
}

class ReservationService {
  final AuthProvider _authProvider;
  late final _client = WprocClient(_authProvider);
  late final _session = _ReservationSession(_authProvider);

  ReservationService(this._authProvider);

  // Keep the session's pending-write barrier bounded even if the socket
  // hangs. Use a dedicated client per mutation so closing it never aborts
  // another departure. A timeout does not imply that the server rolled back.
  Future<Map<String, dynamic>> _submit(Uri uri, Map<String, String> fields) =>
      _client.submit(() async {
        const limit = Duration(seconds: 18);
        final elapsed = Stopwatch()..start();
        final cookies = await _session.cookies().timeout(limit);
        final remaining = limit - elapsed.elapsed;
        if (remaining <= Duration.zero) {
          throw TimeoutException('预约请求超时', limit);
        }
        final client = http.Client();
        try {
          return await client
              .post(uri, headers: {'Cookie': cookies}, body: fields)
              .timeout(remaining);
        } finally {
          client.close();
        }
      });

  Future<WprocResponse> _timetable(int hallId, String date) => _session.get(
      _client,
      Uri.https('wproc.pku.edu.cn', '/site/reservation/list-page', {
        'hall_id': hallId.toString(),
        'time': date,
        'p': '1',
        'page_size': '0',
      }));

  Future<List<BusRoute>> fetchBusRoutes(int hallId, String time) async {
    final data = (await _timetable(hallId, time)).data;
    if (!isSuccessfulWprocResponse(data)) throw Exception(data['m']);
    final list = data['d']['list'] as List;
    return list
        .map((json) => BusRoute(id: json['id'], name: json['name']))
        .toList();
  }

  Future<String> fetchReservationData(String date) async =>
      (await _timetable(1, date)).body;

  Future<List<dynamic>> getAllBuses(List<String> dateStrings) async {
    final responses =
        await Future.wait(dateStrings.map((date) => _timetable(1, date)));

    List<dynamic> allBuses = [];

    // 添加一个 Set 用于去重
    Set<String> busSet = {};

    // 遍历所有的响应结果
    for (var response in responses) {
      final data = response.data;

      if (isSuccessfulWprocResponse(data)) {
        List<dynamic> list = data['d']['list'];

        for (var bus in list) {
          var busId = bus['id'];
          var table = bus['table'];
          for (var key in table.keys) {
            var timeSlots = table[key];
            for (var slot in timeSlots) {
              if (slot['row']['margin'] > 0) {
                // 解析并格式化日期和时间
                String dateStr = slot['abscissa'].trim(); // 去除空格
                String timeStr = slot['yaxis'].trim(); // 除空格

                // 将日期和时间合并
                DateTime dateTime =
                    DateTime.parse('$dateStr ${timeStr.padLeft(5, '0')}');

                // 格式化日期和时间
                String normalizedDate =
                    DateFormat('yyyy-MM-dd').format(dateTime);
                String normalizedTime = DateFormat('HH:mm').format(dateTime);

                // 获取 time_id
                String timeId = slot['time_id'].toString();

                // 构建更加唯一的标识符，包括 busId 和 timeId
                String uniqueKey =
                    '${normalizedDate}_${normalizedTime}_${busId}_$timeId';

                // 如果未出现过，则添加至列表
                if (busSet.add(uniqueKey)) {
                  Map<String, dynamic> busInfo = {
                    'route_name': bus['name'],
                    'bus_id': busId,
                    'abscissa': normalizedDate,
                    'yaxis': normalizedTime,
                    'row': slot['row'],
                    'time_id': slot['time_id'],
                    'status': slot['row']['status'],
                  };

                  allBuses.add(busInfo);
                }
              }
            }
          }
        }
      } else {
        throw Exception(data['m']);
      }
    }

    return allBuses;
  }

  bool allowsAutomaticReservation(String resourceId, String date, String period,
          String departureTime) =>
      _session.allowsAuto((
        resource: resourceId,
        date: date,
        period: period,
        time: departureTime
      ));

  Future<Map<String, dynamic>> makeReservation(
      String resourceId, String date, String period,
      {String? departureTime}) async {
    final slot =
        (resource: resourceId, date: date, period: period, time: departureTime);
    return _session.write(slot, () async {
      final uri = Uri.parse('https://wproc.pku.edu.cn/site/reservation/launch');
      final data = await _submit(uri, {
        'resource_id': resourceId,
        'data': '[{"date": "$date", "period": $period, "sub_resource_id": 0}]',
      });

      if (!isSuccessfulWprocResponse(data) || data['m'] != '操作成功') {
        throw Exception(data['m']);
      }
      return {
        'id': data['d']['id'].toString(),
        'hall_appointment_data_id':
            data['d']['hall_appointment_data_id'].toString(),
      };
    }, cancel: false);
  }

  /// Restrict boarding reads to the displayed time window. While a write
  /// settles, [onUnchanged] may receive confirmed bookings for other trips.
  /// Only the returned future can authorize actions or temporary codes.
  Future<List<dynamic>> fetchMyReservations(
          {DateTime? nearby, void Function(List<dynamic>)? onUnchanged}) =>
      _bookingList(
          Uri.parse(
            'https://wproc.pku.edu.cn/site/reservation/my-list-time?p=1&page_size=0&status=2&sort_time=true&sort=asc',
          ),
          nearby: nearby,
          onUnchanged: onUnchanged);

  Future<List<dynamic>> _bookingList(Uri uri,
          {DateTime? nearby,
          void Function(List<dynamic>)? onUnchanged,
          bool reconcile = false}) async =>
      _session.read(() async {
        final data = (await _session.get(_client, uri)).data;
        if (!isSuccessfulWprocResponse(data)) throw Exception(data['m']);
        return data['d']['data'] as List<dynamic>;
      }, nearby: nearby, onUnchanged: onUnchanged, reconcile: reconcile);

  // 添加获取二维码的方法
  Future<String> getReservationQRCode(
      String id, String hallAppointmentDataId) async {
    final uri = Uri.parse(
      'https://wproc.pku.edu.cn/site/reservation/get-sign-qrcode'
      '?type=0&id=$id&hall_appointment_data_id=$hallAppointmentDataId',
    );

    return _qrCode(uri);
  }

  Future<String> _qrCode(Uri uri) async {
    final data = (await _client.get(uri)).data;
    if (!isSuccessfulWprocResponse(data)) throw Exception(data['m']);
    return data['d']['code'];
  }

  Future<String> getTempQRCode(String resourceId, String startTime) async {
    final uri = Uri.parse(
      'https://wproc.pku.edu.cn/site/reservation/get-sign-qrcode?type=1&resource_id=$resourceId&text=$startTime',
    );

    return _qrCode(uri);
  }

  Future<void> cancelReservation(
      String appointmentId, String hallAppointmentDataId,
      {String? resourceId,
      String? date,
      String? period,
      String? departureTime}) async {
    // Older callers supplied only the two server IDs. Those requests still
    // share the same guard for repeated cancellation of that reservation.
    final slot = (
      resource: resourceId ?? 'appointment:$appointmentId',
      date: date ?? hallAppointmentDataId,
      period: period,
      time: departureTime,
    );
    return _session.write(slot, () async {
      final uri = Uri.parse(
          'https://wproc.pku.edu.cn/site/reservation/single-time-cancel');
      final data = await _submit(uri, {
        'appointment_id': appointmentId,
        'data_id[0]': hallAppointmentDataId,
      });

      if (!isSuccessfulWprocResponse(data) || data['m'] != '操作成功') {
        throw Exception(data['m']);
      }
    }, cancel: true);
  }

  Future<List<dynamic>> fetchRecentReservations() async {
    final now = DateTime.now();
    final today = DateFormat('yyyy-MM-dd').format(now);
    final endDate = DateFormat('yyyy-MM-dd').format(now.add(Duration(days: 6)));
    final uri = Uri.parse(
      'https://wproc.pku.edu.cn/site/reservation/my-list-time?p=1&page_size=0&status=0&sort_time=true&sort=desc&date_sta=$today&date_end=$endDate',
    );

    return _bookingList(uri, reconcile: true);
  }
}
