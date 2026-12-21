import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../widgets/lakeside.dart';
import 'timetable.dart';

/// Always seven local calendar dates, including today, even at month end.
class ReservationCalendar extends StatelessWidget {
  final DateTime focusedDay;
  final DateTime? selectedDay;
  final void Function(DateTime, DateTime) onDaySelected;
  final Set<String> reservedDates;
  final DateTime? today;

  const ReservationCalendar({
    super.key,
    required this.focusedDay,
    required this.selectedDay,
    required this.onDaySelected,
    this.reservedDates = const {},
    this.today,
  });

  static const _weekdays = ['一', '二', '三', '四', '五', '六', '日'];

  @override
  Widget build(BuildContext context) {
    final start = today ?? DateTime.now();
    final day = selectedDay ?? focusedDay;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final days = List.generate(
        7, (offset) => DateTime(start.year, start.month, start.day + offset));
    final scale = MediaQuery.textScalerOf(context);
    final compact = MediaQuery.sizeOf(context).height < 520;
    return LayoutBuilder(builder: (context, bounds) {
      final minTitle = scale.scale(31) * 4 + 20;
      final scenicWidth = (bounds.maxWidth - minTitle).clamp(0.0, 238.0);
      final cellWidth =
          (bounds.maxWidth / 7).clamp(scale.scale(21) + 23, double.infinity);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (!compact)
          Row(children: [
            Expanded(
                child: Padding(
                    padding: const EdgeInsets.only(left: 7, top: 5, bottom: 4),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                              header: true,
                              child: Text('班车预约',
                                  style: theme.textTheme.headlineLarge
                                      ?.copyWith(
                                          fontSize: 30, letterSpacing: -.75))),
                          const SizedBox(height: 5),
                          Text(
                              '${day.month}月${day.day}日  星期${_weekdays[day.weekday - 1]}',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w500,
                                  color: colors.onSurfaceVariant)),
                        ]))),
            if (scenicWidth >= 100)
              SizedBox(width: scenicWidth, child: const Lakeside()),
          ])
        else
          Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('班车预约', style: theme.textTheme.headlineSmall),
                Text(
                    '${day.month}月${day.day}日  星期${_weekdays[day.weekday - 1]}',
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: colors.onSurfaceVariant)),
              ]),
        SizedBox(height: compact ? 8 : 14),
        _DateStrip(
          width: bounds.maxWidth,
          cell: cellWidth,
          selected: days.indexWhere((d) => DateUtils.isSameDay(d, day)),
          children: [
            for (final date in days)
              _day(context, date, DateUtils.isSameDay(start, date)),
          ],
        ),
      ]);
    });
  }

  Widget _day(BuildContext context, DateTime date, bool isToday) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selected = DateUtils.isSameDay(date, selectedDay ?? focusedDay);
    final booked = reservedDates.contains(dayKey(date));
    final weekday = _weekdays[date.weekday - 1];
    void choose() {
      if (selected) return;
      HapticFeedback.selectionClick();
      onDaySelected(date, date);
    }

    final ink = selected
        ? colors.onPrimary
        : isToday
            ? colors.primary
            : colors.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      excludeSemantics: true,
      label: '${date.month}月${date.day}日 星期$weekday${booked ? "，有预约" : ""}',
      onTap: choose,
      child: Center(
          child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 76),
        child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Material(
              color: selected ? colors.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(19),
              clipBehavior: Clip.antiAlias,
              animationDuration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              child: InkWell(
                  onTap: choose,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 5),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(isToday ? '今' : weekday,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.labelMedium?.copyWith(
                                  color: selected || isToday
                                      ? ink
                                      : colors.onSurfaceVariant,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500)),
                          const SizedBox(height: 3),
                          Text('${date.day}',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 19,
                                  height: 1.17,
                                  color: ink,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ])),
                          const SizedBox(height: 4),
                          Center(
                              child: Container(
                                  height: 4,
                                  width: 4,
                                  decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: booked
                                          ? (selected
                                              ? colors.onPrimary
                                              : colors.primary)
                                          : null))),
                        ]),
                  )),
            )),
      )),
    );
  }
}

