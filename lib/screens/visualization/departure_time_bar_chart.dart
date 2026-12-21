import 'package:flutter/material.dart';

import '../../models/ride_info.dart';
import 'distribution_chart.dart';
import 'history_data.dart';
import 'history_layout.dart';

class DepartureTimeBarChart extends StatelessWidget {
  DepartureTimeBarChart({super.key, required List<RideInfo> rides})
      : history = RideHistory(rides);
  const DepartureTimeBarChart.fromHistory(this.history, {super.key});
  final RideHistory history;

  @override
  Widget build(BuildContext context) {
    if (history.trips.isEmpty) return const EmptyReport('所选时段没有预约');
    final colors = Theme.of(context).colorScheme;
    final data = DepartureCounts(history);
    final hasOther = data.totals[Direction.other.index] > 0;
    return DistributionChart(
      title: '发车时段分布',
      unit: '按小时统计',
      showSingleCategory: true,
      categories: ['去燕园', '去昌平', if (hasOther) '其他线路'],
      colors: [
        colors.primary,
        colors.secondary,
        if (hasOther) colors.onSurfaceVariant
      ],
      buckets: [
        for (int hour = data.firstHour; hour < 24; hour++)
          TimeBucket('${digits(hour)}:00 – ${digits(hour)}:59',
              hour % 3 == 0 ? digits(hour) : null, data.hours[hour]),
      ],
      explanation: '按预约班次的计划发车时间统计，包含未签到的预约。'
          '${hasOther ? '非燕园与新燕园之间的班次计入其他线路。' : ''}',
    );
  }
}
