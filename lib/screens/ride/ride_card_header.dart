import 'package:flutter/material.dart';

import '../../widgets/display_division.dart';
import '../../widgets/lakeside.dart';
import '../../widgets/shuttle_control.dart';
import '../reservation/timetable.dart'
    show
        origin200Label,
        pickupHintForRoute,
        shortStop,
        splitRouteStops,
        xinyanyuanPickupMinutes;
import 'shuttle_art.dart';

List<String> stopsFor(String route) {
  final stops = splitRouteStops(route);
  return stops.isEmpty ? ['班车'] : stops;
}

/// A small line of ticket information. The illustration can give up its
/// entire column for large type or a short landscape window.
class RideCardHeader extends StatelessWidget {
  const RideCardHeader({
    super.key,
    required this.codeType,
    required this.time,
    required this.route,
    required this.expanded,
    required this.compact,
  });
  final String codeType;
  final String time;
  final String route;
  final bool expanded;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    final stops = stopsFor(route);
    final pickupHint = pickupHintForRoute(route);
    final accent = codeType == '临时码' ? colors.secondary : colors.primary;
    final scale = MediaQuery.textScalerOf(context);
    final inset = compact
        ? 16.0
        : expanded
            ? 26.0
            : 22.0;
    return Padding(
        padding: EdgeInsets.fromLTRB(
            inset, compact ? 12 : 21, inset, compact ? 10 : 18),
        child: LayoutBuilder(builder: (context, box) {
          final generous = box.maxWidth >= 360 && !compact;
          // Give the origin label room before allocating space for the artwork.
          final clockWidth = pickupHint == null
              ? (generous ? 179.0 : 158.0)
              : (generous ? 202.0 : 182.0);
          final room = box.maxWidth - scale.scale(clockWidth);
          final art = !compact && room >= 106;
          final status = Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(
                switch (codeType) {
                  '乘车码' => Icons.confirmation_number_outlined,
                  '临时码' => Icons.schedule_rounded,
                  '未同步' => Icons.sync_problem_rounded,
                  _ => Icons.event_available_outlined
                },
                size: 17,
                color: accent),
            const SizedBox(width: 6),
            Text(codeType,
                style: theme.textTheme.labelLarge?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w600,
                    letterSpacing: .4)),
          ]);
          final clock = Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(time,
                    style: theme.textTheme.headlineLarge?.copyWith(
                        fontSize: compact
                            ? 32
                            : generous
                                ? 43
                                : 38,
                        letterSpacing: -1.15,
                        height: 1.08,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()])),
                const SizedBox(width: 7),
                if (pickupHint != null)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(origin200Label,
                        style: theme.textTheme.labelMedium?.copyWith(
                            color: colors.onPrimaryContainer,
                            fontWeight: FontWeight.w600)),
                  )
                else
                  Text('发车',
                      style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontWeight: FontWeight.w500))
              ]);
          return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (art || expanded && !compact || scale.scale(16) > 22)
                  Row(children: [
                    Expanded(
                        child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FittedBox(fit: BoxFit.scaleDown, child: status),
                        const SizedBox(height: 7),
                        FittedBox(fit: BoxFit.scaleDown, child: clock),
                      ],
                    )),
                    if (art)
                      SizedBox(
                          width: room.clamp(106.0, 198.0),
                          child: Lakeside(paper: colors.surface)),
                  ])
                else
                  Row(children: [
                    Expanded(
                        flex: pickupHint == null ? 3 : 4,
                        child: FittedBox(
                            alignment: Alignment.centerLeft,
                            fit: BoxFit.scaleDown,
                            child: clock)),
                    const SizedBox(width: 8),
                    Flexible(
                        flex: 2,
                        child: Align(
                            alignment: Alignment.centerRight,
                            child: FittedBox(
                                fit: BoxFit.scaleDown, child: status))),
                  ]),
                SizedBox(
                    height: compact
                        ? 10
                        : expanded
                            ? 22
                            : 16),
                Semantics(
                    label: route,
                    hint: pickupHint,
                    excludeSemantics: true,
                    child: _Journey(
                      stops: stops,
                      laterPickup: pickupHint != null,
                      vertical: expanded && !compact ||
                          scale.scale(17) * 10 + 40 > box.maxWidth,
                      compact: compact,
                      large: generous,
                    )),
              ]);
        }));
  }
}

