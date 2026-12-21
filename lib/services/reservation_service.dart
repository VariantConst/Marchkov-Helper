import 'dart:async';
import 'dart:convert';
import '../models/bus_route.dart';
import 'package:http/http.dart' as http;
import '../providers/auth_provider.dart';
import 'package:intl/intl.dart';
import '../utils/iaaa_response_parser.dart';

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

  _ReservationSession._(this._auth) : _owner = _auth.username {
    _auth.addListener(_observeLogin);
  }

  final AuthProvider _auth;
  final String _owner;
  final _pending = <_Slot>{};
  final _attempted = <_Slot>{};
  Completer<void>? _settled;
  int _revision = 0;
  bool _ended = false;
  bool get _active => !_ended && _auth.isLoggedIn && _auth.username == _owner;

  void _observeLogin() {
    if (_active) return;
    _ended = true;
    _auth.removeListener(_observeLogin);
    _attempted.clear();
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

  Future<T> write<T>(_Slot slot, Future<T> Function() send) async {
    _check();
    if (_pending.any((other) => _sameSlot(other, slot))) {
      throw StateError('该班次正在处理，请稍后刷新');
    }
    _pending.add(slot);
    _settled ??= Completer<void>();
    _revision++;
    final today = DateTime.now().toIso8601String().split('T').first;
    _attempted.removeWhere((item) => item.date.compareTo(today) < 0);
    if (slot.date.length == 10) _attempted.add(slot);
    try {
      final result = await send();
      _check();
      return result;
    } finally {
      _pending.remove(slot);
      if (_pending.isEmpty) {
        _settled!.complete();
        _settled = null;
      }
    }
  }

  // A caller's timeout doesn't cancel an HTTP POST. Wait for its real
  // completion before reading. Only a GET invalidated by a write is repeated.
  Future<T> read<T>(Future<T> Function() fetch) async {
    while (true) {
      _check();
      final pending = _settled;
      if (pending != null) {
        await pending.future;
        continue;
      }
      final revision = _revision;
      final value = await fetch();
      _check();
      if (_revision == revision) return value;
    }
  }
}

class ReservationService {
  final AuthProvider _authProvider;
  late final _session = _ReservationSession(_authProvider);

  ReservationService(this._authProvider);

  // Keep the session's pending-write barrier bounded even if the socket
  // hangs. Use a dedicated client per mutation so closing it never aborts
  // another departure. A timeout does not imply that the server rolled back.
  Future<http.Response> _submit(Uri uri, Map<String, String> fields) async {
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
  }

  // 修改现有的 http 请求方法，添加登录状态验证
  Future<T> _authenticatedRequest<T>(
      Future<T> Function() requestFunction) async {
    print('开始执行请求...');
    T result = await requestFunction();
    print('请求执行完成');
    return result;
  }

