// The API supplies these as maps. Keep the original fields for the existing
// booking, cache and cancellation endpoints, including distinct period IDs.
typedef Departure = Map<String, dynamic>;

String dayKey(DateTime date) => date.toIso8601String().split('T').first;

String tripKey(Departure bus) =>
    "${bus['bus_id']}${bus['abscissa']} ${bus['yaxis']}";

DateTime? departureAt(Departure bus) =>
    DateTime.tryParse("${bus['abscissa']} ${bus['yaxis']}");

List<String> routeStops(Departure bus) => (bus['route_name'] ?? '')
    .toString()
    .split('→')
    .map((s) => s.trim())
    .where((s) => s.isNotEmpty)
    .toList();

String shortStop(String stop) => stop.replaceFirst(RegExp(r'校区$'), '');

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
