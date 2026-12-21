import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'timetable.dart';

class BusButton extends StatelessWidget {
  final Departure busData;
  final ValueChanged<Departure> onBusCardTap;
  final ValueChanged<Departure> showBusDetails;
  final Map<String, dynamic> reservedBuses;
  final Map<String, String> buttonCooldowns;
  final String? label;

  const BusButton({
    super.key,
    required this.busData,
    required this.onBusCardTap,
    required this.showBusDetails,
    required this.reservedBuses,
    required this.buttonCooldowns,
    this.label,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final String time = busData['yaxis'] ?? '';
    final key = tripKey(busData);
    final unresolved = busData['unresolvedPeriod'] == true;
    final reserved = !unresolved && reservedBuses.containsKey(key);
    final status = buttonCooldowns[key];
    final busy = status == 'reserving' || status == 'cancelling';
    final action = unresolved
        ? '待核对'
        : busy
            ? (status == 'reserving' ? '预约中' : '取消中')
            : (reserved ? '取消预约' : '预约');
    final ink = busy
        ? colors.primary
        : reserved
            ? colors.onPrimary
            : colors.onSurface;
    void details() {
      HapticFeedback.selectionClick();
      showBusDetails(busData);
    }

    return Semantics(
      label: "$time，${busData['route_name']}，$action",
      hint: '长按查看班次详情',
      enabled: status == null,
      selected: reserved,
      button: true,
      child: Material(
        animationDuration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 160),
        color: busy
            ? colors.primaryContainer
            : reserved
                ? colors.primary
                : colors.surfaceContainer,
        borderRadius: BorderRadius.circular(13),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: status == null ? () => onBusCardTap(busData) : null,
          onLongPress: details,
          child: ExcludeSemantics(
            child: Container(
              constraints: const BoxConstraints(minHeight: 46),
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 3),
              alignment: Alignment.center,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (busy) ...[
                          SizedBox.square(
                              dimension: 12,
                              child: CircularProgressIndicator(
                                  strokeWidth: 1.7, color: ink)),
                          const SizedBox(width: 3),
                        ] else if (reserved) ...[
                          Icon(Icons.check_rounded, size: 15, color: ink),
                          const SizedBox(width: 1),
                        ],
                        Text(busy ? action : time,
                            style: theme.textTheme.titleMedium?.copyWith(
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ],
                                fontSize: busy ? 13 : 16.5,
                                height: 1.16,
                                letterSpacing: -.35,
                                color: ink)),
                      ],
                    )),
                if (label != null || unresolved) ...[
                  const SizedBox(height: 2),
                  Text(unresolved ? '待核对' : label!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 11,
                          height: 1.16,
                          color: reserved && !busy
                              ? colors.onPrimary
                              : colors.onSurfaceVariant)),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