class _Journey extends StatelessWidget {
  const _Journey(
      {required this.stops,
      required this.laterPickup,
      required this.vertical,
      required this.compact,
      required this.large});
  final List<String> stops;
  final bool vertical, compact, large, laterPickup;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    final station = theme.textTheme.titleMedium?.copyWith(
        height: 1.28,
        letterSpacing: -.2,
        fontWeight: FontWeight.w600,
        fontSize: compact
            ? 16
            : large
                ? 22
                : 18);
    if (stops.length == 1) return Text(stops.first, style: station);
    // Keep the pickup estimate on the existing stop line. The ticket time
    // and the boarding window always refer to the actual departure.
    final viaStops = stops.sublist(1, stops.length - 1).map((stop) =>
        laterPickup && shortStop(stop) == '新燕园'
            ? '新燕园（始发后约 $xinyanyuanPickupMinutes 分钟）'
            : stop);
    final via = viaStops.isNotEmpty
        ? Text('经 ${viaStops.join(' · ')}',
            textAlign: vertical ? TextAlign.start : TextAlign.center,
            style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: laterPickup ? FontWeight.w500 : FontWeight.w400,
                height: 1.42,
                color: colors.onSurfaceVariant))
        : null;
    if (vertical) {
      return IntrinsicHeight(
          child: Row(children: [
        Padding(
            padding: EdgeInsets.symmetric(vertical: compact ? 5 : 8),
            child: Column(children: [
              Icon(Icons.radio_button_unchecked_rounded,
                  color: colors.primary, size: 12),
              Expanded(
                  child: VerticalDivider(
                      width: 2,
                      thickness: 1.5,
                      color: colors.primary.withValues(alpha: .5))),
              Icon(Icons.circle, color: colors.primary, size: 12)
            ])),
        const SizedBox(width: 12),
        Expanded(
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              Text(stops.first, style: station),
              if (via != null)
                Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: via)
              else
                SizedBox(height: compact ? 8 : 22),
              Text(stops.last, style: station),
            ]))
      ]));
    }
    return LayoutBuilder(builder: (context, bounds) {
      Widget endpoint(String value) => ConstrainedBox(
          constraints: BoxConstraints(maxWidth: bounds.maxWidth * .415),
          child: FittedBox(
              fit: BoxFit.scaleDown, child: Text(value, style: station)));
      return Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          endpoint(stops.first),
          Expanded(
              child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: CustomPaint(
                      painter: _Direction(colors.primary),
                      size: const Size(double.infinity, 18)))),
          endpoint(stops.last),
        ]),
        if (via != null)
          Padding(padding: const EdgeInsets.only(top: 6), child: via),
      ]);
    });
  }
}

class _Direction extends CustomPainter {
  const _Direction(this.ink);
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    if (w < 10) return;
    final y = size.height / 2;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 1.6;
    canvas.drawLine(Offset(1, y), Offset(w - 2, y),
        pen..color = ink.withValues(alpha: .46));
    canvas.drawPath(
        Path()
          ..moveTo(w - 7, y - 5)
          ..lineTo(w - 1, y)
          ..lineTo(w - 7, y + 5),
        pen..color = ink);
    if (w >= 40) {
      canvas.drawCircle(Offset(3, y), 2.6, pen..style = PaintingStyle.fill);
    }
  }

  @override
  bool shouldRepaint(_Direction oldDelegate) => oldDelegate.ink != ink;
}

class RideNotice extends StatelessWidget {
  const RideNotice({
    super.key,
    this.direction,
    this.loading = false,
    this.loadingLabel = '正在同步班车',
    this.failed = false,
    this.onRetryLogin,
    this.onRefresh,
    this.onOpenSchedule,
    this.sceneTop,
  });

  final String? direction;
  final bool loading;
  final String loadingLabel;
  final bool failed;
  final VoidCallback? onRetryLogin;
  final VoidCallback? onRefresh;
  final VoidCallback? onOpenSchedule;
  final double? sceneTop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final fold = activeDivision(context);
    final message = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (loading) ...[
          const SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(strokeWidth: 2.25)),
          const SizedBox(height: 12),
          Semantics(
              liveRegion: true,
              child: Text(loadingLabel, textAlign: TextAlign.center)),
        ] else ...[
          Text(
              failed
                  ? '暂时无法加载班车'
                  : direction == null
                      ? '当前时段暂无班车'
                      : '暂无开往$direction的班车',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall),
          const SizedBox(height: 10),
          Text(failed ? '请检查网络连接，或刷新登录状态。' : '发车前后 30 分钟内，可在这里查看乘车码。',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: muted, height: 1.55),
              textAlign: TextAlign.center),
          if ((failed ? onRefresh : onOpenSchedule) != null)
            Padding(
              padding: const EdgeInsets.only(top: 22),
              child: SizedBox(
                  width: 180,
                  child: PrimaryAction(
                    label: failed ? '重新加载' : '查看班次',
                    busy: false,
                    onPressed: failed ? onRefresh! : onOpenSchedule!,
                  )),
            ),
        ],
        if (onRetryLogin != null)
          TextButton(onPressed: onRetryLogin, child: const Text('刷新登录状态')),
      ],
    );
    return LayoutBuilder(builder: (context, bounds) {
      final viewport = ShuttleViewport.of(context);
      Widget pane(Widget child) => LayoutBuilder(builder: (context, size) {
            return SingleChildScrollView(
              primary: false,
              physics: const AlwaysScrollableScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: size.maxHeight),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(child: child),
                ),
              ),
            );
          });
      if (fold != null && fold.width > fold.height) {
        final y = sceneTop ?? viewport.center.dy - bounds.maxHeight / 2;
        final above = (fold.top - y).clamp(0.0, bounds.maxHeight);
        final below = (fold.bottom - y).clamp(above, bounds.maxHeight);
        return Column(children: [
          SizedBox(height: above, child: pane(const ShuttleArt(width: 350))),
          SizedBox(height: below - above),
          Expanded(child: pane(message)),
        ]);
      }
      if (bounds.maxWidth >= 600 || fold != null) {
        final x = viewport.center.dx - bounds.maxWidth / 2;
        final left = fold == null
            ? bounds.maxWidth / 2
            : (fold.left - x).clamp(0.0, bounds.maxWidth);
        final right =
            fold == null ? left : (fold.right - x).clamp(left, bounds.maxWidth);
        return Row(children: [
          SizedBox(width: left, child: pane(const ShuttleArt(width: 360))),
          SizedBox(width: right - left),
          Expanded(child: pane(message)),
        ]);
      }
      return pane(Column(mainAxisSize: MainAxisSize.min, children: [
        const ShuttleArt(width: 286),
        const SizedBox(height: 24),
        message,
      ]));
    });
  }
}
