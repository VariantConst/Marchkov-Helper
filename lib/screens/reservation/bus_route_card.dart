import 'package:flutter/material.dart';
import 'timetable.dart';

/// Keep the official departure time intact everywhere a trip is shown.
class DepartureTime extends StatelessWidget {
  const DepartureTime({super.key, required this.bus, required this.style});

  final Departure bus;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: 9,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(bus['yaxis'] ?? '—',
            style: style
                ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
        if (isViaXinyanyuanFrom200(bus['route_name'].toString()))
          Text(origin200Label,
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary,
              )),
      ],
    );
  }
}

/// The sheet is informational. Do not connect these rows to the mutation
/// callback, even if the service is already reserved.
Future<void> showServices(BuildContext context, String title,
    List<Departure> buses, ValueChanged<Departure> showDetails) async {
  final trip = await showDialog<Departure>(
    context: context,
    anchorPoint: _centerOf(context),
    builder: (context) {
      final theme = Theme.of(context);
      return _Panel(
          title: '$title · ${buses.length} 班',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final bus in buses)
                ListTile(
                  minVerticalPadding: 14,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 2),
                  title: DepartureTime(
                      bus: bus, style: theme.textTheme.titleMedium),
                  subtitle: Text(routeStops(bus).map(shortStop).join(' → '),
                      style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant)),
                  trailing: const Icon(Icons.chevron_right_rounded, size: 20),
                  onTap: () => Navigator.of(context).pop(bus),
                )
            ],
          ));
    },
  );
  if (trip != null && context.mounted) showDetails(trip);
}

Offset? _centerOf(BuildContext context) {
  final object = context.findRenderObject();
  return object is RenderBox && object.hasSize
      ? object.localToGlobal(object.size.center(Offset.zero))
      : null;
}

void showTripDetails(BuildContext context, Departure bus) {
  showDialog<void>(
    context: context,
    anchorPoint: _centerOf(context),
    builder: (_) => BusRouteDetails(busData: bus),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      elevation: 0,
      backgroundColor: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 410),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Expanded(child: Text(title, style: theme.textTheme.titleLarge)),
              IconButton(
                tooltip: '关闭',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded, size: 20),
                style: IconButton.styleFrom(
                    backgroundColor: theme.colorScheme.surfaceContainer),
              ),
            ]),
            const SizedBox(height: 10),
            const Divider(),
            Flexible(child: SingleChildScrollView(child: child)),
          ]),
        ),
      ),
    );
  }
}

class BusRouteDetails extends StatelessWidget {
  const BusRouteDetails({super.key, required this.busData});
  final Departure busData;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final date = departureAt(busData);
    final stops = routeStops(busData);
    final hint = pickupHintForRoute(busData['route_name'].toString());
    final capacity = capacityOf(busData);
    final secondary =
        theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant);
    final details = [
      ('已约人数', capacity.booked?.toString() ?? '—'),
      if (capacity.remaining != null) ('剩余名额', capacity.remaining.toString()),
      ('班车编号', busData['bus_id']?.toString() ?? '—'),
      ('时段编号', busData['time_id']?.toString() ?? '—'),
    ];
    return _Panel(
        title: '班次详情',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 18),
            Wrap(
                spacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  DepartureTime(
                      bus: busData,
                      style: theme.textTheme.headlineLarge
                          ?.copyWith(color: colors.primary)),
                  if (date != null)
                    Text(
                        "${date.month}月${date.day}日  星期${'一二三四五六日'[date.weekday - 1]}",
                        style: secondary),
                ]),
            if (hint != null) ...[
              const SizedBox(height: 12),
              DecoratedBox(
                decoration: BoxDecoration(
                    color: colors.surfaceContainer,
                    borderRadius: BorderRadius.circular(12)),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.schedule_rounded,
                            color: colors.primary, size: 19),
                        const SizedBox(width: 8),
                        Expanded(
                            child:
                                Text(hint, style: theme.textTheme.bodyMedium)),
                      ]),
                ),
              ),
            ],
            const SizedBox(height: 10),
            for (final (i, stop) in stops.indexed)
              IntrinsicHeight(
                  child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                      width: 20,
                      child: Column(children: [
                        Expanded(
                            child: Container(
                                width: 2,
                                color: i == 0 ? null : colors.primary)),
                        Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                    color: colors.primary, width: 2.5),
                                color: i == stops.length - 1
                                    ? colors.primary
                                    : colors.surface)),
                        Expanded(
                            child: Container(
                                width: 2,
                                color: i == stops.length - 1
                                    ? null
                                    : colors.primary)),
                      ])),
                  const SizedBox(width: 11),
                  Expanded(
                      child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Text(stop,
                              style: i == 0 || i == stops.length - 1
                                  ? theme.textTheme.titleMedium
                                  : secondary))),
                ],
              )),
            const SizedBox(height: 15),
            const Divider(),
            const SizedBox(height: 11),
            for (final row in details)
              Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(children: [
                    Expanded(child: Text(row.$1, style: secondary)),
                    Flexible(
                        child: Text(row.$2, style: theme.textTheme.titleSmall)),
                  ])),
          ],
        ));
  }
}
