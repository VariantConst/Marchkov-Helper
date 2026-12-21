import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../widgets/display_division.dart';
import '../../widgets/shuttle_control.dart';

/// The three primary destinations belong at the bottom of the region UIKit
/// leaves free for bars. It can be on either edge, even on a compact display.
Rect sideTabFrame(Rect region) {
  final width = math.min(region.width, 68.0);
  final height = math.min(region.height, 194.0);
  return Rect.fromLTWH(
      region.center.dx - width / 2, region.bottom - height, width, height);
}

class MainNavigation extends StatelessWidget {
  const MainNavigation({
    super.key,
    required this.index,
    required this.onSelect,
    required this.child,
  });

  final int index;
  final ValueChanged<int> onSelect;
  final Widget child;

  static const _tabs = [
    (Icons.directions_bus_outlined, Icons.directions_bus_rounded, '乘车'),
    (Icons.calendar_today_outlined, Icons.calendar_today_rounded, '预约'),
    (Icons.settings_outlined, Icons.settings_rounded, '设置'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final safe = MediaQuery.paddingOf(context);
    final region = VerticalBarRegion.of(context);
    final native = useUIKit;
    return LayoutBuilder(builder: (context, bounds) {
      final wide = !native &&
          region == null &&
          bounds.maxWidth - safe.horizontal >= 760 &&
          bounds.maxHeight - safe.vertical >= 360;
      final footer = !native && !wide && region == null;
      final left = wide && safe.right > safe.left;

      return Scaffold(
        body: LayoutBuilder(builder: (context, body) {
          final frame = body.biggest;
          final tab = region == null ? null : sideTabFrame(region);
          final railSize = wide ? 81.0 : 0.0;
          final bottom =
              native && tab == null ? math.max(10.0, safe.bottom) + 68 : 0.0;
          // The system bar sits INSIDE the reserved edge, outside the content.
          // Deduct that edge only once. The child never changes element slots
          // when the phone is opened, closed or rotated.
          final content = Rect.fromLTRB(
            safe.left + (left ? railSize : 0),
            0,
            frame.width - safe.right - (left ? 0 : railSize),
            math.max(0, frame.height - bottom),
          );
          final bottomWidth =
              math.min(312.0, math.max(0.0, content.width - 24));
          final bar = tab ??
              Rect.fromLTWH(content.center.dx - bottomWidth / 2,
                  content.bottom + 4, bottomWidth, 64);
          // Do not place a Flutter scrollable underneath a native tab. Its
          // semantics can otherwise mask the native accessibility target.
          final metrics = MediaQuery.of(context).removePadding(
              removeLeft: true, removeRight: true, removeBottom: bottom > 0);
          return Stack(children: [
            Positioned.fromRect(
              rect: content,
              child: ShuttleViewport(
                bounds: content,
                child: MediaQuery(
                  data: metrics,
                  child: child,
                ),
              ),
            ),
            if (native)
              Positioned.fromRect(
                rect: bar,
                child: ShuttleControl(
                  state: {'index': index, 'rail': tab != null},
                  onSelect: onSelect,
                ),
              )
            else if (wide || tab != null)
              Positioned.fromRect(
                rect: tab ??
                    Rect.fromLTWH(left ? safe.left : content.right, 0, railSize,
                        frame.height),
                child: NavigationRail(
                  groupAlignment: 0,
                  labelType: NavigationRailLabelType.all,
                  destinations: [
                    for (final item in _tabs)
                      NavigationRailDestination(
                        icon: Icon(item.$1),
                        selectedIcon: Icon(item.$2),
                        label: Text(item.$3),
                      ),
                  ],
                  selectedIndex: index,
                  onDestinationSelected: onSelect,
                ),
              ),
          ]);
        }),
        bottomNavigationBar: footer
            ? SafeArea(
                top: false,
                bottom: false,
                child: BottomNavigationBar(
                  items: [
                    for (final item in _tabs)
                      BottomNavigationBarItem(
                          icon: Icon(item.$1),
                          activeIcon: Icon(item.$2),
                          label: item.$3),
                  ],
                  currentIndex: index,
                  selectedItemColor: theme.colorScheme.primary,
                  unselectedItemColor: theme.colorScheme.onSurfaceVariant,
                  onTap: onSelect,
                ),
              )
            : null,
      );
    });
  }
}
