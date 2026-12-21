import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../../models/ride_info.dart';
import '../../../services/version_service.dart';
import '../history_data.dart';
import '../history_layout.dart';
import 'annual_data.dart';
import 'campus_panorama.dart';
import 'summary_monthly_bar_chart.dart';
import 'summary_violation_pie_chart.dart';

export 'annual_data.dart' show summaryYear;

class AnnualSummaryCard extends StatefulWidget {
  AnnualSummaryCard({super.key, required List<RideInfo> rides})
      : history = RideHistory(rides),
        year = summaryYear(DateTime.now()),
        onCalendar = null;
  const AnnualSummaryCard.fromHistory(
      {super.key, required this.history, required this.year, this.onCalendar});
  final RideHistory history;
  final int? year;
  final VoidCallback? onCalendar;

  @override
  State<AnnualSummaryCard> createState() => _AnnualSummaryCardState();
}

class _AnnualSummaryCardState extends State<AnnualSummaryCard>
    with AutomaticKeepAliveClientMixin {
  final _poster = GlobalKey();
  final _shareButton = GlobalKey();
  final _memoryAnchor = GlobalKey();
  bool _saving = false;
  Trip? _memory;

  @override
  bool get wantKeepAlive => true;

  @override
  void didUpdateWidget(AnnualSummaryCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_memory != null) {
      final id = _memory!.ride.id;
      _memory = widget.history.trips
          .where((trip) =>
              trip.departure.year == widget.year && trip.ride.id == id)
          .firstOrNull;
    }
  }

  void _pickMemory(AnnualData report) {
    final items = report.trips;
    var index = math.Random().nextInt(items.length);
    if (items[index].ride.id == _memory?.ride.id) {
      index = (index + 1) % items.length;
    }
    setState(() => _memory = items[index]);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final anchor = _memoryAnchor.currentContext;
      if (anchor == null) return;
      Scrollable.ensureVisible(anchor,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          curve: Curves.easeOutCubic,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 220));
    });
  }

  Future<void> _share(AnnualData report) async {
    if (_saving || report.trips.isEmpty) return;
    final button =
        _shareButton.currentContext?.findRenderObject() as RenderBox?;
    final origin =
        button == null ? null : button.localToGlobal(Offset.zero) & button.size;
    setState(() => _saving = true);
    try {
      // Paint the same compact poster in every posture. Waiting for the frame
      // also avoids arbitrary sleeps and incomplete charts in the PNG.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || ModalRoute.of(context)?.isCurrent == false) return;
      final boundary =
          _poster.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 2.5);
      late final File file;
      try {
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        if (bytes == null) throw StateError('无法生成图片');
        final dir = await getTemporaryDirectory();
        file = File('${dir.path}/marchkov-${report.year}.png');
        await file.writeAsBytes(bytes.buffer.asUint8List());
      } finally {
        image.dispose();
      }
      if (!mounted || ModalRoute.of(context)?.isCurrent == false) return;
      await Share.shareXFiles([XFile(file.path)],
          sharePositionOrigin: origin,
          text: report.shareText,
          subject: '我的${report.year}年班车总结');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('暂时无法分享年度总结，请稍后重试')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final year = widget.year;
    if (year == null) return const SizedBox.shrink();
    final report = AnnualData(widget.history, year);
    if (report.trips.isEmpty) {
      return EmptyReport('$year 年暂无乘车数据',
          showPanorama: true,
          icon: Icons.auto_stories_outlined,
          action: widget.onCalendar == null
              ? null
              : TextButton(
                  onPressed: widget.onCalendar, child: const Text('查看预约日历')));
    }
    final theme = Theme.of(context);
    final tabletop = HistoryFold.upperPane(context) != null;
    return Stack(fit: StackFit.expand, children: [
      HistorySpread(
        first:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _Cover(report, horizontal: tabletop),
          if (!tabletop) ...[
            const SizedBox(height: 14),
            _Season(report),
          ],
        ]),
        second:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (tabletop) ...[
            _Season(report),
            const SizedBox(height: 14),
          ],
          _Statistics(report, key: const ValueKey('annual-data')),
        ]),
        gap: 14,
        after:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // A random memory is local to this screen and omitted from exports.
          if (_memory != null)
            Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: DayItinerary(
                    key: _memoryAnchor,
                    date: _memory!.date,
                    trips: [_memory!])),
          if (_memory == null || report.trips.length > 1)
            TextButton.icon(
                onPressed: () => _pickMemory(report),
                icon: const Icon(Icons.shuffle_rounded, size: 18),
                label: Text(_memory == null ? '随机回顾一次预约' : '再看一次预约')),
          const SizedBox(height: 8),
          FilledButton.icon(
              key: _shareButton,
              onPressed: _saving ? null : () => _share(report),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
              icon: const Icon(Icons.ios_share_rounded, size: 18),
              label: const Text('分享我的年度总结')),
        ]),
      ),
      if (_saving) ...[
        ExcludeSemantics(
            child: SingleChildScrollView(
          primary: false,
          child: Center(
              child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: RepaintBoundary(
                key: _poster,
                child: ColoredBox(
                  color: theme.scaffoldBackgroundColor,
                  child: MediaQuery.withNoTextScaling(
                      child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _Cover(report),
                          const SizedBox(height: 12),
                          _Season(report),
                          const SizedBox(height: 12),
                          _Statistics(report, printed: true),
                          const SizedBox(height: 18),
                          Row(children: [
                            Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  Text('Marchkov Helper',
                                      style: theme.textTheme.titleMedium),
                                  Text('扫码下载出行助手',
                                      style: captionStyle(context)),
                                ])),
                            QrImageView(
                                data: Platform.isAndroid
                                    ? VersionService.releases
                                    : VersionService.website,
                                size: 92,
                                padding: const EdgeInsets.all(8),
                                backgroundColor: Colors.white),
                          ]),
                        ]),
                  )),
                )),
          )),
        )),
        ColoredBox(
            color: theme.scaffoldBackgroundColor,
            child: const ReportPlaceholder(
                child: CircularProgressIndicator.adaptive())),
      ],
    ]);
  }
}

