import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../../models/ride_info.dart';
import 'history_data.dart';
import 'history_layout.dart';
import 'yearly_summary/summary_violation_pie_chart.dart';

class CheckedInReservedPieChart extends StatelessWidget {
  CheckedInReservedPieChart({super.key, required List<RideInfo> rides})
      : history = RideHistory(rides);
  const CheckedInReservedPieChart.fromHistory(this.history, {super.key});
  final RideHistory history;

  @override
  Widget build(BuildContext context) {
    if (history.classified == 0) {
      return const EmptyReport('暂无可统计的预约', detail: '仅统计有签到结果的班次。');
    }
    return HistorySpread(
      fraction: .44,
      first: ReportPaper(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ReportHeading('违约率饼图', detail: '${history.classified} 次预约'),
        const SizedBox(height: 18),
        SummaryViolationPieChart(
            totalRides: history.classified, violationCount: history.missed),
      ])),
      second: _RollingTrend(points: history.trend),
    );
  }
}

class _RollingTrend extends StatefulWidget {
  const _RollingTrend({required this.points});
  final List<DayRate> points;
  @override
  State<_RollingTrend> createState() => _RollingTrendState();
}

class _RollingTrendState extends State<_RollingTrend> {
  int? _selected;

  @override
  void didUpdateWidget(_RollingTrend oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.points != widget.points && _selected != null) {
      final date = oldWidget.points[_selected!].date;
      final match = widget.points.indexWhere((point) => point.date == date);
      _selected = match < 0 ? null : match;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final data = widget.points;
    final index = _selected ?? data.length - 1;
    final point = data[index];
    final days = calendarDistance(data.first.date, data.last.date);
    final top =
        (data.map((p) => p.rate).reduce(math.max) * 5).ceil().clamp(1, 5) * 20;
    void select(int i) {
      if (i >= 0 && i < data.length && i != index) {
        setState(() => _selected = i);
      }
    }

    String describe(DayRate rate) =>
        '${dateOf(rate.date)}，${percentage(rate.missed, rate.total)}';
    final back = index > 0 ? () => select(index - 1) : null;
    final forward = index + 1 < data.length ? () => select(index + 1) : null;
    return ReportPaper(
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const ReportHeading('30 天滚动违约率'),
      const SizedBox(height: 12),
      Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          children: [
            Text(percentage(point.missed, point.total),
                style: numberStyle(context, size: 30)),
            Text('${point.total} 次预约中违约 ${point.missed} 次',
                style: captionStyle(context)),
          ]),
      const SizedBox(height: 22),
      if (data.length > 1)
        Semantics(
            label: '30 天滚动违约率',
            value: describe(point),
            excludeSemantics: true,
            increasedValue: forward == null ? null : describe(data[index + 1]),
            decreasedValue: back == null ? null : describe(data[index - 1]),
            onIncrease: forward,
            onDecrease: back,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                  height: 178,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final value in [top, top ~/ 2, 0])
                        Text('$value%',
                            style: captionStyle(context).merge(figureStyle))
                    ],
                  )),
              const SizedBox(width: 12),
              Expanded(child: LayoutBuilder(builder: (context, constraints) {
                void locate(Offset p) {
                  final target = p.dx / constraints.maxWidth * days;
                  int near = 0;
                  for (int i = 1; i < data.length; i++) {
                    if ((calendarDistance(data.first.date, data[i].date) -
                                target)
                            .abs() <
                        (calendarDistance(data.first.date, data[near].date) -
                                target)
                            .abs()) {
                      near = i;
                    }
                  }
                  select(near);
                }

                return Column(children: [
                  const SizedBox(height: 9),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (event) => locate(event.localPosition),
                    onLongPressStart: (event) => locate(event.localPosition),
                    onLongPressMoveUpdate: (event) =>
                        locate(event.localPosition),
                    child: CustomPaint(
                        size: Size(constraints.maxWidth, 160),
                        painter: _TrendPainter(data, index, top, colors.primary,
                            colors.outlineVariant, colors.surface)),
                  ),
                  const SizedBox(height: 9),
                  Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (final d in [data.first.date, data.last.date])
                          Flexible(
                              child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text('${d.year}/${d.month}/${d.day}',
                                      style: captionStyle(context)
                                          .merge(figureStyle)))),
                      ]),
                ]);
              })),
            ])),
      const SizedBox(height: 8),
      Row(children: [
        IconButton(
            tooltip: '上一个日期',
            onPressed: back,
            icon: const Icon(Icons.chevron_left_rounded)),
        Expanded(
            child: Text(dateOf(point.date),
                style: Theme.of(context).textTheme.titleSmall,
                textAlign: TextAlign.center)),
        IconButton(
            tooltip: '下一个日期',
            onPressed: forward,
            icon: const Icon(Icons.chevron_right_rounded)),
      ]),
      const Divider(height: 1),
      const SizedBox(height: 12),
      Text('每个点统计当天及之前 29 天内的预约，只计入所选时间范围。', style: captionStyle(context)),
    ]));
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(this.points, this.selected, this.top, this.color, this.rule,
      this.canvasColor);
  final List<DayRate> points;
  final int selected, top;
  final Color color, rule, canvasColor;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = rule
      ..strokeWidth = .7;
    for (final y in [0.0, size.height / 2, size.height]) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final span = calendarDistance(points.first.date, points.last.date);
    final coords = [
      for (final point in points)
        Offset(
            size.width * calendarDistance(points.first.date, point.date) / span,
            size.height * (1 - point.rate * 100 / top)),
    ];
    final stroke = Paint()
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    final shade = Paint()
      ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: .19),
            color.withValues(alpha: .015)
          ]).createShader(Offset.zero & size);
    final dot = Paint()..color = color;
    // Avoid interpolating a trend across gaps longer than the rolling window.
    int start = 0;
    for (int end = 1; end <= coords.length; end++) {
      if (end != coords.length &&
          calendarDistance(points[end - 1].date, points[end].date) < 30) {
        continue;
      }
      final segment = coords.sublist(start, end);
      if (segment.length > 1) {
        final path = Path()..addPolygon(segment, false);
        canvas.drawPath(path, stroke);
        path
          ..lineTo(segment.last.dx, size.height)
          ..lineTo(segment.first.dx, size.height)
          ..close();
        canvas.drawPath(path, shade);
      }
      if (segment.length < 15) {
        for (final point in segment) {
          canvas.drawCircle(point, 2.6, dot);
        }
      }
      start = end;
    }
    final chosen = coords[selected];
    canvas.drawLine(
        Offset(chosen.dx, 0),
        Offset(chosen.dx, size.height),
        Paint()
          ..color = color.withValues(alpha: .4)
          ..strokeWidth = 1);
    canvas.drawCircle(chosen, 6, Paint()..color = canvasColor);
    canvas.drawCircle(chosen, 4.5, dot);
  }

  @override
  bool shouldRepaint(_TrendPainter old) =>
      old.points != points ||
      old.selected != selected ||
      old.color != color ||
      old.rule != rule ||
      old.canvasColor != canvasColor ||
      old.top != top;
}
