import 'package:flutter/material.dart';

import '../../models/ride_info.dart';
import 'history_data.dart';
import 'history_layout.dart';

class RideCalendarCard extends StatefulWidget {
  RideCalendarCard({super.key, required List<RideInfo> rides})
      : history = RideHistory(rides);
  const RideCalendarCard.fromHistory(this.history, {super.key});
  final RideHistory history;

  @override
  State<RideCalendarCard> createState() => _RideCalendarCardState();
}

int _monthIndex(DateTime date) => date.year * 12 + date.month - 1;

class _RideCalendarCardState extends State<RideCalendarCard>
    with AutomaticKeepAliveClientMixin {
  RideHistory get data => widget.history;
  late DateTime _day = data.lastDay;
  late final PageController _controller = PageController(initialPage: _index);
  int get _first => _monthIndex(data.start);
  int get _index => _monthIndex(_day) - _first;
  int get _last => _monthIndex(data.today) - _first;
  @override
  bool get wantKeepAlive => true;

  @override
  void didUpdateWidget(RideCalendarCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_day.isBefore(data.start) || _day.isAfter(data.today)) {
      _day = data.lastDay;
    }
    if (_monthIndex(oldWidget.history.start) != _first) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _controller.hasClients) _controller.jumpToPage(_index);
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _change(int index) {
    final month = _first + index;
    setState(() {
      _day = data.days.keys.lastWhere((d) => _monthIndex(d) == month,
          orElse: () => index == _last
              ? data.today
              : index == 0
                  ? data.start
                  : DateTime(month ~/ 12, month % 12 + 1));
    });
  }

  void _select(DateTime day) {
    final target = _monthIndex(day) - _first;
    if (target != _index && _controller.hasClients) {
      _controller.jumpToPage(target);
    }
    setState(() => _day = day);
  }

  void _goTo(int index) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpToPage(index);
    } else {
      _controller.animateToPage(index,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final count = data.days.entries
        .where((e) => _monthIndex(e.key) == _monthIndex(_day))
        .fold<int>(0, (n, e) => n + e.value.length);
    final upper = HistoryFold.upperPane(context);
    final compact = upper != null;
    final weeks = ((DateTime(_day.year, _day.month).weekday -
                1 +
                DateTime(_day.year, _day.month + 1, 0).day) /
            7)
        .ceil();
    final daySize = compact ? ((upper - 110) / weeks).clamp(29.0, 34.0) : 41.0;
    final today = TextButton(
      style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          minimumSize: const Size(40, 34)),
      onPressed: _day == data.today ? null : () => _select(data.today),
      child: const Text('今天'),
    );
    final format = figureStyle.copyWith(fontWeight: FontWeight.w600);
    return HistorySpread(
      first: ReportPaper(
        padding: EdgeInsets.fromLTRB(10, 5, 10, compact ? 4 : 5),
        child: Column(children: [
          Row(children: [
            const SizedBox(width: 8),
            Expanded(
                child: FittedBox(
                    alignment: Alignment.centerLeft,
                    fit: BoxFit.scaleDown,
                    child: Text('${_day.year} 年 ${_day.month} 月',
                        style: theme.textTheme.titleMedium?.merge(format)))),
            if (compact) ...[
              Expanded(
                  child: Text('共 $count 次预约',
                      style: captionStyle(context), textAlign: TextAlign.end)),
              const SizedBox(width: 10),
              today,
            ],
            IconButton(
                icon: const Icon(Icons.chevron_left_rounded),
                tooltip: '上个月',
                onPressed: _index == 0 ? null : () => _goTo(_index - 1)),
            IconButton(
                icon: const Icon(Icons.chevron_right_rounded),
                tooltip: '下个月',
                onPressed: _index == _last ? null : () => _goTo(_index + 1)),
          ]),
          SizedBox(
              height: compact ? 23 : 28,
              child: Row(children: [
                for (int i = 0; i < 7; i++)
                  Expanded(
                      child: Center(
                          child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('一二三四五六日'[i],
                                  style: captionStyle(context))))),
              ])),
          SizedBox(
            height: weeks * daySize,
            child: PageView.builder(
              controller: _controller,
              itemCount: _last + 1,
              onPageChanged: _change,
              itemBuilder: (_, index) {
                final month = _first + index;
                final first = DateTime(month ~/ 12, month % 12 + 1);
                final cells = List.generate(
                    42, (i) => shiftDay(first, 1 - first.weekday + i));
                final rows = ((first.weekday -
                            1 +
                            DateTime(first.year, first.month + 1, 0).day) /
                        7)
                    .ceil();
                return Column(children: [
                  for (int week = 0; week < rows; week++)
                    Expanded(
                        child: Row(children: [
                      for (final date in cells.skip(7 * week).take(7))
                        Expanded(
                            child: date.month != first.month
                                ? const SizedBox.shrink()
                                : _CalendarDay(
                                    date: date,
                                    count: data.days[date]?.length ?? 0,
                                    current: date == data.today,
                                    selected: date == _day,
                                    onTap: date.isBefore(data.start) ||
                                            date.isAfter(data.today)
                                        ? null
                                        : () => setState(() => _day = date))),
                    ])),
                ]);
              },
            ),
          ),
          if (!compact)
            Padding(
                padding: const EdgeInsets.fromLTRB(8, 3, 8, 0),
                child: Row(children: [
                  Icon(Icons.circle, size: 6, color: colors.primary),
                  const SizedBox(width: 6),
                  Expanded(
                      child:
                          Text('本月共 $count 次预约', style: captionStyle(context))),
                  today,
                ])),
        ]),
      ),
      second: CalendarDetails(history: data, date: _day, onSelect: _select),
    );
  }
}

class _CalendarDay extends StatelessWidget {
  const _CalendarDay(
      {required this.date,
      required this.count,
      required this.current,
      required this.selected,
      required this.onTap});
  final DateTime date;
  final int count;
  final bool current;
  final bool selected;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ink = selected
        ? colors.onPrimary
        : current
            ? colors.primary
            : onTap == null
                ? colors.onSurfaceVariant.withValues(
                    alpha: MediaQuery.highContrastOf(context) ? .76 : .45)
                : colors.onSurface;
    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: selected,
      onTap: onTap,
      label: '${dateOf(date)}，$count 次预约',
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 20,
        child: Center(
            child: AspectRatio(
                aspectRatio: 1,
                child: Padding(
                  padding: const EdgeInsets.all(1.5),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: selected ? colors.primary : null),
                    child: Stack(alignment: Alignment.center, children: [
                      Padding(
                          padding: const EdgeInsets.fromLTRB(3, 2, 3, 6),
                          child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('${date.day}',
                                  style: figureStyle.copyWith(
                                      color: ink,
                                      fontSize: 14,
                                      fontWeight: current || selected
                                          ? FontWeight.w700
                                          : FontWeight.w500)))),
                      if (count > 0)
                        Positioned(
                            bottom: 3,
                            child:
                                Row(mainAxisSize: MainAxisSize.min, children: [
                              for (int i = 0; i < count.clamp(1, 3); i++)
                                Container(
                                    margin: const EdgeInsets.symmetric(
                                        horizontal: 1),
                                    width: 3,
                                    height: 3,
                                    decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: selected
                                            ? colors.onPrimary
                                            : colors.primary)),
                            ])),
                    ]),
                  ),
                ))),
      ),
    );
  }
}
