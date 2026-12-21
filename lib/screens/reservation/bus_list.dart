import 'package:flutter/material.dart';
import 'bus_section.dart';
import 'timetable.dart';

class BusList extends StatelessWidget {
  final List<dynamic> filteredBusList;
  final ValueChanged<Departure> onBusCardTap;
  final ValueChanged<Departure> showBusDetails;
  final Map<String, dynamic> reservedBuses;
  final Map<String, String> buttonCooldowns;
  final bool isRefreshing;
  final bool separatePane;
  final Widget? notice;

  const BusList({
    super.key,
    required this.filteredBusList,
    required this.onBusCardTap,
    required this.showBusDetails,
    required this.reservedBuses,
    required this.buttonCooldowns,
    this.isRefreshing = false,
    this.separatePane = false,
    this.notice,
  });

  @override
  Widget build(BuildContext context) {
    final groups = groupDepartures(filteredBusList);
    final theme = Theme.of(context);
    final bottom = MediaQuery.paddingOf(context).bottom;
    final background = theme.scaffoldBackgroundColor;
    return Stack(children: [
      ListView(
        padding:
            EdgeInsets.fromLTRB(14, separatePane ? 20 : 2, 14, 24 + bottom),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (notice != null) notice!,
          if (groups.isEmpty)
            Padding(
                padding:
                    const EdgeInsets.symmetric(vertical: 44, horizontal: 16),
                child: Column(children: [
                  Icon(Icons.event_available_outlined,
                      size: 38, color: theme.colorScheme.primary),
                  const SizedBox(height: 14),
                  Text('这一天暂无可约班次', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 5),
                  Text('可以换一天，或下拉刷新',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant)),
                ])),
          for (final group in groups.entries)
            BusSection(
              title: group.key,
              buses: group.value,
              onBusCardTap: onBusCardTap,
              showBusDetails: showBusDetails,
              reservedBuses: reservedBuses,
              buttonCooldowns: buttonCooldowns,
            ),
          if (groups.isNotEmpty)
            Text('轻点时间预约，长按查看详情',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                textAlign: TextAlign.center),
        ],
      ),
      Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: Container(
                height: bottom > 0 ? bottom + 10 : 22,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        background.withAlpha(0),
                        background.withAlpha(230),
                        background
                      ],
                      stops: const [
                        0,
                        .81,
                        1
                      ]),
                )),
          )),
      if (isRefreshing)
        const Positioned(
            top: 0,
            left: 22,
            right: 22,
            child: LinearProgressIndicator(
                minHeight: 2, semanticsLabel: '正在更新时刻表')),
    ]);
  }
}
