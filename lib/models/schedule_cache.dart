import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

// Shared keys used by earlier releases. The ride and reservation screens both
// need the original, unfiltered rows, including the resource/period pair.
const _dateKey = 'cachedDate';
const _entriesKey = 'cachedBusData';

bool _id(Object? value) =>
    value is int && value >= 0 ||
    value is String && RegExp(r'^[0-9]+$').hasMatch(value);

bool _slot(Object? date, Object? time) {
  if (date is! String ||
      date.length != 10 ||
      time is! String ||
      time.length != 5) {
    return false;
  }
  // DateTime.parse normalizes invalid calendar dates and overflowing minutes.
  // Require an exact round-trip to the service's yyyy-MM-dd HH:mm format.
  final stamp = '${date}T$time';
  final parsed = DateTime.tryParse(stamp);
  return parsed != null && parsed.toIso8601String().startsWith('$stamp:');
}

/// Keep a complete snapshot or reject the entire response. Dropping malformed
/// rows could promote a different first departure to automatic reservation.
List<Map<String, dynamic>> requireSchedule(List<dynamic> entries) {
  final rows = <Map<String, dynamic>>[];
  for (final entry in entries) {
    if (entry is! Map<String, dynamic> ||
        entry['route_name'] is! String ||
        (entry['route_name'] as String).trim().isEmpty ||
        !_slot(entry['abscissa'], entry['yaxis']) ||
        !_id(entry['bus_id']) ||
        !_id(entry['time_id'])) {
      throw const FormatException('班车信息不完整，请重新加载');
    }
    rows.add(entry);
  }
  return rows;
}

List<Map<String, dynamic>>? readSchedule(SharedPreferences prefs, String date) {
  if (prefs.get(_dateKey) != date) return null;
  final raw = prefs.get(_entriesKey);
  if (raw is! String) return null;
  try {
    final entries = jsonDecode(raw);
    if (entries is! List || entries.isEmpty) return null;
    final rows = requireSchedule(entries);
    // A week may start with one or more days without service.
    return rows.any((row) => (row['abscissa'] as String).compareTo(date) >= 0)
        ? rows
        : null;
  } on FormatException {
    return null;
  }
}

Future<void>? _lastWrite;

/// Serialize both screens' updates in this application isolate. Invalidate the
/// date first and commit it last so a partial write is treated as a cache miss.
/// A late, narrower ride response must never replace a fresh weekly timetable.
Future<void> writeSchedule(
    SharedPreferences prefs, String date, List<dynamic> entries,
    {bool onlyIfAbsent = false}) async {
  final rows = requireSchedule(entries);
  final encoded = jsonEncode(rows);
  final previous = _lastWrite;
  final done = Completer<void>();
  _lastWrite = done.future;
  try {
    if (previous != null) await previous;
    if (onlyIfAbsent && readSchedule(prefs, date) != null) return;
    if (!await prefs.remove(_dateKey)) return;
    if (rows.isEmpty) {
      await prefs.remove(_entriesKey);
      return;
    }
    if (await prefs.setString(_entriesKey, encoded)) {
      await prefs.setString(_dateKey, date);
    }
  } finally {
    done.complete();
    if (identical(_lastWrite, done.future)) _lastWrite = null;
  }
}
