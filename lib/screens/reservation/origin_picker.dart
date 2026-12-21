import 'package:flutter/material.dart';
import 'timetable.dart';

/// Only use the first listed stop, not inferred pickup permissions at the
/// intermediate stops. The timetable is filtered, the itinerary never is.
Map<String, int> originCounts(Iterable<Departure> buses) {
  final counts = <String, int>{};
  for (final bus in buses) {
    final stops = routeStops(bus);
    if (stops.isNotEmpty) {
      counts.update(stops.first, (n) => n + 1, ifAbsent: () => 1);
    }
  }
  const order = ['新燕园校区', '燕园校区', '200号校区'];
  return {
    for (final place in order)
      if (counts.containsKey(place)) place: counts[place]!,
    ...counts,
  };
}

class OriginPicker extends StatelessWidget {
  const OriginPicker(
      {super.key,
      required this.origins,
      required this.origin,
      required this.onChange});
  final Map<String, int> origins;
  final String? origin;
  final ValueChanged<String?> onChange;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text('始发站', style: theme.textTheme.titleMedium)),
          TextButton(
              onPressed: origin != null ? () => onChange(null) : null,
              style: TextButton.styleFrom(
                  disabledForegroundColor: colors.onSurfaceVariant,
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  minimumSize: const Size(44, 44)),
              child: Text(origin == null ? '全部' : '清除筛选',
                  style: const TextStyle(fontSize: 13))),
        ]),
        const SizedBox(height: 3),
        Material(
          borderRadius: BorderRadius.circular(22),
          color: colors.surface,
          clipBehavior: Clip.antiAlias,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final item in origins.entries) ...[
              if (item.key != origins.keys.first)
                const Divider(indent: 50, endIndent: 16),
              Semantics(
                  button: true,
                  selected: origin == item.key,
                  child: InkWell(
                    onTap: () => onChange(origin == item.key ? null : item.key),
                    child: Ink(
                      color:
                          origin == item.key ? colors.primaryContainer : null,
                      child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 15),
                          child: Row(children: [
                            Icon(
                                origin == item.key
                                    ? Icons.check_circle_rounded
                                    : Icons.trip_origin_rounded,
                                color: origin == item.key
                                    ? colors.primary
                                    : colors.outline,
                                size: 18),
                            const SizedBox(width: 12),
                            Expanded(
                                child: Text(item.key,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                        color: origin == item.key
                                            ? colors.primary
                                            : colors.onSurface))),
                            Text('${item.value} 班',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                    fontFeatures: const [
                                      FontFeature.tabularFigures()
                                    ],
                                    color: colors.onSurfaceVariant)),
                          ])),
                    ),
                  )),
            ],
          ]),
        ),
      ]),
    );
  }
}
