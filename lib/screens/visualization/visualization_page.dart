import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/ride_info.dart';
import '../../providers/ride_history_provider.dart';
import '../../providers/visualization_settings_provider.dart';
import '../../widgets/display_division.dart';
import '../../widgets/side_bar.dart';
import 'check_in_time_histogram.dart';
import 'checked_in_reserved_pie_chart.dart';
import 'departure_time_bar_chart.dart';
import 'history_data.dart';
import 'history_layout.dart';
import 'ride_calendar_card.dart';
import 'ride_heatmap.dart';
import 'yearly_summary/annual_summary_card.dart';

class VisualizationSettingsPage extends StatefulWidget {
  const VisualizationSettingsPage({super.key});
  @override
  State<VisualizationSettingsPage> createState() =>
      _VisualizationSettingsPageState();
}

enum _Report {
  annual('年度总结', '年度'),
  calendar('预约日历', '日历'),
  map('热力图', '热力图'),
  missed('违约统计', '违约'),
  departure('出发时间', '出发'),
  checkIn('签到时间', '签到');

  const _Report(this.label, this.shortLabel);
  final String label;
  final String shortLabel;
}

class _VisualizationSettingsPageState extends State<VisualizationSettingsPage> {
  bool _opening = true;
  List<RideInfo>? _source;
  late RideHistory _history;
  late RideHistory _sheet;
  TimeRange? _range;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await context.read<RideHistoryProvider>().loadRideHistory();
      if (mounted) setState(() => _opening = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<RideHistoryProvider>();
    final settings = context.watch<VisualizationSettingsProvider>();
    final now = DateTime.now();
    final year = summaryYear(now);
    final source = provider.rides;
    final range = settings.selectedTimeRange;

    // A fold emits several viewport changes. Normalize immutable records once
    // per snapshot, while allowing a new date or updated record to invalidate it.
    if (!listEquals(_source, source) || _history.today != dayOnly(now)) {
      _source = List.of(source);
      _history = RideHistory(source, now: now);
      _range = null;
    }
    if (_range != range) {
      _sheet = _history.filtered(range);
      _range = range;
    }

    return ShuttleSubpage(
        child: Scaffold(
      body: SafeArea(
        child: _ReportBrowser(
          key: ValueKey(year),
          history: _history,
          sheet: _sheet,
          year: year,
          range: range,
          onRangeChanged: settings.setTimeRange,
          loading: _opening || provider.isLoading,
          failed: provider.error != null,
          retry: provider.loadRideHistory,
          fold: activeDivision(context)?.translate(
              -MediaQuery.paddingOf(context).left,
              -MediaQuery.paddingOf(context).top),
        ),
      ),
    ));
  }
}

class _ReportBrowser extends StatefulWidget {
  const _ReportBrowser({
    super.key,
    required this.history,
    required this.sheet,
    required this.year,
    required this.range,
    required this.onRangeChanged,
    required this.fold,
    required this.retry,
    required this.loading,
    required this.failed,
  });
  final RideHistory history;
  final RideHistory sheet;
  final int? year;
  final TimeRange range;
  final ValueChanged<TimeRange> onRangeChanged;
  final Rect? fold;
  final VoidCallback retry;
  final bool loading;
  final bool failed;

  @override
  State<_ReportBrowser> createState() => _ReportBrowserState();
}

