import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../history_layout.dart';
import 'annual_data.dart';

class SummaryMonthlyBarChart extends StatefulWidget {
  const SummaryMonthlyBarChart(
      {required this.report, this.printed = false, super.key});
  final AnnualData report;
  final bool printed;
  @override
  State<SummaryMonthlyBarChart> createState() => _SummaryMonthlyBarChartState();
}

class _SummaryMonthlyBarChartState extends State<SummaryMonthlyBarChart> {
  int? _month;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final busiest = widget.report.busiest;
    final month = _month ?? busiest;
    final counts = widget.report.months;
    final max = math.max(1, counts[busiest]);
    final tie = counts.where((n) => n == max).length > 1;
    final opacity = MediaQuery.highContrastOf(context) ? .70 : .35;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ReportHeading('每月预约',
          detail: counts[month] == max
              ? '${month + 1} 月${tie ? '并列' : ''}最多，${counts[month]} 次'
              : '${month + 1} 月  ·  ${counts[month]} 次'),
      const SizedBox(height: 14),
      SizedBox(
          height: 132,
          child: Row(children: [
            for (int index = 0; index < 12; index++)
              Expanded(
                  child: Semantics(
                label: '${index + 1}月，${counts[index]}次',
                selected: month == index,
                button: true,
                excludeSemantics: true,
                onTap: () => setState(() => _month = index),
                child: InkWell(
                  onTap: widget.printed
                      ? null
                      : () => setState(() => _month = index),
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (counts[index] > 0)
                          SizedBox(
                              height: 24,
                              child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text('${counts[index]}',
                                      style: figureStyle.copyWith(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: month == index
                                              ? colors.primary
                                              : colors.onSurfaceVariant)))),
                        const SizedBox(height: 4),
                        FractionallySizedBox(
                            widthFactor: .57,
                            child: Container(
                              height: counts[index] > 0
                                  ? math.max(4.0, 76 * counts[index] / max)
                                  : 2,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(4),
                                color: counts[index] == 0
                                    ? colors.outlineVariant
                                    : colors.primary.withValues(
                                        alpha: index == month ? 1 : opacity),
                              ),
                            )),
                        const SizedBox(height: 6),
                        SizedBox(
                            height: 20,
                            child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text('${index + 1}',
                                    style: captionStyle(context).copyWith(
                                        color: month == index
                                            ? colors.primary
                                            : colors.onSurfaceVariant)))),
                      ]),
                ),
              )),
          ])),
    ]);
  }
}
