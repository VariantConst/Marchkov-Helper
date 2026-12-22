import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../widgets/display_division.dart';
import '../reservation/timetable.dart' show routeStops, serviceLabel, shortStop;
import 'ride_card.dart';
import 'ride_card_header.dart';

/// One view for the live ride page and offline previews. Navigation and
/// gesture state stay here so a size change cannot initiate a transaction.
class RideBoard extends StatefulWidget {
  const RideBoard({
    super.key,
    required this.cards,
    this.clock,
    this.loading = false,
    this.failed = false,
    this.loadingLabel = '正在同步班车',
    this.onRetryLogin,
    this.onRefresh,
    this.onOpenSchedule,
    this.onSelect,
    this.onRetryTicket,
    this.onMakeReservation,
    this.onCancelReservation,
    this.busyIndex,
    this.checking = const {},
    this.onToggleBrightness,
    this.brightnessOn = false,
  });

  final List<Map<String, dynamic>> cards;
  final ValueListenable<DateTime>? clock;
  final bool loading;
  final bool failed;
  final String loadingLabel;
  final VoidCallback? onRetryLogin;
  final RefreshCallback? onRefresh;
  final VoidCallback? onOpenSchedule;
  final ValueChanged<int>? onSelect;
  final ValueChanged<int>? onRetryTicket;
  final ValueChanged<int>? onMakeReservation;
  final ValueChanged<int>? onCancelReservation;
  final int? busyIndex;
  final Set<int> checking;
  final VoidCallback? onToggleBrightness;
  final bool brightnessOn;

  @override
  State<RideBoard> createState() => _RideBoardState();
}

class _RideBoardState extends State<RideBoard> with TickerProviderStateMixin {
  late TabController _tabs;
  int _selected = 0;

  void _configureTabs([int selected = 0]) {
    _selected = selected;
    _tabs = TabController(
      initialIndex: selected,
      length: widget.cards.length,
      animationDuration: const Duration(milliseconds: 260),
      vsync: this,
    )..addListener(_selectionChanged);
  }

  void _selectionChanged() {
    if (_tabs.indexIsChanging || _tabs.index == _selected) return;
    setState(() => _selected = _tabs.index);
    widget.onSelect?.call(_selected);
  }

  @override
  void initState() {
    super.initState();
    _configureTabs();
  }

