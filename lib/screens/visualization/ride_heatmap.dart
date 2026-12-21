import 'package:flutter/material.dart';

import '../../models/ride_info.dart';
import 'history_data.dart';
import 'history_layout.dart';

class RideHeatmap extends StatefulWidget {
  RideHeatmap({super.key, required List<RideInfo> rides})
      : history = RideHistory(rides);
  const RideHeatmap.fromHistory(this.history, {super.key});
  final RideHistory history;
  @override
  State<RideHeatmap> createState() => _RideHeatmapState();
}

class _RideHeatmapState extends State<RideHeatmap>
    with AutomaticKeepAliveClientMixin {
  RideHistory get data => widget.history;
  late DateTime _selected = data.lastDay;
  final _weeks = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _reveal(_selected, animate: false);
    });
  }

  @override
  void dispose() {
    _weeks.dispose();
    super.dispose();
  }

  void _goTo(DateTime date) {
    setState(() => _selected = date);
    _reveal(date);
  }

  void _reveal(DateTime date, {bool animate = true}) {
    if (!_weeks.hasClients) return;
    final monday = shiftDay(date, 1 - date.weekday);
    final index = calendarDistance(monday, data.today) ~/ 7;
    final position = _weeks.position;
    final total = calendarDistance(
                shiftDay(data.start, 1 - data.start.weekday), data.today) ~/
            7 +
        1;
    final cell =
        (position.maxScrollExtent + position.viewportDimension) / total;
    final start = index * cell;
    if (start >= position.pixels &&
        start + cell <= position.pixels + position.viewportDimension) {
      return;
    }
    final target = (start + (cell - position.viewportDimension) / 2)
        .clamp(0.0, position.maxScrollExtent);
    if (!animate || MediaQuery.disableAnimationsOf(context)) {
      _weeks.jumpTo(target);
    } else {
      _weeks.animateTo(target,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic);
    }
  }

  @override
  bool get wantKeepAlive => true;

  @override
  void didUpdateWidget(RideHeatmap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selected.isBefore(data.start) || _selected.isAfter(data.today)) {
      _selected = data.lastDay;
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (data.trips.isEmpty) {
      return const EmptyReport('所选时段没有预约', icon: Icons.calendar_month_outlined);
    }
    final colors = Theme.of(context).colorScheme;
    final upper = HistoryFold.upperPane(context);
    final firstMonday = shiftDay(data.start, 1 - data.start.weekday);
    final weeks = calendarDistance(firstMonday, data.today) ~/ 7 + 1;
    final palette = [
      Color.alphaBlend(colors.onSurface.withValues(alpha: .06), colors.surface),
      for (final alpha in [.20, .43, .72, 1.0])
        Color.alphaBlend(
            colors.primary.withValues(alpha: alpha), colors.surface),
    ];
    return HistorySpread(
      first: ReportPaper(
        padding: EdgeInsets.symmetric(
            horizontal: 16, vertical: upper == null ? 16 : 10),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ReportHeading('${data.days.length} 天有预约',
              detail: '共 ${data.trips.length} 次'),
          SizedBox(height: upper == null ? 16 : 6),
          LayoutBuilder(builder: (context, bounds) {
            final cell = ((bounds.maxWidth - 43) / 7)
                .clamp(18.0, upper == null ? 38.0 : 30.0);
            final chartHeight = upper == null
                ? MediaQuery.sizeOf(context).height * .4
                : upper - 132;
            final limit =
                (chartHeight / cell).floor().clamp(upper == null ? 5 : 3, 12);
            return Column(children: [
              Row(children: [
                const SizedBox(width: 43),
                for (int i = 0; i < 7; i++)
                  Expanded(
                      child: Center(
                          child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('一二三四五六日'[i],
                                  style: captionStyle(context))))),
                if (weeks > limit) const SizedBox(width: 6),
              ]),
              const SizedBox(height: 6),
              SizedBox(
                height: weeks.clamp(1, limit) * cell,
                child: Scrollbar(
                    controller: _weeks,
                    thumbVisibility: weeks > limit,
                    thickness: 2.5,
                    radius: const Radius.circular(3),
                    child: ListView.builder(
                      controller: _weeks,
                      reverse: true,
                      primary: false,
                      padding: EdgeInsets.only(right: weeks > limit ? 6 : 0),
                      itemCount: weeks,
                      itemExtent: cell,
                      itemBuilder: (context, index) {
                        final monday =
                            shiftDay(firstMonday, 7 * (weeks - 1 - index));
                        final sunday = shiftDay(monday, 6);
                        final monthStart =
                            sunday.day <= 7 || monday == firstMonday;
                        final labelDate =
                            sunday.isAfter(data.today) ? data.today : sunday;
                        return Row(children: [
                          SizedBox(
                              width: 43,
                              child: monthStart
                                  ? FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                          labelDate.month == 1 ||
                                                  monday == firstMonday
                                              ? '${labelDate.year}\n${labelDate.month} 月'
                                              : '${labelDate.month} 月',
                                          style: captionStyle(context)
                                              .merge(figureStyle)))
                                  : null),
                          for (int i = 0; i < 7; i++)
                            Expanded(
                                child: _cell(
                                    context, shiftDay(monday, i), palette)),
                        ]);
                      },
                    )),
              ),
            ]);
          }),
          SizedBox(height: upper == null ? 14 : 6),
          Wrap(
              spacing: 6,
              runSpacing: 4,
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('每天预约次数', style: captionStyle(context)),
                for (int i = 0; i <= 4; i++)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(3),
                            color: palette[i])),
                    const SizedBox(width: 3),
                    Text(i == 4 ? '4+' : '$i', style: captionStyle(context)),
                  ]),
              ]),
        ]),
      ),
      second: CalendarDetails(
          history: data, date: _selected, onSelect: _goTo, wholePeriod: true),
    );
  }

  Widget _cell(BuildContext context, DateTime day, List<Color> palette) {
    if (day.isBefore(data.start) || day.isAfter(data.today)) {
      return const SizedBox.shrink();
    }
    final count = data.days[day]?.length ?? 0;
    final colors = Theme.of(context).colorScheme;
    final selected = _selected == day;
    final color = palette[count.clamp(0, 4)];
    void select() => setState(() => _selected = day);
    return Semantics(
      label: '${dateOf(day)}，$count 次预约',
      selected: selected,
      button: true,
      onTap: select,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: select,
        child: Container(
          margin: const EdgeInsets.all(1.5),
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(7),
            border: selected
                ? Border.all(color: colors.onSurface, width: 1.8)
                : null,
          ),
          child: Center(
              child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('${day.day}',
                      style: figureStyle.copyWith(
                          fontWeight:
                              selected ? FontWeight.w800 : FontWeight.w500,
                          fontSize: 12,
                          color: count == 0
                              ? colors.onSurfaceVariant
                              : color.computeLuminance() > .18
                                  ? Colors.black
                                  : Colors.white)))),
        ),
      ),
    );
  }
}
