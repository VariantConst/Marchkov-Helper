import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'history_data.dart';
import 'history_layout.dart';

class TimeBucket {
  TimeBucket(this.label, this.tick, this.counts);
  final String label;
  final String? tick;
  final List<int> counts;
  int get total => counts.fold(0, (sum, n) => sum + n);
}

class DistributionChart extends StatefulWidget {
  const DistributionChart({
    super.key,
    required this.title,
    required this.unit,
    required this.buckets,
    required this.categories,
    required this.colors,
    required this.explanation,
    this.showSingleCategory = false,
  });
  final String title;
  final String unit;
  final List<TimeBucket> buckets;
  final List<String> categories;
  final List<Color> colors;
  final String explanation;
  final bool showSingleCategory;
  @override
  State<DistributionChart> createState() => _DistributionChartState();
}

class _DistributionChartState extends State<DistributionChart>
    with AutomaticKeepAliveClientMixin {
  int? _selection;

  @override
  bool get wantKeepAlive => true;

  @override
  void didUpdateWidget(DistributionChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.buckets.length != widget.buckets.length ||
        oldWidget.buckets.first.label != widget.buckets.first.label) {
      _selection = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final buckets = widget.buckets;
    final totals = List.filled(widget.categories.length, 0);
    int peak = 0;
    for (var i = 0; i < buckets.length; i++) {
      if (buckets[i].total > buckets[peak].total) peak = i;
      for (int j = 0; j < totals.length; j++) {
        totals[j] += buckets[i].counts[j];
      }
    }
    final total = totals.fold<int>(0, (sum, value) => sum + value);
    final index = _selection ?? peak;
    final selected = buckets[index];
    void select(int value) {
      if (value >= 0 && value < buckets.length && value != index) {
        setState(() => _selection = value);
      }
    }

    String describe(TimeBucket bucket) => [
          bucket.label,
          if (bucket.total == 0) '0 次',
          for (int i = 0; i < widget.categories.length; i++)
            if (bucket.counts[i] > 0)
              '${widget.categories[i]} ${bucket.counts[i]} 次',
        ].join('，');
    final previous = index == 0 ? null : () => select(index - 1);
    final next = index == buckets.length - 1 ? null : () => select(index + 1);
    final maximum = buckets[peak].total;
    final step = maximum > 100
        ? 20
        : maximum > 20
            ? 10
            : 2;
    final ymax = maximum == 1 ? 1 : (maximum / step).ceil() * step;
    final upper = HistoryFold.upperPane(context);
    final highContrast = MediaQuery.highContrastOf(context);
    final chartHeight =
        upper == null ? 166.0 : (upper - 172).clamp(95.0, 150.0);
    final present = [
      for (int j = 0; j < totals.length; j++)
        if (selected.counts[j] > 0) j
    ];
    final prefix = widget.showSingleCategory && present.length == 1
        ? '${widget.categories[present.single]} '
        : '';
    return HistorySpread(
      fraction: .54,
      gap: 14,
      first: ReportPaper(
          padding: EdgeInsets.symmetric(
              horizontal: 18, vertical: upper == null ? 18 : 10),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ReportHeading(widget.title, detail: widget.unit),
            SizedBox(height: upper == null ? 18 : 10),
            Semantics(
              label: '${widget.title}，${widget.unit}',
              value: describe(selected),
              increasedValue:
                  next == null ? null : describe(buckets[index + 1]),
              decreasedValue:
                  previous == null ? null : describe(buckets[index - 1]),
              onIncrease: next,
              onDecrease: previous,
              excludeSemantics: true,
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                    height: chartHeight + 18,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final n in [ymax, if (ymax > 1) ymax ~/ 2, 0])
                          Text(n == ymax ? '$n 次' : '$n',
                              style: captionStyle(context).merge(figureStyle))
                      ],
                    )),
                const SizedBox(width: 8),
                Expanded(child: LayoutBuilder(builder: (context, bounds) {
                  final step = bounds.maxWidth / buckets.length;
                  final fontSize = MediaQuery.textScalerOf(context).scale(12);
                  final minGap = fontSize * 2 + 4;
                  final labels = <int>[];
                  for (int i = 0; i < buckets.length; i++) {
                    if (buckets[i].tick == null) continue;
                    if (labels.isEmpty || (i - labels.last) * step >= minGap) {
                      labels.add(i);
                    }
                  }
                  void locate(Offset p) => select((p.dx / step).floor());
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (event) => locate(event.localPosition),
                    onLongPressStart: (event) => locate(event.localPosition),
                    onLongPressMoveUpdate: (event) =>
                        locate(event.localPosition),
                    child: Column(children: [
                      const SizedBox(height: 9),
                      SizedBox(
                          height: chartHeight,
                          child: Stack(fit: StackFit.expand, children: [
                            Column(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  for (int i = 0; i < (ymax > 1 ? 3 : 2); i++)
                                    const Divider(height: 1),
                                ]),
                            Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (int i = 0; i < buckets.length; i++)
                                    Expanded(
                                        child: Center(
                                            child: SizedBox(
                                      width: math.min(21, step * .73),
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                            color: i == index
                                                ? colors.onSurface
                                                    .withValues(alpha: .07)
                                                : null,
                                            borderRadius:
                                                BorderRadius.circular(4)),
                                        child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.end,
                                            children: [
                                              for (int j = 0;
                                                  j < totals.length;
                                                  j++)
                                                if (buckets[i].counts[j] > 0)
                                                  Container(
                                                    height: (chartHeight - 1) *
                                                        buckets[i].counts[j] /
                                                        ymax,
                                                    decoration: BoxDecoration(
                                                        color: widget.colors[j]
                                                            .withValues(
                                                                alpha: i ==
                                                                        index
                                                                    ? 1
                                                                    : highContrast
                                                                        ? .81
                                                                        : .61),
                                                        borderRadius: j ==
                                                                buckets[i]
                                                                    .counts
                                                                    .lastIndexWhere(
                                                                        (n) =>
                                                                            n >
                                                                            0)
                                                            ? const BorderRadius
                                                                .vertical(
                                                                top: Radius
                                                                    .circular(
                                                                        3))
                                                            : null),
                                                  ),
                                              if (i == index &&
                                                  buckets[i].total == 0)
                                                Container(
                                                    height: 2,
                                                    color: colors.primary),
                                            ]),
                                      ),
                                    ))),
                                ]),
                          ])),
                      const SizedBox(height: 6),
                      SizedBox(
                          height: fontSize * 1.5,
                          child: Stack(children: [
                            for (final i in labels)
                              Positioned(
                                  left: (step * (i + .5) - minGap / 2)
                                      .clamp(0,
                                          math.max(0, bounds.maxWidth - minGap))
                                      .toDouble(),
                                  width: minGap,
                                  child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(buckets[i].tick!,
                                          style: captionStyle(context)
                                              .merge(figureStyle)))),
                          ])),
                    ]),
                  );
                })),
              ]),
            ),
            SizedBox(height: upper == null ? 15 : 9),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              children: [
                for (int i = 0; i < totals.length; i++)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    DecoratedBox(
                        decoration: BoxDecoration(
                            color: widget.colors[i],
                            borderRadius: BorderRadius.circular(3)),
                        child: const SizedBox.square(dimension: 10)),
                    const SizedBox(width: 5),
                    Flexible(
                        child: Text(widget.categories[i],
                            style: captionStyle(context))),
                  ])
              ],
            ),
          ])),
      second: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ReportPaper(
            padding: const EdgeInsets.fromLTRB(18, 13, 18, 17),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Expanded(
                        child: Text(index == peak ? '最高频时段' : '所选时段',
                            style: captionStyle(context))),
                    IconButton(
                        tooltip: '前一组',
                        onPressed: previous,
                        icon: const Icon(Icons.chevron_left_rounded)),
                    IconButton(
                        tooltip: '后一组',
                        onPressed: next,
                        icon: const Icon(Icons.chevron_right_rounded)),
                  ]),
                  Semantics(
                    liveRegion: true,
                    child: Text(selected.label,
                        style:
                            theme.textTheme.headlineSmall?.merge(figureStyle)),
                  ),
                  const SizedBox(height: 6),
                  Text(
                      '$prefix${selected.total} 次   ·   占 ${percentage(selected.total, total)}',
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(color: colors.onSurfaceVariant)),
                  if (present.length > 1) ...[
                    const SizedBox(height: 14),
                    const Divider(height: 1),
                    for (final j in present)
                      ReportRow(widget.categories[j], '${selected.counts[j]} 次',
                          color: widget.colors[j]),
                  ],
                ])),
        const SizedBox(height: 20),
        ReportHeading('全部时段', detail: '共 $total 次'),
        const SizedBox(height: 12),
        ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Row(children: [
              for (int i = 0; i < totals.length; i++)
                if (totals[i] > 0)
                  Expanded(
                      flex: totals[i],
                      child: Container(height: 8, color: widget.colors[i])),
            ])),
        for (int j = 0; j < totals.length; j++)
          ReportRow(widget.categories[j], '${totals[j]} 次',
              color: widget.colors[j]),
        const Divider(height: 1),
        const SizedBox(height: 12),
        Text(widget.explanation, style: captionStyle(context)),
      ]),
    );
  }
}