/// The week may be wider than a folded screen at larger text sizes. Reveal
/// the selected day when geometry changes, without disturbing manual swipes
/// when the schedule or the reservation count refreshes.
class _DateStrip extends StatefulWidget {
  const _DateStrip(
      {required this.width,
      required this.cell,
      required this.selected,
      required this.children});
  final double width;
  final double cell;
  final int selected;
  final List<Widget> children;

  @override
  State<_DateStrip> createState() => _DateStripState();
}

class _DateStripState extends State<_DateStrip> {
  late final _scroll = ScrollController(
    initialScrollOffset: _target(0),
    keepScrollOffset: false,
  );

  double _target(double current) {
    if (widget.selected < 0) return 0;
    final start = widget.selected * widget.cell;
    final end = start + widget.cell;
    if (start < current) return start;
    if (end > current + widget.width) return end - widget.width;
    return current;
  }

  @override
  void didUpdateWidget(_DateStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cell == widget.cell &&
        oldWidget.width == widget.width &&
        oldWidget.selected == widget.selected) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final next =
          _target(_scroll.offset).clamp(0.0, _scroll.position.maxScrollExtent);
      if ((next - _scroll.offset).abs() > .01) _scroll.jumpTo(next);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
      controller: _scroll,
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        for (final child in widget.children)
          SizedBox(width: widget.cell, child: child),
      ]));
}

class ReservationHeader extends StatelessWidget {
  const ReservationHeader(
      {super.key,
      required this.focusedDay,
      required this.selectedDay,
      required this.onDaySelected,
      this.reservedDates = const {},
      this.today});
  final DateTime focusedDay;
  final DateTime? selectedDay;
  final DateTime? today;
  final Set<String> reservedDates;
  final void Function(DateTime, DateTime) onDaySelected;
  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).height < 520;
    return Padding(
        padding:
            EdgeInsets.fromLTRB(15, compact ? 9 : 16, 15, compact ? 10 : 15),
        child: ReservationCalendar(
            focusedDay: focusedDay,
            selectedDay: selectedDay,
            reservedDates: reservedDates,
            today: today,
            onDaySelected: onDaySelected));
  }
}

/// Summary rows are read-only. Opening a row never cancels the trip.
class ReservedTrips extends StatelessWidget {
  const ReservedTrips(
      {super.key,
      required this.buses,
      required this.reserved,
      required this.onDetails});

  final List<dynamic> buses;
  final Map<String, dynamic> reserved;
  final ValueChanged<Departure> onDetails;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final trips = buses
        .whereType<Departure>()
        .where((bus) =>
            bus['unresolvedPeriod'] != true &&
            reserved.containsKey(tripKey(bus)))
        .toList()
      ..sort((a, b) => a['yaxis'].compareTo(b['yaxis']));
    final unresolved =
        buses.whereType<Departure>().any((b) => b['unresolvedPeriod'] == true);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Divider(),
        const SizedBox(height: 21),
        Text('当天已约', style: theme.textTheme.titleMedium),
        const SizedBox(height: 12),
        if (unresolved) const Text('有同一时间的预约待核对，请查看北大办事大厅。'),
        if (trips.isEmpty && !unresolved)
          Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text('暂无待出发的预约',
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: colors.onSurfaceVariant))),
        for (final bus in trips)
          Card(
            clipBehavior: Clip.antiAlias,
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
              leading:
                  Icon(Icons.check_circle_rounded, color: colors.secondary),
              title: Text(bus['yaxis'],
                  style: theme.textTheme.titleLarge?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()])),
              subtitle: Text(routeStops(bus).map(shortStop).join(' → '),
                  style: theme.textTheme.bodyMedium),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => onDetails(bus),
            ),
          ),
      ]),
    );
  }
}