  @override
  void didUpdateWidget(RideBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cards.length != widget.cards.length) {
      // The live list can insert a sold-out personal trip at the front.
      // Keep the tab a person selected while the list was being checked.
      var selected = 0;
      if (_selected != 0 && _selected < oldWidget.cards.length) {
        final previous = oldWidget.cards[_selected];
        final match = widget.cards.indexWhere((card) =>
            card['resource'] == previous['resource'] &&
            card['period'] == previous['period'] &&
            card['date'] == previous['date'] &&
            card['departureTime'] == previous['departureTime'] &&
            card['routeName'] == previous['routeName']);
        if (match >= 0) selected = match;
      }
      _tabs.dispose();
      _configureTabs(selected);
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final viewport = ShuttleViewport.of(context);
    final top = viewport.top + MediaQuery.paddingOf(context).top;
    final date = !widget.loading && _selected < widget.cards.length
        ? DateTime.tryParse(widget.cards[_selected]['date'] ?? '')
        : null;
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(builder: (context, bounds) {
          final multiple = !widget.loading && widget.cards.length > 1;
          final fold = activeDivision(context);
          final tabletop = fold != null && fold.width > fold.height;
          final short = bounds.maxHeight < 515 || tabletop;
          final header = short ? 54.0 : 68.0;
          final tabsHeight = multiple ? (short ? 42.0 : 50.0) : 0.0;
          final small = bounds.maxWidth < 350;
          final edge = small ? 14.0 : 20.0;
          final gap =
              (multiple && !short) || (tabletop && !multiple) ? 12.0 : 4.0;
          final sceneTop = top + header + tabsHeight + gap;

          Widget ticket(int index) {
            return Padding(
              padding: EdgeInsets.symmetric(
                  horizontal: edge - RideCard.horizontalMargin),
              child: RideCard(
                cardState: widget.cards[index],
                clock: widget.clock,
                isGoingToYanyuan: true,
                isToggleLoading: widget.busyIndex == index ||
                    widget.checking.contains(index),
                lockActions: widget.busyIndex != null,
                onMakeReservation: () => widget.onMakeReservation?.call(index),
                onCancelReservation: () =>
                    widget.onCancelReservation?.call(index),
                onRetry: widget.onRetryTicket == null
                    ? null
                    : () => widget.onRetryTicket!(index),
                sceneTop: sceneTop,
              ),
            );
          }

          Widget body;
          if (widget.loading || widget.failed || widget.cards.isEmpty) {
            body = RideNotice(
              sceneTop: sceneTop,
              loading: widget.loading,
              loadingLabel: widget.loadingLabel,
              failed: widget.failed,
              onRetryLogin: widget.onRetryLogin,
              onRefresh: widget.onRefresh,
              onOpenSchedule: widget.onOpenSchedule,
            );
          } else if (multiple) {
            body = Semantics(
              hint: '左右滑动切换班次',
              child: TabBarView(
                controller: _tabs,
                children: List.generate(widget.cards.length, ticket),
              ),
            );
          } else {
            body = ticket(0);
          }

          if (widget.onRefresh != null) {
            body = RefreshIndicator(
              onRefresh: widget.onRefresh!,
              notificationPredicate: (notice) =>
                  notice.metrics.axis == Axis.vertical,
              child: body,
            );
          }
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                  maxWidth: tabletop ||
                          (fold == null &&
                              bounds.maxWidth < 760 &&
                              bounds.maxHeight > bounds.maxWidth)
                      ? RideCard.portraitWidth + edge * 2
                      : 980),
              child: Column(children: [
                SizedBox(
                  height: header,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: edge),
                    child: _Toolbar(
                      date: date ?? widget.clock?.value ?? DateTime.now(),
                      compact: short,
                      onRefresh: widget.onRefresh,
                      onToggleBrightness: widget.onToggleBrightness,
                      brightnessOn: widget.brightnessOn,
                    ),
                  ),
                ),
                if (multiple)
                  SizedBox(
                    height: tabsHeight,
                    child: _DepartureTabs(
                        cards: widget.cards, controller: _tabs, edge: edge),
                  ),
                SizedBox(height: gap),
                Expanded(child: body),
              ]),
            ),
          );
        }),
      ),
    );
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.date,
    required this.compact,
    required this.onRefresh,
    required this.onToggleBrightness,
    required this.brightnessOn,
  });

  final bool compact;
  final DateTime date;
  final RefreshCallback? onRefresh;
  final VoidCallback? onToggleBrightness;
  final bool brightnessOn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final day = '一二三四五六日'[date.weekday - 1];
    final colors = theme.colorScheme;
    final controls = [
      if (onToggleBrightness != null)
        IconButton(
          tooltip: brightnessOn ? '恢复系统亮度' : '使用乘车亮度',
          isSelected: brightnessOn,
          onPressed: onToggleBrightness,
          iconSize: 21,
          icon: const Icon(Icons.brightness_medium_outlined),
          selectedIcon: Icon(Icons.light_mode_rounded, color: colors.primary),
        ),
      if (onRefresh != null)
        IconButton(
          tooltip: '刷新乘车信息',
          onPressed: onRefresh,
          iconSize: 22,
          icon: const Icon(Icons.refresh_rounded),
        ),
    ];
    return Row(
      children: [
        Semantics(
          header: true,
          child: Text('乘车',
              style: theme.textTheme.headlineMedium
                  ?.copyWith(fontSize: compact ? 24 : 28, letterSpacing: -.65),
              textScaler:
                  MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.35)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text('${date.month}月${date.day}日  周$day',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: colors.onSurfaceVariant)),
          ),
        ),
        if (controls.isNotEmpty)
          Material(
            color: colors.surface,
            shape: const StadiumBorder(),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              for (final b in controls) ...[
                if (b != controls.first)
                  const SizedBox(height: 17, child: VerticalDivider(width: 1)),
                b,
              ],
            ]),
          ),
      ],
    );
  }
}