  Future<List<BusRoute>> fetchBusRoutes(int hallId, String time) async {
    return _authenticatedRequest(() async {
      print('开始获取班车路线...');
      final uri =
          Uri.parse('https://wproc.pku.edu.cn/site/reservation/list-page')
              .replace(
        queryParameters: {
          'hall_id': hallId.toString(),
          'time': time,
          'p': '1',
          'page_size': '0',
        },
      );

      final response = await http.get(
        uri,
        headers: {
          'Cookie': await _authProvider.getLatestCookies(),
        },
      );

      print('班车路线请求状态码: ${response.statusCode}');

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (isSuccessfulWprocResponse(data)) {
          List<dynamic> list = data['d']['list'];
          print('成功获取 ${list.length} 条班车路线');
          return list
              .map((json) => BusRoute(id: json['id'], name: json['name']))
              .toList();
        } else {
          throw Exception(data['m']);
        }
      } else {
        throw Exception('请求失败，状态码: ${response.statusCode}');
      }
    });
  }

  Future<String> fetchReservationData(String date) async {
    return _authenticatedRequest(() async {
      print('开始获取预约数据，日期: $date');
      final cookies = await _authProvider.getLatestCookies();
      final url = Uri.parse(
          'https://wproc.pku.edu.cn/site/reservation/list-page?hall_id=1&time=$date&p=1&page_size=0');

      final response = await http.get(
        url,
        headers: {
          'Cookie': cookies,
        },
      );

      print('预约数据请求状态码: ${response.statusCode}');

      if (response.statusCode == 200) {
        print('成功获取预约数据');
        return response.body;
      } else {
        throw Exception('请求失败: ${response.statusCode}');
      }
    });
  }

  Future<List<dynamic>> getAllBuses(List<String> dateStrings) async {
    // 创建一个 Future 列表，每个 Future 都是一个 fetchReservationData 调用
    List<Future<String>> futures = dateStrings.map((dateString) {
      return fetchReservationData(dateString);
    }).toList();

    // 并行等待所有请求完成
    List<String> responses = await Future.wait(futures);

    List<dynamic> allBuses = [];

    // 添加一个 Set 用于去重
    Set<String> busSet = {};

    // 遍历所有的响应结果
    for (var response in responses) {
      final data = json.decode(response);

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
      final response = await _submit(uri, {
        'resource_id': resourceId,
        'data': '[{"date": "$date", "period": $period, "sub_resource_id": 0}]',
      });

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['m'] == '操作成功') {
          return {
            'id': data['d']['id'].toString(),
            'hall_appointment_data_id':
                data['d']['hall_appointment_data_id'].toString(),
          };
        } else {
          throw Exception(data['m']);
        }
      } else {
        throw Exception('请求失败，状态码: ${response.statusCode}');
      }
    });
  }

  // 添加获取用户预约列表的方法
  Future<List<dynamic>> fetchMyReservations() => _bookingList(Uri.parse(
        'https://wproc.pku.edu.cn/site/reservation/my-list-time?p=1&page_size=0&status=2&sort_time=true&sort=asc',
      ));

  Future<List<dynamic>> _bookingList(Uri uri) async => _session.read(() async {
        final response = await http.get(
          uri,
          headers: {
            'Cookie': await _session.cookies(),
          },
        );

        if (response.statusCode == 200) {
          final data = json.decode(response.body);
          if (isSuccessfulWprocResponse(data)) {
            return data['d']['data'];
          } else {
            throw Exception(data['m']);
          }
        } else {
          throw Exception('请求失败，状态码: ${response.statusCode}');
        }
      });

  // 添加获取二维码的方法
  Future<String> getReservationQRCode(
      String id, String hallAppointmentDataId) async {
    final uri = Uri.parse(
      'https://wproc.pku.edu.cn/site/reservation/get-sign-qrcode'
      '?type=0&id=$id&hall_appointment_data_id=$hallAppointmentDataId',
    );

    try {
      final response = await http.get(
        uri,
        headers: {
          'Cookie': await _authProvider.getLatestCookies(),
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (isSuccessfulWprocResponse(data)) {
          return data['d']['code'];
        } else {
          throw Exception(data['m']);
        }
      } else {
        throw Exception('请求失败，状态码: ${response.statusCode}');
      }
    } catch (e) {
      print('获取二维码时出错: $e');
      rethrow;
    }
  }

  Future<String> getTempQRCode(String resourceId, String startTime) async {
    final uri = Uri.parse(
      'https://wproc.pku.edu.cn/site/reservation/get-sign-qrcode?type=1&resource_id=$resourceId&text=$startTime',
    );

    final response = await http.get(
      uri,
      headers: {
        'Cookie': await _authProvider.getLatestCookies(),
      },
    );

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      if (isSuccessfulWprocResponse(data)) {
        return data['d']['code'];
      } else {
        throw Exception(data['m']);
      }
    } else {
      throw Exception('请求失败，状态码: ${response.statusCode}');
    }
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
      final response = await _submit(uri, {
        'appointment_id': appointmentId,
        'data_id[0]': hallAppointmentDataId,
      });

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['m'] == '操作成功') {
          // 取消预约成功
          return;
        } else {
          throw Exception(data['m']);
        }
      } else {
        throw Exception('请求失败，状态码: ${response.statusCode}');
      }
    });
  }

  Future<List<dynamic>> fetchRecentReservations() async {
    final now = DateTime.now();
    final today = DateFormat('yyyy-MM-dd').format(now);
    final endDate = DateFormat('yyyy-MM-dd').format(now.add(Duration(days: 6)));
    final uri = Uri.parse(
      'https://wproc.pku.edu.cn/site/reservation/my-list-time?p=1&page_size=0&status=0&sort_time=true&sort=desc&date_sta=$today&date_end=$endDate',
    );

    return _bookingList(uri);
  }
}
