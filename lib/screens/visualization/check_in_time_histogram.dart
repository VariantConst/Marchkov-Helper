import 'package:flutter/material.dart';
import '../../models/ride_info.dart';
import 'distribution_chart.dart';
import 'history_data.dart';
import 'history_layout.dart';

class CheckInTimeHistogram extends StatelessWidget {
  CheckInTimeHistogram({super.key, required List<RideInfo> rides})
      : history = RideHistory(rides);
  const CheckInTimeHistogram.fromHistory(this.history, {super.key});
  final RideHistory history;

  @override
  Widget build(BuildContext context) {
    final counts = SignCounts(history);
    if (counts.total == 0) {
      return const EmptyReport('暂无签到时间记录',
          icon: Icons.schedule_rounded, detail: '仅统计包含签到时间的已签到班次。');
    }
    final colors = Theme.of(context).colorScheme;
    return DistributionChart(
      title: '签到与发车时间差',
      unit: '按分钟统计',
      categories: const ['提前签到', '相差不足 1 分钟', '发车后签到'],
      colors: [colors.secondary, colors.onSurfaceVariant, colors.primary],
      buckets: [
        for (int delta = -10; delta <= 10; delta++)
          TimeBucket(SignCounts.label(delta),
              delta % 5 == 0 ? '${delta > 0 ? '+' : ''}$delta' : null, [
            delta < 0 ? counts.minutes[delta + 10] : 0,
            delta == 0 ? counts.near : 0,
            delta > 0 ? counts.minutes[delta + 10] : 0,
          ]),
      ],
      explanation: '仅统计含签到时间的班次，按整分钟分组。两端包含时间差达到或超过 10 分钟的记录。',
    );
  }
}