class _ReportBrowserState extends State<_ReportBrowser>
    with SingleTickerProviderStateMixin {
  late final List<_Report> _reports = [
    for (final report in _Report.values)
      if (report != _Report.annual || widget.year != null) report,
  ];
  late final TabController _tabs =
      TabController(length: _reports.length, vsync: this);
  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final fold = widget.fold;
    final wideBend = fold != null && fold.height > fold.width;
    final scale = MediaQuery.textScalerOf(context);
    final side = VerticalBarRegion.of(context) != null;
    final titleHeight =
        (scale.scale(21) + 18).clamp(54.0, 84.0) + (side ? 10 : 0);
    final tabHeight = (scale.scale(15) * 1.36 + 14).clamp(44.0, 80.0);
    return Column(children: [
      SizedBox(
          height: titleHeight,
          child: Padding(
            padding: EdgeInsets.only(
                left: side ? 20 : 12, right: 8, top: side ? 10 : 0),
            child: Row(children: [
              if (!side) ...[
                IconButton.filled(
                  tooltip: '返回',
                  style: IconButton.styleFrom(
                      backgroundColor: colors.surface,
                      foregroundColor: colors.onSurface,
                      minimumSize: const Size.square(40)),
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(CupertinoIcons.chevron_back, size: 21),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                  child: Align(
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('预约历史',
                              style: side
                                  ? theme.textTheme.headlineSmall
                                  : theme.textTheme.titleLarge)))),
              const SizedBox(width: 8),
              AnimatedBuilder(
                  animation: _tabs,
                  builder: (context, _) {
                    if (_reports[_tabs.index] == _Report.annual) {
                      return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 114),
                              child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text('${widget.year} 年',
                                      style: theme.textTheme.labelLarge
                                          ?.copyWith(
                                              color:
                                                  colors.onSurfaceVariant)))));
                    }
                    return _RangePicker(
                        range: widget.range, onSelect: widget.onRangeChanged);
                  }),
            ]),
          )),
      SizedBox(
          height: tabHeight,
          child: wideBend
              ? Row(children: [
                  SizedBox(width: fold.left, child: _tabGroup(0, 3)),
                  SizedBox(width: fold.width),
                  Expanded(child: _tabGroup(3, _reports.length)),
                ])
              : _tabsBar(context)),
      const Divider(height: 1),
      Expanded(
        child: HistoryFold(
          rect: fold?.translate(0, -titleHeight - tabHeight - 1),
          child: widget.loading
              ? const ReportPlaceholder(
                  child: CircularProgressIndicator.adaptive())
              : widget.failed
                  ? EmptyReport('预约历史加载失败',
                      detail: '请检查网络连接后重试',
                      icon: Icons.cloud_off_rounded,
                      action: FilledButton.tonal(
                          onPressed: widget.retry, child: const Text('重新加载')))
                  : TabBarView(controller: _tabs, children: [
                      for (final report in _reports)
                        KeyedSubtree(
                          key: ValueKey((
                            report,
                            report == _Report.annual
                                ? TimeRange.all
                                : widget.range
                          )),
                          child: switch (report) {
                            _Report.annual => AnnualSummaryCard.fromHistory(
                                history: widget.history,
                                year: widget.year!,
                                onCalendar: () => _tabs.animateTo(1)),
                            _Report.calendar =>
                              RideCalendarCard.fromHistory(widget.sheet),
                            _Report.map =>
                              RideHeatmap.fromHistory(widget.sheet),
                            _Report.missed =>
                              CheckedInReservedPieChart.fromHistory(
                                  widget.sheet),
                            _Report.departure =>
                              DepartureTimeBarChart.fromHistory(widget.sheet),
                            _Report.checkIn =>
                              CheckInTimeHistogram.fromHistory(widget.sheet),
                          },
                        ),
                    ]),
        ),
      ),
    ]);
  }

  Widget _tabsBar(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return LayoutBuilder(builder: (context, constraints) {
      final textSize = MediaQuery.textScalerOf(context).scale(15);
      final available = (constraints.maxWidth - 12) / _reports.length;
      final short = available < textSize * 4 + 14;
      final scroll = available < textSize * 3 + 6;
      return TabBar(
        controller: _tabs,
        isScrollable: scroll,
        tabAlignment: scroll ? TabAlignment.start : TabAlignment.fill,
        labelPadding: EdgeInsets.symmetric(horizontal: scroll ? 12 : 2),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        labelColor: colors.primary,
        unselectedLabelColor: colors.onSurfaceVariant,
        labelStyle:
            theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        unselectedLabelStyle:
            theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w500),
        dividerHeight: 0,
        indicatorSize: TabBarIndicatorSize.label,
        indicator: UnderlineTabIndicator(
            borderRadius: BorderRadius.circular(2),
            borderSide: BorderSide(color: colors.primary, width: 3)),
        tabs: [
          for (final report in _reports)
            Tab(
              key: ValueKey(report.label),
              height: constraints.maxHeight - 4,
              child: Text(short ? report.shortLabel : report.label,
                  semanticsLabel: report.label, maxLines: 1),
            ),
        ],
      );
    });
  }

  // A single sliding strip can place a tab directly in the fold. Split it
  // into two synchronized groups only while the division is active.
  Widget _tabGroup(int from, int to) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return AnimatedBuilder(
        animation: _tabs,
        builder: (context, _) => Row(children: [
              for (int i = from; i < to; i++)
                Expanded(
                    child: Semantics(
                  selected: _tabs.index == i,
                  button: true,
                  child: InkWell(
                    onTap: () => _tabs.animateTo(i),
                    child: Stack(
                        alignment: Alignment.center,
                        fit: StackFit.expand,
                        children: [
                          Center(
                              child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(_reports[i].label,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                              fontWeight: _tabs.index == i
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                              color: _tabs.index == i
                                                  ? colors.primary
                                                  : colors.onSurfaceVariant)))),
                          if (_tabs.index == i)
                            Align(
                                alignment: Alignment.bottomCenter,
                                child: Container(
                                    width: 48,
                                    height: 3,
                                    decoration: BoxDecoration(
                                        color: colors.primary,
                                        borderRadius:
                                            BorderRadius.circular(2)))),
                        ]),
                  ),
                )),
            ]));
  }
}

class _RangePicker extends StatelessWidget {
  const _RangePicker({required this.range, required this.onSelect});
  final TimeRange range;
  final ValueChanged<TimeRange> onSelect;
  static const _labels = {
    TimeRange.threeMonths: ('过去3个月', '3个月'),
    TimeRange.sixMonths: ('过去半年', '半年'),
    TimeRange.oneYear: ('过去一年', '一年'),
    TimeRange.all: ('全部时间', '全部'),
  };
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopupMenuButton<TimeRange>(
      tooltip: '时间范围',
      initialValue: range,
      onSelected: onSelect,
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      itemBuilder: (_) => [
        for (final option in TimeRange.values)
          PopupMenuItem(
              value: option,
              child: Row(children: [
                Expanded(child: Text(_labels[option]!.$1)),
                const SizedBox(width: 12),
                if (option == range)
                  Icon(Icons.check_rounded,
                      size: 20, color: theme.colorScheme.primary),
              ])),
      ],
      child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(children: [
            ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 78),
                child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(_labels[range]!.$2,
                        style: theme.textTheme.labelLarge
                            ?.copyWith(color: theme.colorScheme.primary)))),
            const SizedBox(width: 5),
            Icon(Icons.keyboard_arrow_down_rounded,
                size: 18, color: theme.colorScheme.primary),
          ])),
    );
  }
}
