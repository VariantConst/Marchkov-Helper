import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'bus_button.dart';
import 'bus_route_card.dart';
import 'timetable.dart';

class BusSection extends StatelessWidget {
  const BusSection({
    super.key,
    required this.title,
    required this.buses,
    required this.onBusCardTap,
    required this.showBusDetails,
    required this.reservedBuses,
    required this.buttonCooldowns,
  });

  final String title;
  final List<Departure> buses;
  final ValueChanged<Departure> onBusCardTap;
  final ValueChanged<Departure> showBusDetails;
  final Map<String, dynamic> reservedBuses;
  final Map<String, String> buttonCooldowns;

  static const _periods = [
    ('上午', Icons.wb_twilight_rounded),
    ('下午', Icons.wb_sunny_outlined),
    ('晚上', Icons.dark_mode_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final times = List.generate(3, (_) => <Departure>[]);
    for (final bus in buses) {
      final hour = departureAt(bus)!.hour;
      times[hour < 12
              ? 0
              : hour < 18
                  ? 1
                  : 2]
          .add(bus);
    }
    final scale = MediaQuery.textScalerOf(context);
    final titleText = title.split('→').map(shortStop).join(' → ');
    final tint = title == '去燕园'
        ? colors.primary
        : title == '去昌平'
            ? colors.secondary
            : colors.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: colors.surface,
        borderRadius: BorderRadius.circular(25),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const SizedBox(width: 3),
              DecoratedBox(
                decoration: BoxDecoration(
                    color: tint.withValues(alpha: .12), shape: BoxShape.circle),
                child: Padding(
                    padding: const EdgeInsets.all(7),
                    child: Icon(Icons.directions_bus_rounded,
                        color: tint, size: 19)),
              ),
              const SizedBox(width: 9),
              Expanded(
                  child: Text(titleText,
                      style: theme.textTheme.titleLarge?.copyWith(
                          fontSize: titleText.length > 5 ? 17 : 20,
                          letterSpacing: 0))),
              TextButton(
                style: TextButton.styleFrom(
                    foregroundColor: colors.onSurfaceVariant,
                    padding: const EdgeInsets.fromLTRB(8, 0, 2, 0)),
                onPressed: () =>
                    showServices(context, titleText, buses, showBusDetails),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('${buses.length} 班',
                      style: theme.textTheme.labelMedium
                          ?.copyWith(color: colors.onSurfaceVariant)),
                  const SizedBox(width: 1),
                  const Icon(Icons.chevron_right_rounded, size: 17),
                ]),
              )
            ]),
            LayoutBuilder(builder: (context, bounds) {
              final side = bounds.maxWidth >= 250 && scale.scale(14) <= 18;
              const gap = 6.0;
              final minimum = math.max(61.5, scale.scale(16.5) * 3.45 + 4);
              final available = bounds.maxWidth - (side ? 46 : 0);
              final count =
                  ((available + gap) / (minimum + gap)).floor().clamp(1, 4);
              final width = (available - (count - 1) * gap) / count;
              final active = [
                for (int i = 0; i < 3; i++)
                  if (times[i].isNotEmpty) i
              ];
              return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final i in active) ...[
                      if (i != active.first) const Divider(height: 1),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        child: Flex(
                          direction: side ? Axis.horizontal : Axis.vertical,
                          crossAxisAlignment: side
                              ? CrossAxisAlignment.center
                              : CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: side ? 46 : null,
                              child: Padding(
                                padding: EdgeInsets.only(
                                    right: side ? 9 : 0, bottom: side ? 0 : 8),
                                child: Flex(
                                  mainAxisSize: MainAxisSize.min,
                                  direction:
                                      side ? Axis.vertical : Axis.horizontal,
                                  children: [
                                    Icon(_periods[i].$2,
                                        size: 17,
                                        color: colors.onSurfaceVariant),
                                    const SizedBox(height: 2, width: 5),
                                    Text(_periods[i].$1,
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(
                                                fontSize: 12,
                                                color:
                                                    colors.onSurfaceVariant)),
                                  ],
                                ),
                              ),
                            ),
                            SizedBox(
                                width: available,
                                child: Wrap(
                                  spacing: gap,
                                  runSpacing: gap,
                                  children: [
                                    for (final bus in times[i])
                                      SizedBox(
                                          key: ValueKey(
                                              (tripKey(bus), bus['time_id'])),
                                          width: width,
                                          child: BusButton(
                                              busData: bus,
                                              label:
                                                  serviceLabel(bus, times[i]),
                                              onBusCardTap: onBusCardTap,
                                              showBusDetails: showBusDetails,
                                              reservedBuses: reservedBuses,
                                              buttonCooldowns:
                                                  buttonCooldowns)),
                                  ],
                                )),
                          ],
                        ),
                      ),
                    ],
                  ]);
            }),
          ]),
        ),
      ),
    );
  }
}
