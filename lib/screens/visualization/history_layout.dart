import 'package:flutter/material.dart';

import 'history_data.dart';
import 'yearly_summary/campus_panorama.dart';

const figureStyle = TextStyle(fontFeatures: [FontFeature.tabularFigures()]);

TextStyle numberStyle(BuildContext context, {double size = 34, Color? color}) =>
    figureStyle.copyWith(
        fontSize: size,
        height: 1.12,
        letterSpacing: size > 27 ? -1.1 : -.2,
        fontWeight: FontWeight.w700,
        color: color ?? Theme.of(context).colorScheme.onSurface);

TextStyle captionStyle(BuildContext context) =>
    Theme.of(context).textTheme.bodySmall!.copyWith(
          height: 1.48,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        );

/// Coordinates relative to the page viewport, excluding the system bars,
/// title and tab strip. A full-screen division is not a local midpoint.
class HistoryFold extends InheritedWidget {
  const HistoryFold({required this.rect, required super.child, super.key});
  final Rect? rect;
  static Rect? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HistoryFold>()?.rect;
  static double? upperPane(BuildContext context) {
    final fold = of(context);
    return fold != null && fold.width > fold.height ? fold.top : null;
  }

  @override
  bool updateShouldNotify(HistoryFold oldWidget) => oldWidget.rect != rect;
}

/// In portrait the content reads as one article. On a bend each pane is
/// independently scrollable, so neither controls nor charts straddle the fold.
class HistorySpread extends StatefulWidget {
  const HistorySpread({
    super.key,
    required this.first,
    required this.second,
    this.fraction = .48,
    this.after,
    this.gap = 20,
  });
  final Widget first;
  final Widget second;
  final Widget? after;
  final double fraction;
  final double gap;

  @override
  State<HistorySpread> createState() => _HistorySpreadState();
}

class _HistorySpreadState extends State<HistorySpread> {
  // Reparent the actual reports when the hinge moves. Recreating a PageView
  // can restore the old pixel offset but silently lose its page callbacks.
  final _firstKey = GlobalKey();
  final _detailsKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final fold = HistoryFold.of(context);
    final first = KeyedSubtree(key: _firstKey, child: widget.first);
    final details = KeyedSubtree(
        key: _detailsKey,
        child: widget.after == null
            ? widget.second
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                widget.second,
                const SizedBox(height: 18),
                widget.after!,
              ]));
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final height = constraints.maxHeight;
      final upright = fold != null && fold.height > fold.width;
      final tabletop = fold != null && !upright;
      final sideBySide = !tabletop && (width >= 690 || upright);
      const top = 16.0;

      Widget page(Widget child, {EdgeInsets? padding}) => SingleChildScrollView(
            primary: false,
            padding: padding ?? const EdgeInsets.fromLTRB(20, top, 20, 26),
            child: child,
          );
      if (tabletop && fold.top > 110 && height - fold.bottom > 110) {
        return Column(children: [
          SizedBox(
              height: fold.top,
              width: double.infinity,
              child: page(first,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 20, vertical: 12))),
          SizedBox(height: fold.height),
          Expanded(
              child: SizedBox(width: double.infinity, child: page(details))),
        ]);
      }
      if (sideBySide) {
        final onBend = upright && fold.left > 235 && width - fold.right > 235;
        final left = onBend ? fold.left : width * widget.fraction;
        return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
              width: left,
              child: page(first,
                  padding: EdgeInsets.fromLTRB(20, top, onBend ? 16 : 10, 26))),
          if (onBend) SizedBox(width: fold.width),
          Expanded(
              child: page(details,
                  padding: EdgeInsets.fromLTRB(onBend ? 16 : 10, top, 20, 26))),
        ]);
      }
      return page(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [first, SizedBox(height: widget.gap), details],
          ),
          padding: EdgeInsets.fromLTRB(
              width < 360 ? 14 : 20, top, width < 360 ? 14 : 20, 26));
    });
  }
}

class ReportPaper extends StatelessWidget {
  const ReportPaper(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(18)});
  final Widget child;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) => Material(
        clipBehavior: Clip.antiAlias,
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        child: Padding(padding: padding, child: child),
      );
}

class ReportHeading extends StatelessWidget {
  const ReportHeading(this.title, {super.key, this.detail});
  final String title;
  final String? detail;
  @override
  Widget build(BuildContext context) => Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          if (detail != null) Text(detail!, style: captionStyle(context)),
        ],
      );
}