/// Time alone isn't enough to distinguish overlapping departures. Show
/// destination and, for simultaneous variants, the intermediate stops.
class _DepartureTabs extends StatelessWidget {
  const _DepartureTabs(
      {required this.cards, required this.controller, required this.edge});
  final List<Map<String, dynamic>> cards;
  final TabController controller;
  final double edge;

  List<String> _labels() {
    final trips = [
      for (var i = 0; i < cards.length; i++)
        {
          'route_name': cards[i]['routeName'],
          'yaxis': cards[i]['departureTime'],
          'time_id': cards[i]['period'] ?? i + 1,
        },
    ];
    String destination(Map<String, dynamic> trip) {
      final stops = routeStops(trip);
      return stops.isEmpty ? '班车' : shortStop(stops.last);
    }

    return trips.map((trip) {
      final end = destination(trip);
      final same = trips
          .where((other) =>
              other['yaxis'] == trip['yaxis'] && destination(other) == end)
          .toList();
      final variant = same.length < 2
          ? null
          : trip['time_id'] == ''
              ? '我的预约'
              : serviceLabel(trip, same);
      final label = "${trip['yaxis']}  $end";
      return variant == null ? label : '$label · $variant';
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final fold = activeDivision(context);
    final viewport = ShuttleViewport.of(context);
    final labels = _labels();
    return LayoutBuilder(builder: (context, bounds) {
      final book = fold != null && fold.height > fold.width;
      // On a folded panel keep every interactive label off the hinge,
      // even with the system controls occupying the leading safe edge.
      final width = book
          ? (fold.left - viewport.center.dx + bounds.maxWidth / 2)
              .clamp(0.0, bounds.maxWidth)
          : bounds.maxWidth;
      final horizontal = math.min(16.0, width / 28);
      final strip = TabBar(
        controller: controller,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        labelColor: colors.primary,
        unselectedLabelColor: colors.onSurfaceVariant,
        dividerColor: colors.outlineVariant,
        labelStyle: theme.textTheme.titleMedium?.copyWith(
            fontSize: 15, fontFeatures: const [FontFeature.tabularFigures()]),
        indicatorColor: colors.primary,
        indicatorSize: TabBarIndicatorSize.label,
        indicatorWeight: 3,
        padding:
            EdgeInsets.symmetric(horizontal: math.max(0, edge - horizontal)),
        labelPadding: EdgeInsets.symmetric(horizontal: horizontal),
        onTap: (_) => HapticFeedback.selectionClick(),
        tabs: [
          for (final label in labels)
            Tab(
                child: Text(label,
                    maxLines: 1,
                    textScaler: MediaQuery.textScalerOf(context)
                        .clamp(maxScaleFactor: 1.5))),
        ],
      );
      if (!book) return strip;
      final right = bounds.maxWidth - width - fold.width;
      return Row(children: [
        SizedBox(width: width, child: strip),
        const Spacer(),
        if (right >= 180)
          Padding(
            padding: EdgeInsets.only(right: edge - 8),
            child: ListenableBuilder(
                listenable: controller,
                builder: (context, _) {
                  final selected = controller.index;
                  Widget step(int delta) {
                    final index = selected + delta;
                    return IconButton(
                      tooltip: delta < 0 ? '上一班' : '下一班',
                      icon: Icon(delta < 0
                          ? Icons.chevron_left_rounded
                          : Icons.chevron_right_rounded),
                      onPressed: index < 0 || index >= cards.length
                          ? null
                          : () {
                              HapticFeedback.selectionClick();
                              controller.animateTo(index);
                            },
                    );
                  }

                  return Row(mainAxisSize: MainAxisSize.min, children: [
                    step(-1),
                    Text('${selected + 1} / ${cards.length}',
                        style: theme.textTheme.labelMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()]),
                        textScaler: MediaQuery.textScalerOf(context)
                            .clamp(maxScaleFactor: 1.4)),
                    step(1),
                  ]);
                }),
          ),
      ]);
    });
  }
}
