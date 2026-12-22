import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import '../../models/schedule_cache.dart';
import '../../providers/auth_provider.dart';
import '../../services/reservation_service.dart';
import 'timetable.dart';

typedef Reservations = Map<String, dynamic>;
typedef ScheduleSnapshot = ({List<Departure> buses, Reservations bookings});

Reservations futureBookings(List<dynamic> response, DateTime now) {
  final result = <String, dynamic>{};
  for (final entry in response.whereType<Departure>()) {
    if (entry['status'].toString() != '7') continue;
    final date = DateTime.tryParse(entry['appointment_tim'].toString().trim());
    final periods = entry['periodList'];
    if (date == null || !date.isAfter(now) || entry['resource_id'] == null) {
      continue;
    }
    final time = date.toIso8601String().substring(0, 16).replaceFirst('T', ' ');
    final key = "${entry['resource_id']}$time";
    result[key] = {
      if (result.containsKey(key)) 'multiple': true,
      if (entry['time_id'] != null) 'time_id': entry['time_id'],
      'id': entry['id'],
      'hall_appointment_data_id':
          periods is List && periods.isNotEmpty && periods.first is Map
              ? periods.first['id']
              : entry['hall_appointment_data_id'],
      if (entry['resource_name'] is String &&
          (entry['resource_name'] as String).trim().isNotEmpty)
        'departure': <String, dynamic>{
          'bus_id': entry['resource_id'],
          'abscissa': time.substring(0, 10),
          'yaxis': time.substring(11),
          'route_name': entry['resource_name'],
        },
    };
  }
  return result;
}

/// Full services disappear from the availability endpoint. Personal records
/// can add them back for inspection/cancellation, never for a new booking.
/// Keep these rows out of the shared public timetable cache.
List<Departure> withBookedDepartures(
    List<Departure> public, Reservations bookings) {
  final scheduled = <String, int>{};
  for (final bus in public) {
    scheduled.update(tripKey(bus), (n) => n + 1, ifAbsent: () => 1);
  }
  // A period list's id is a cancellation handle, not a time_id. Never pair
  // it by position with two periods for the same resource and minute.
  Departure resolve(Departure bus) {
    final key = tripKey(bus);
    final value = bookings[key];
    if (value is! Map) return bus;
    if (value['multiple'] == true ||
        (value['time_id'] == null
            ? scheduled[key]! > 1
            : value['time_id'].toString() != bus['time_id'].toString())) {
      return {...bus, 'unresolvedPeriod': true};
    }
    return bus;
  }

  return [
    ...public.map(resolve),
    for (final entry in bookings.entries)
      if (!scheduled.containsKey(entry.key) &&
          entry.value is Map &&
          entry.value['departure'] is Departure &&
          tripKey(entry.value['departure']) == entry.key)
        <String, dynamic>{
          ...entry.value['departure'] as Departure,
          if (entry.value['multiple'] == true) 'unresolvedPeriod': true,
        },
  ];
}

/// A validated same-day timetable can be used to request a specific period
/// while the live schedule and account's bookings are being checked.
abstract interface class ScheduleSource {
  Future<ScheduleSnapshot?> cached(DateTime today);
  Future<ScheduleSnapshot> load(DateTime today);
  Future<Reservations> reservations(DateTime now);
  Future<Map<String, dynamic>> reserve(Departure bus);
  Future<void> cancel(Map<String, dynamic> booking);
  Future<bool> refreshLogin();
  Future<void> cache(Reservations bookings,
      {String? date, List<Departure>? timetable});
}

class CampusSchedule implements ScheduleSource {
  CampusSchedule(this.auth)
      : _api = ReservationService(auth),
        _owner = auth.username,
        _session = auth.sessionId;

  final AuthProvider auth;
  final ReservationService _api;
  final String _owner;
  final int _session;
  bool get _active =>
      auth.isLoggedIn && auth.username == _owner && auth.sessionId == _session;

  @override
  Future<ScheduleSnapshot?> cached(DateTime today) async {
    final prefs = await SharedPreferences.getInstance();
    if (!_active) return null;
    final buses = readSchedule(prefs, dayKey(today));
    if (buses == null) return null;
    final raw = prefs.getString('cachedReservedBuses');
    final bookings = raw == null ? null : jsonDecode(raw);
    if (raw != null &&
        (bookings is! Reservations || bookings.values.any((v) => v is! Map))) {
      return null;
    }
    return (
      buses: buses,
      bookings: bookings is Reservations ? bookings : <String, dynamic>{}
    );
  }

  @override
  Future<ScheduleSnapshot> load(DateTime today) async {
    if (!_active) throw StateError('登录状态已改变，请重新加载');
    final date = dayKey(today);
    final last = DateTime(today.year, today.month, today.day + 6);
    final (buses, bookings) = await (
      _api.getAllBuses([date, dayKey(last)]),
      reservations(today),
    ).wait;
    if (!_active) throw StateError('登录状态已改变，请重新加载');
    return (buses: requireSchedule(buses), bookings: bookings);
  }

  @override
  Future<Reservations> reservations(DateTime now) async {
    if (!_active) throw StateError('登录状态已改变，请重新加载');
    return futureBookings(await _api.fetchRecentReservations(), now);
  }

  @override
  Future<Map<String, dynamic>> reserve(Departure bus) {
    if (!_active || bus['bus_id'] == null || bus['time_id'] == null) {
      throw StateError('请刷新后再预约');
    }
    return _api.makeReservation(
        bus['bus_id'].toString(), bus['abscissa'], bus['time_id'].toString(),
        departureTime: bus['yaxis']?.toString());
  }

  @override
  Future<void> cancel(Map<String, dynamic> booking) {
    final id = booking['id'];
    final period = booking['hall_appointment_data_id'];
    if (!_active ||
        id == null ||
        period == null ||
        id == 'null' ||
        period == 'null') {
      throw StateError('请刷新后再取消');
    }
    return _api.cancelReservation(id.toString(), period.toString(),
        resourceId: booking['bus_id']?.toString(),
        date: booking['abscissa']?.toString(),
        period: booking['time_id']?.toString(),
        departureTime: booking['yaxis']?.toString());
  }

  @override
  Future<bool> refreshLogin() => auth.silentlyRefreshCookie();

  @override
  Future<void> cache(Reservations bookings,
      {String? date, List<Departure>? timetable}) async {
    final prefs = await SharedPreferences.getInstance();
    if (date != null && timetable != null && _active) {
      unawaited(
          writeSchedule(prefs, date, timetable).catchError((Object _) {}));
    }
    if (_active && prefs.getBool('isLoggedIn') == true) {
      await prefs.setString('cachedReservedBuses', jsonEncode(bookings));
    }
  }
}