class ReportRow extends StatelessWidget {
  const ReportRow(this.label, this.value,
      {super.key, this.color, this.selected = false, this.onTap});
  final String label;
  final String value;
  final Color? color;
  final bool selected;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final contents = Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(children: [
        if (color != null) ...[
          DecoratedBox(
              decoration: BoxDecoration(
                  color: color, borderRadius: BorderRadius.circular(3)),
              child: const SizedBox.square(dimension: 10)),
          const SizedBox(width: 9),
        ],
        Expanded(
            child: Text(label,
                style: theme.textTheme.bodyMedium?.copyWith(
                    color: selected
                        ? color ?? colors.primary
                        : colors.onSurfaceVariant))),
        const SizedBox(width: 8),
        Expanded(
            child: Text(value,
                textAlign: TextAlign.end,
                style: theme.textTheme.titleMedium?.merge(figureStyle))),
      ]),
    );
    if (onTap == null) return contents;
    return Semantics(
        selected: selected,
        button: true,
        child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(10),
            child: contents));
  }
}

class EmptyReport extends StatelessWidget {
  const EmptyReport(this.message,
      {super.key,
      this.detail,
      this.icon = Icons.insert_chart_outlined_rounded,
      this.showPanorama = false,
      this.action});
  final IconData icon;
  final String message;
  final String? detail;
  final Widget? action;
  final bool showPanorama;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fold = HistoryFold.of(context);
    final upper = HistoryFold.upperPane(context);
    return LayoutBuilder(builder: (context, bounds) {
      final split = bounds.maxWidth >= 690 || fold != null;
      final panorama = ConstrainedBox(
          constraints: BoxConstraints(maxWidth: split ? 410 : 275),
          child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: ColoredBox(
                  color: CampusPanorama.paper(theme.colorScheme),
                  child: const Padding(
                      padding: EdgeInsets.only(top: 20),
                      child: CampusPanorama()))));
      final contents = Column(mainAxisSize: MainAxisSize.min, children: [
        if (showPanorama && !split)
          panorama
        else
          DecoratedBox(
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: Icon(icon, color: theme.colorScheme.primary, size: 32)),
          ),
        const SizedBox(height: 18),
        Text(message,
            style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
        if (detail != null) ...[
          const SizedBox(height: 6),
          Text(detail!,
              style: captionStyle(context), textAlign: TextAlign.center),
        ],
        if (action != null) ...[const SizedBox(height: 18), action!],
      ]);
      if (!split) return ReportPlaceholder(child: contents);
      Widget panel(Widget child, double height) => ConstrainedBox(
            constraints: BoxConstraints(
                minHeight: (height - 44).clamp(0.0, double.infinity)),
            child: Center(child: child),
          );
      return HistorySpread(
        first: panel(panorama, upper ?? bounds.maxHeight),
        second: panel(contents,
            upper == null ? bounds.maxHeight : bounds.maxHeight - fold!.bottom),
      );
    });
  }
}

class ReportPlaceholder extends StatelessWidget {
  const ReportPlaceholder({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final fold = HistoryFold.of(context);
    final upright = fold != null && fold.height > fold.width;
    final flat = fold != null && !upright;
    return Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: upright ? fold.left : double.infinity,
        height: flat ? fold.top : double.infinity,
        child: Align(
            alignment: const Alignment(0, -.18),
            child: SingleChildScrollView(
              primary: false,
              padding: const EdgeInsets.all(24),
              child: child,
            )),
      ),
    );
  }
}