class _Cover extends StatelessWidget {
  const _Cover(this.report, {this.horizontal = false});
  final AnnualData report;
  final bool horizontal;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final headline = Padding(
        padding: EdgeInsets.fromLTRB(20, 20, horizontal ? 4 : 20, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${report.year} 年班车手记',
              style: theme.textTheme.titleSmall?.copyWith(
                  color: colors.primary,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          FittedBox(
              alignment: Alignment.centerLeft,
              fit: BoxFit.scaleDown,
              child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text('${report.trips.length}',
                        style: numberStyle(context, size: 57)),
                    const SizedBox(width: 9),
                    Text('次预约', style: theme.textTheme.titleMedium),
                  ])),
          const SizedBox(height: 4),
          Text('${report.days.length} 天有预约，分布在 ${report.activeMonths} 个月',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: colors.onSurfaceVariant)),
        ]));
    return ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: ColoredBox(
          color: CampusPanorama.paper(colors),
          child: horizontal
              ? Stack(alignment: Alignment.bottomLeft, children: [
                  const CampusPanorama(wide: true),
                  Padding(
                      padding: const EdgeInsets.only(bottom: 96),
                      child: FractionallySizedBox(
                          widthFactor: .36, child: headline)),
                ])
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                      headline,
                      const CampusPanorama(),
                    ]),
        ));
  }
}

class _Season extends StatelessWidget {
  const _Season(this.report);
  final AnnualData report;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ReportPaper(
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('年度关键词', style: captionStyle(context)),
      const SizedBox(height: 5),
      Text(report.keyword.$1,
          style: theme.textTheme.headlineSmall
              ?.copyWith(color: theme.colorScheme.primary)),
      const SizedBox(height: 6),
      Text(report.keyword.$2, style: theme.textTheme.bodyMedium),
    ]));
  }
}

class _Statistics extends StatelessWidget {
  const _Statistics(this.report, {super.key, this.printed = false});
  final AnnualData report;
  final bool printed;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final favourite = report.favourite!;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ReportPaper(
          child: SummaryMonthlyBarChart(report: report, printed: printed)),
      const SizedBox(height: 14),
      ReportPaper(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ReportHeading('常约班次', detail: '${favourite.value} 次'),
        const SizedBox(height: 10),
        Text(favourite.key.time, style: numberStyle(context, size: 30)),
        const SizedBox(height: 5),
        Text(favourite.key.route.replaceAll('→', '  →  '),
            style: theme.textTheme.bodyMedium),
        if (report.morning != null || report.evening != null) ...[
          const SizedBox(height: 12),
          const Divider(height: 1),
          if (report.morning != null)
            ReportRow(
                '上午常约', '${report.morning!.key} · ${report.morning!.value} 次'),
          if (report.evening != null)
            ReportRow(
                '傍晚常约', '${report.evening!.key} · ${report.evening!.value} 次'),
        ],
      ])),
      if (report.checked + report.missed > 0) ...[
        const SizedBox(height: 14),
        ReportPaper(
            child: SummaryViolationPieChart(
                totalRides: report.checked + report.missed,
                violationCount: report.missed,
                compact: true)),
      ],
    ]);
  }
}
