import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../history_data.dart';
import '../history_layout.dart';

class SummaryViolationPieChart extends StatefulWidget {
  const SummaryViolationPieChart({
    super.key,
    required this.totalRides,
    required this.violationCount,
    this.compact = false,
  });
  final int totalRides;
  final int violationCount;
  final bool compact;

  @override
  State<SummaryViolationPieChart> createState() =>
      _SummaryViolationPieChartState();
}

class _SummaryViolationPieChartState extends State<SummaryViolationPieChart> {
  late int _selected = widget.compact ? 0 : 1;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = [theme.colorScheme.secondary, theme.colorScheme.error];
    const labels = ['已签到', '已违约'];
    final counts = [
      widget.totalRides - widget.violationCount,
      widget.violationCount
    ];
    final selected = _selected;
    final rate = percentage(counts[selected], widget.totalRides);
    final tabletop = HistoryFold.upperPane(context) != null;
    final radius = widget.compact
        ? 57.0
        : tabletop
            ? 75.0
            : 92.0;
    void choose(int index) {
      if (index == 0 || index == 1) {
        setState(() => _selected = index);
      }
    }

    final ring = SizedBox.square(
        dimension: radius * 2,
        child: Stack(alignment: Alignment.center, children: [
          if (widget.totalRides > 0)
            Positioned.fill(
                child: PieChart(PieChartData(
              startDegreeOffset: -90,
              centerSpaceRadius: radius * .7,
              sectionsSpace: 1.8,
              pieTouchData: PieTouchData(
                enabled: true,
                touchCallback: (event, response) {
                  if (event is FlTapUpEvent) {
                    choose(response?.touchedSection?.touchedSectionIndex ?? -1);
                  }
                },
              ),
              sections: [
                for (int i = 0; i < 2; i++)
                  PieChartSectionData(
                      color: colors[i],
                      value: counts[i].toDouble(),
                      showTitle: false,
                      radius: radius *
                          (widget.compact || i == selected ? .28 : .22))
              ],
            ))),
          IgnorePointer(
              child: SizedBox(
                  width: radius * 1.18,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(rate,
                          style: numberStyle(context,
                              size: widget.compact ? 21 : 33)),
                      const SizedBox(height: 3),
                      Text(selected == 1 ? '违约率' : '签到率',
                          style: captionStyle(context)),
                    ]),
                  ))),
        ]));
    final details = Column(children: [
      for (int i = 0; i < 2; i++) ...[
        if (i == 1) const Divider(height: 1),
        ReportRow(labels[i], '${counts[i]} 次',
            color: colors[i], selected: selected == i, onTap: () => choose(i)),
      ],
    ]);
    return LayoutBuilder(builder: (context, bounds) {
      if ((widget.compact && bounds.maxWidth >= 270) ||
          (!widget.compact && bounds.maxWidth >= 438)) {
        return Row(children: [
          ring,
          const SizedBox(width: 18),
          Expanded(child: details)
        ]);
      }
      return Column(children: [ring, const SizedBox(height: 15), details]);
    });
  }
}
