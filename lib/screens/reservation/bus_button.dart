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
    final busy =
        status == 'reserving' || status == 'cancelling' || status == 'checking';
    final action = unresolved
        ? '待核对'
        : busy
            ? switch (status) {
                'checking' => '核对中',
                'reserving' => '预约中',
                _ => '取消中',
              }
            : (reserved ? '取消预约' : '预约');
    final from200 = isViaXinyanyuanFrom200(busData['route_name'].toString());
    final captions = [
      if (label != null) label!,
      if (unresolved) '待核对',
    ];
    final selected = reserved && !busy;
    final ink = selected
        ? colors.onPrimary
        : busy || from200
            ? colors.primary
            : colors.onSurface;
    final background = from200
        ? Color.lerp(colors.surface, colors.primary,
            theme.brightness == Brightness.dark ? .11 : .055)
        : colors.surfaceContainer;
    void details() {
      HapticFeedback.selectionClick();
      showBusDetails(busData);
    }

    return Semantics(
      label: [
        time,
        if (from200) origin200Label,
        if (label == null && routeStops(busData).length == 2) '直达',
        ...captions,
        busData['route_name'],
        if (!unresolved) action,
      ].join('，'),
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
                : background,
        borderRadius: BorderRadius.circular(13),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: status == null ? () => onBusCardTap(busData) : null,
          onLongPress: details,
          child: ExcludeSemantics(
            child: Container(
              constraints: const BoxConstraints(minHeight: 46),
              padding: EdgeInsets.symmetric(
                  vertical: from200 ? 9 : 6, horizontal: 3),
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
                                fontSize: busy ? 13 : 17,
                                height: 1.16,
                                letterSpacing: -.35,
                                color: ink)),
                      ],
                    )),
                for (final caption in captions) ...[
                  SizedBox(height: from200 ? 4 : 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(caption,
                        style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: from200 ? 12 : 11,
                            height: 1.2,
                            color: selected
                                ? colors.onPrimary
                                : colors.onSurfaceVariant)),
                  ),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
