// The API supplies these as maps. Keep the original fields for the existing
// booking, cache and cancellation endpoints, including distinct period IDs.
typedef Departure = Map<String, dynamic>;

String dayKey(DateTime date) => date.toIso8601String().split('T').first;

String tripKey(Departure bus) =>
    "${bus['bus_id']}${bus['abscissa']} ${bus['yaxis']}";

DateTime? departureAt(Departure bus) =>
    DateTime.tryParse("${bus['abscissa']} ${bus['yaxis']}");

List<String> routeStops(Departure bus) =>
    splitRouteStops(bus['route_name']?.toString() ?? '');

List<String> splitRouteStops(String route) => route
    .split(RegExp(r'→|->'))
    .map((s) => s.trim())
    .where((s) => s.isNotEmpty)
    .toList();

String shortStop(String stop) => stop.replaceFirst(RegExp(r'校区$'), '');

const origin200Label = '200号始发';
const xinyanyuanPickupMinutes = 20;

/// The listed time is the departure from 200号. Only the through service
/// to 燕园 has a later 新燕园 pickup, not either campus shuttle.
bool isViaXinyanyuanFrom200(String route) {
  final stops = splitRouteStops(route).map(shortStop).toList();
  return stops.length >= 3 &&
      stops.first == '200号' &&
      stops.last == '燕园' &&
      stops.contains('新燕园');
}

String? pickupHintForRoute(String route) => isViaXinyanyuanFrom200(route)
    ? '预计晚约 $xinyanyuanPickupMinutes 分钟到达新燕园。\n按始发时间估算，以实际到达为准。'
    : null;

const _directions = ['去燕园', '去昌平', '新燕园校区→200号校区', '200号校区→新燕园校区'];

Map<String, List<Departure>> groupDepartures(Iterable<dynamic> buses) {
  final groups = {for (final title in _directions) title: <Departure>[]};
  for (final bus in buses.whereType<Departure>()) {
    final stops = routeStops(bus);
    if (stops.isEmpty || departureAt(bus) == null) continue;
    final title = stops.last == '燕园校区'
        ? _directions.first
        : stops.first == '燕园校区' && stops.contains('新燕园校区')
            ? _directions[1]
            : stops.join('→');
    (groups[title] ??= []).add(bus);
  }
  groups.removeWhere((_, entries) => entries.isEmpty);
  for (final entries in groups.values) {
    entries.sort((a, b) {
      final order = a['yaxis'].toString().compareTo(b['yaxis'].toString());
      if (order != 0) return order;
      return routeStops(a).length.compareTo(routeStops(b).length);
    });
  }
  return groups;
}

/// Short, factual labels for variants. Equal times must stay independently
/// selectable even when the server assigns different periods to one route.
String? serviceLabel(Departure bus, List<Departure> group) {
  final sameTime =
      group.where((other) => other['yaxis'] == bus['yaxis']).toList();
  final stops = routeStops(bus);
  if (sameTime.length > 1) {
    if (sameTime.any((other) =>
        !identical(other, bus) && other['route_name'] == bus['route_name'])) {
      return "班次 ${bus['time_id']}";
    }
    if (stops.length == 2) return '直达';
  }
  if (stops.contains('西二旗')) return '经西二旗';
  if (stops.length > 2) {
    if (isViaXinyanyuanFrom200(bus['route_name'].toString())) {
      // The origin and pickup estimate are already in the section header.
      final pickup = stops.indexWhere((s) => shortStop(s) == '新燕园');
      return pickup == stops.length - 2
          ? '新燕园后直达'
          : '经${shortStop(stops[pickup + 1])}';
    }
    if (stops.first == '200号校区') return '200号发';
    if (stops.last == '200号校区') return '至200号';
    return '经${shortStop(stops[1])}';
  }
  return null;
}

int? _positiveInt(dynamic number) {
  final value = int.tryParse(number.toString());
  return value != null && value >= 0 ? value : null;
}

({int? booked, int? remaining, int? total}) capacityOf(Departure bus) {
  final row = bus['row'];
  final total = _positiveInt(row is Map ? row['total'] : null);
  final remaining = _positiveInt(row is Map ? row['margin'] : null);
  final booked = total == null || remaining == null || remaining > total
      ? null
      : total - remaining;
  return (booked: booked, remaining: remaining, total: total);
}