class DayItinerary extends StatelessWidget {
  const DayItinerary(
      {required this.date,
      required this.trips,
      this.onPrevious,
      this.onNext,
      super.key});
  final DateTime date;
  final VoidCallback? onPrevious, onNext;
  final List<Trip> trips;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    Color statusColor(Trip trip) => trip.missed
        ? colors.error
        : trip.checked
            ? colors.secondary
            : colors.onSurfaceVariant;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
            child: Wrap(
                spacing: 10,
                runSpacing: 3,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
              Text(
                  '${date.year == DateTime.now().year ? dayOf(date) : dateOf(date)}  ${weekdayOf(date)}',
                  style: theme.textTheme.titleMedium),
              if ((onPrevious != null || onNext != null) && trips.length > 1)
                Text('${trips.length} 次预约', style: captionStyle(context)),
            ])),
        if (onPrevious != null || onNext != null) ...[
          IconButton(
              tooltip: '上一个预约日',
              icon: const Icon(Icons.chevron_left_rounded),
              onPressed: onPrevious),
          IconButton(
              tooltip: '下一个预约日',
              icon: const Icon(Icons.chevron_right_rounded),
              onPressed: onNext),
        ] else
          Text('${trips.length} 次预约', style: captionStyle(context)),
      ]),
      const SizedBox(height: 8),
      ReportPaper(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
        child: Column(children: [
          if (trips.isEmpty)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 25),
                child: Text('这一天没有乘车记录',
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: colors.onSurfaceVariant))),
          for (final trip in trips) ...[
            if (trip != trips.first) const Divider(height: 1),
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 15),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Text(trip.time,
                                style: numberStyle(context, size: 23)),
                            Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(
                                  trip.missed
                                      ? Icons.error_outline_rounded
                                      : trip.checked
                                          ? Icons.check_circle_outline_rounded
                                          : Icons.schedule_rounded,
                                  size: 15,
                                  color: statusColor(trip)),
                              const SizedBox(width: 5),
                              Flexible(
                                  child: Text(trip.status,
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                              color: statusColor(trip)))),
                            ]),
                          ]),
                      const SizedBox(height: 6),
                      Text(trip.route.replaceAll(RegExp(r'\s*→\s*'), '  →  '),
                          style: theme.textTheme.bodyMedium),
                      if (trip.checked && trip.checkIn != null) ...[
                        const SizedBox(height: 3),
                        Text('签到  ${timeOf(trip.checkIn!)}',
                            style: captionStyle(context).merge(figureStyle)),
                      ],
                    ])),
          ],
        ]),
      ),
    ]);
  }
}

/// Both calendars lead to the same day view. Arrows skip unbooked days,
/// which still remain selectable directly in the grid.
class CalendarDetails extends StatelessWidget {
  const CalendarDetails({
    super.key,
    required this.history,
    required this.date,
    required this.onSelect,
    this.wholePeriod = false,
  });
  final RideHistory history;
  final DateTime date;
  final ValueChanged<DateTime> onSelect;
  final bool wholePeriod;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    DateTime? previous;
    DateTime? next;
    final weekdays = List.filled(7, 0);
    int total = 0;
    for (final day in history.days.entries) {
      if (day.key.isBefore(date)) previous = day.key;
      if (day.key.isAfter(date)) next ??= day.key;
      if (!wholePeriod &&
          (day.key.year != date.year || day.key.month != date.month)) {
        continue;
      }
      final count = day.value.length;
      weekdays[day.key.weekday - 1] += count;
      total += count;
    }
    final peak = weekdays.reduce((a, b) => a > b ? a : b);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      DayItinerary(
        date: date,
        trips: history.days[date] ?? const [],
        onPrevious: previous == null ? null : () => onSelect(previous!),
        onNext: next == null ? null : () => onSelect(next!),
      ),
      if (peak > 0) ...[
        const SizedBox(height: 16),
        ReportPaper(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
              ReportHeading(wholePeriod ? '按星期统计' : '${date.month} 月预约分布',
                  detail: '共 $total 次'),
              const SizedBox(height: 18),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                for (int i = 0; i < 7; i++)
                  Expanded(
                      child: Semantics(
                    label: '周${'一二三四五六日'[i]}，${weekdays[i]} 次预约',
                    excludeSemantics: true,
                    child: Column(children: [
                      FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('${weekdays[i]}',
                              style: captionStyle(context).merge(figureStyle))),
                      const SizedBox(height: 5),
                      FractionallySizedBox(
                          widthFactor: .45,
                          child: Container(
                              height:
                                  weekdays[i] > 0 ? 53 * weekdays[i] / peak : 1,
                              decoration: BoxDecoration(
                                  color: weekdays[i] == 0
                                      ? theme.colorScheme.outlineVariant
                                      : weekdays[i] == peak
                                          ? theme.colorScheme.primary
                                          : theme.colorScheme.primary
                                              .withValues(
                                                  alpha:
                                                      MediaQuery.highContrastOf(
                                                              context)
                                                          ? .74
                                                          : .43),
                                  borderRadius: BorderRadius.circular(4)))),
                      const SizedBox(height: 6),
                      FittedBox(
                          fit: BoxFit.scaleDown,
                          child:
                              Text('一二三四五六日'[i], style: captionStyle(context))),
                    ]),
                  ))
              ]),
            ])),
      ],
    ]);
  }
}
