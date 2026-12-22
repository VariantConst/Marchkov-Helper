import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../widgets/display_division.dart';
import '../reservation/timetable.dart' show origin200Label, pickupHintForRoute;
import 'ride_card_header.dart';
import 'ride_button.dart';
import 'shuttle_art.dart';

class RideCard extends StatelessWidget {
  static const portraitWidth = 454.0;
  static const splitWidth = 490.0;
  static const horizontalMargin = 8.0;

  final Map<String, dynamic> cardState;
  final ValueListenable<DateTime>? clock;
  final bool isGoingToYanyuan;
  final VoidCallback onMakeReservation;
  final VoidCallback onCancelReservation;
  final bool isToggleLoading;
  final bool lockActions;
  final VoidCallback? onRetry;
  final double? sceneTop;

  const RideCard({
    super.key,
    required this.cardState,
    this.clock,
    required this.isGoingToYanyuan,
    required this.onMakeReservation,
    required this.onCancelReservation,
    required this.isToggleLoading,
    this.lockActions = false,
    this.onRetry,
    this.sceneTop,
  });

  @override
  Widget build(BuildContext context) {
    final target = isGoingToYanyuan ? '燕园' : '昌平';
    if (cardState['errorMessage'] == '这会去$target没有班车可坐😅') {
      return RideNotice(direction: target);
    }
    final String kind = cardState['codeType'] ?? '';
    if (kind.isEmpty) {
      return RideNotice(
        loading: cardState['errorMessage'] == '',
        failed: cardState['errorMessage'] != '',
      );
    }
    final String time = cardState['departureTime'];
    final String route = cardState['routeName'];
    final String? data = cardState['qrCode'];
    final loading = cardState['loading'] == true;
    final booked = kind == '乘车码';
    final codeReady =
        (booked || kind == '临时码') && data != null && data.isNotEmpty;
    final String? date = cardState['date'];
    final departure = date == null ? null : DateTime.tryParse('$date $time');
    final now = clock?.value ?? DateTime.now();
    final beforeDeparture = departure?.isAfter(now) ??
        time.compareTo(DateFormat('HH:mm').format(now)) > 0;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final canBook = kind == '待预约' && beforeDeparture;
    final canCancel = booked &&
        codeReady &&
        beforeDeparture &&
        cardState['canCancel'] != false;
    final Widget? action;
    if (canBook || canCancel) {
      action = RideButton(
        isReservation: booked,
        isToggleLoading: isToggleLoading,
        locked: lockActions,
        onPressed: booked ? onCancelReservation : onMakeReservation,
      );
    } else if (!loading && !codeReady && onRetry != null) {
      action = OutlinedButton.icon(
        onPressed: isToggleLoading || lockActions ? null : onRetry,
        icon: isToggleLoading
            ? const SizedBox.square(
                dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.refresh_rounded),
        label: const Text('同步班次'),
      );
    } else {
      action = null;
    }

    Widget body(double side, bool compact) {
      if (codeReady) {
        return _BoardingCode(
            data: data,
            kind: kind,
            side: side,
            onTap: () => _openCode(context, data));
      }
      if (loading) {
        final label = kind == '核对中' ? '正在核对预约' : '正在获取$kind';
        return SizedBox.square(
          dimension: side,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            const SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
            const SizedBox(height: 14),
            Text(label,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: colors.onSurfaceVariant)),
          ]),
        );
      }
      return Padding(
          padding:
              EdgeInsets.symmetric(horizontal: 16, vertical: compact ? 8 : 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (canBook)
              ShuttleArt(width: compact ? 170 : 220)
            else
              Icon(Icons.sync_problem_rounded,
                  color: colors.onSurfaceVariant, size: 34),
            SizedBox(height: compact ? 6 : 14),
            Text(
                canBook
                    ? (isToggleLoading ? '正在预约班车' : '预约后可查看乘车码')
                    : kind == '未同步'
                        ? cardState['errorMessage'] ?? '暂时无法同步预约状态'
                        : kind == '待预约'
                            ? '已到发车时间，请刷新班次'
                            : '暂时无法显示乘车码',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: colors.onSurfaceVariant)),
          ]));
    }

    Widget info(bool expanded, bool compact) => RideCardHeader(
          codeType: kind == '待预约' && !beforeDeparture ? '待同步' : kind,
          route: route,
          time: time,
          expanded: expanded,
          compact: compact,
        );

    Widget footer(bool compact) {
      if (!codeReady) {
        if (action == null) return const SizedBox(height: 12);
        return Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
            child: Center(child: action));
      }
      return Padding(
          padding: EdgeInsets.fromLTRB(compact ? 14 : 20, compact ? 3 : 9,
              compact ? 14 : 20, compact ? 8 : 14),
          child: LayoutBuilder(builder: (context, box) {
            final stacked = action != null &&
                box.maxWidth < MediaQuery.textScalerOf(context).scale(205) + 36;
            final caption = Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.qr_code_scanner_rounded,
                  size: 17, color: colors.onSurfaceVariant),
              const SizedBox(width: 7),
              Flexible(
                  child: Text('上车时请出示',
                      style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontWeight: FontWeight.w500)))
            ]);
            if (action == null) return Center(child: caption);
            if (stacked) {
              return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [caption, const SizedBox(height: 6), action]);
            }
            return Row(children: [
              Expanded(child: caption),
              const SizedBox(width: 6),
              action
            ]);
          }));
    }

    Widget details(bool expanded, bool compact) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              info(expanded, compact),
              if (codeReady) const Divider(indent: 20, endIndent: 20),
              footer(compact)
            ]);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: horizontalMargin),
      child: LayoutBuilder(builder: (context, bounds) {
        final fold = activeDivision(context);
        final tabletop = fold != null && fold.width > fold.height;
        final book = fold != null && !tabletop;
        final wide = !tabletop &&
            (book ||
                bounds.maxWidth >= splitWidth &&
                    (bounds.maxWidth >= 740 ||
                        bounds.maxWidth > bounds.maxHeight * .96));
        final viewport = ShuttleViewport.of(context);
        final w = math.min(portraitWidth, bounds.maxWidth);
        final h = bounds.maxHeight;
        final scale = MediaQuery.textScalerOf(context);
        final canvas = theme.scaffoldBackgroundColor;
        final dark = theme.brightness == Brightness.dark;
        Widget ticket(Widget child) => Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: dark
                      ? null
                      : [
                          BoxShadow(
                              color: colors.onSurface.withValues(alpha: .045),
                              offset: const Offset(0, 5),
                              blurRadius: 17)
                        ]),
              child: child,
            );
        final seam = _Seam(
            canvasColor: canvas, rule: colors.outlineVariant, vertical: wide);

        Widget panel(Widget child) => Center(
            child: SingleChildScrollView(
                primary: false,
                physics: const AlwaysScrollableScrollPhysics(),
                child: child));

        double sideFor(double width, double height, {double cap = 284}) {
          final space = math.min(width, height);
          // The quiet zone is painted outside the symbol. Leave at least four
          // modules per edge even when a second row of departures is visible.
          final available = math.min(space - 32, space / 1.14 - 2);
          return available
              .clamp(math.min(200.0, math.max(1.0, width - 32)), cap)
              .floorToDouble();
        }

        if (tabletop) {
          final y = sceneTop ?? viewport.center.dy - h / 2;
          final above = (fold.top - y).clamp(0.0, h);
          final below = (fold.bottom - y).clamp(above, h);
          final gap = below - above;
          final top = math.min(above, 344.0);
          final side = sideFor(w - 36, top - 42, cap: 264);
          final lower = h - below;
          final compact = lower < 236;
          // A continuous sheet follows the crease. The space after the
          // itinerary stays outside the pass instead of stretching the stock.
          return Align(
              alignment: Alignment.topCenter,
              child: Padding(
                  padding: EdgeInsets.only(top: above - top),
                  child: SizedBox(
                      width: w,
                      child: ticket(Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                                height: top, child: panel(body(side, true))),
                            SizedBox(height: gap, child: Center(child: seam)),
                            Flexible(
                                child: SingleChildScrollView(
                                    primary: false,
                                    physics:
                                        const AlwaysScrollableScrollPhysics(),
                                    child: details(false, compact))),
                          ])))));
        }

        if (wide) {
          final split = book
              ? (fold.center.dx - viewport.center.dx + bounds.maxWidth / 2)
                  .clamp(1.0, bounds.maxWidth - 1)
              : (bounds.maxWidth * .50);
          final gutter = book ? math.max(0.0, fold.width / 2 - 8) : 0.0;
          final height = math.min(h, 392.0);
          final compact = height < 330;
          final side =
              sideFor(bounds.maxWidth - split - gutter - 22, height - 24);
          return Center(
              child: SizedBox(
                  height: height,
                  child: ticket(Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                            width: math.max(0, split - 8),
                            child: Padding(
                                padding: EdgeInsets.only(right: gutter),
                                child: panel(details(true, compact)))),
                        seam,
                        Expanded(
                            child: Padding(
                                padding: EdgeInsets.only(left: gutter),
                                child: panel(body(side, compact)))),
                      ]))));
        }

        final compact = h < 528 || w < 312;
        final codeFirst = (codeReady || loading) &&
            (h < 435 ||
                scale.scale(16) > 21 ||
                (stopsFor(route).length > 2 && h < 490));
        final inset = compact ? 6.0 : 12.0;
        final reserve = compact ? 192.0 : 250.0;
        final side = sideFor(
            w - (compact ? 28 : 42), codeFirst ? h - 2 * inset : h - reserve,
            cap: w > 395 ? 300 : 270);
        final scan = Padding(
            padding: EdgeInsets.symmetric(vertical: inset),
            child: Center(child: body(side, compact)));
        return SingleChildScrollView(
            primary: false,
            physics: const AlwaysScrollableScrollPhysics(),
            child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: h),
                child: Center(
                    child: Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: SizedBox(
                            width: w,
                            child: ticket(Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (codeFirst) ...[
                                    scan,
                                    seam,
                                    details(false, compact)
                                  ] else ...[
                                    info(false, compact),
                                    seam,
                                    scan,
                                    footer(compact)
                                  ],
                                ])))))));
      }),
    );
  }

  Future<void> _openCode(BuildContext context, String qrCode) async {
    final watch = clock;
    final opened = watch?.value;
    final preferences = await SharedPreferences.getInstance();
    final enabled = preferences.getBool('safariStyleEnabled') ?? false;
    if (!context.mounted) return;
    if (enabled) {
      final page = SafariStyleQRCodePage(
        qrCode: qrCode,
        routeName: cardState['routeName'],
        departureTime: cardState['departureTime'],
        departureDate: cardState['date'],
      );
      final DateTime? from = cardState['validFrom'];
      final DateTime? until = cardState['validUntil'];
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => watch == null
              ? page
              : ValueListenableBuilder<DateTime>(
                  valueListenable: watch,
                  child: page,
                  builder: (context, now, pass) {
                    if (DateUtils.isSameDay(opened, now) &&
                        (from == null || now.isAfter(from)) &&
                        (until == null || now.isBefore(until))) {
                      return pass!;
                    }
                    // The expanded route can outlive the ticket behind it.
                    return Scaffold(
                      appBar: AppBar(),
                      body: const Center(child: Text('乘车时段已更新，请返回查看')),
                    );
                  },
                ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('请先在“设置 → 乘车设置”中开启仿官方页面'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }
}

class _BoardingCode extends StatelessWidget {
  const _BoardingCode(
      {required this.data,
      required this.kind,
      required this.side,
      required this.onTap});

  final String data;
  final String kind;
  final double side;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final quiet = math.max(16.0, (side * .07).ceilToDouble());
    return GestureDetector(
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: EdgeInsets.all(quiet),
          child: QrImageView(
            data: data,
            version: 13,
            size: side.floorToDouble(),
            padding: EdgeInsets.zero,
            backgroundColor: Colors.white,
            eyeStyle: const QrEyeStyle(
                color: Colors.black, eyeShape: QrEyeShape.square),
            dataModuleStyle: const QrDataModuleStyle(
                color: Colors.black, dataModuleShape: QrDataModuleShape.square),
            errorCorrectionLevel: QrErrorCorrectLevel.M,
            semanticsLabel: kind,
            errorStateBuilder: (context, error) => const Center(
                child: Text('乘车码加载失败，请刷新班次',
                    style: TextStyle(color: Colors.black))),
          ),
        ),
      ),
    );
  }
}

class _Seam extends StatelessWidget {
  const _Seam(
      {required this.canvasColor, required this.rule, required this.vertical});
  final Color canvasColor, rule;
  final bool vertical;
  @override
  Widget build(BuildContext context) => SizedBox(
      width: vertical ? 16 : double.infinity,
      height: vertical ? double.infinity : 16,
      child: CustomPaint(painter: _Perforation(canvasColor, rule, vertical)));
}

class _Perforation extends CustomPainter {
  const _Perforation(this.canvasColor, this.rule, this.vertical);
  final Color canvasColor, rule;
  final bool vertical;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    final length = vertical ? size.height : size.width;
    if (vertical) {
      canvas.translate(16, 0);
      canvas.rotate(math.pi / 2);
    }
    final paint = Paint()..color = canvasColor;
    canvas.drawCircle(const Offset(0, 8), 8, paint);
    canvas.drawCircle(Offset(length, 8), 8, paint);
    paint
      ..color = rule
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.round;
    final count = ((length - 36) / 9).floor();
    final start = (length - count * 9 + 5) / 2;
    for (var i = 0; i < count; i++) {
      final x = start + i * 9;
      canvas.drawLine(Offset(x, 8), Offset(x + 4, 8), paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Perforation old) =>
      old.canvasColor != canvasColor ||
      old.rule != rule ||
      old.vertical != vertical;
}

class SafariStyleQRCodePage extends StatelessWidget {
  final String qrCode;
  final String routeName;
  final String departureTime;
  final String? departureDate;

  const SafariStyleQRCodePage({
    super.key,
    required this.qrCode,
    required this.routeName,
    required this.departureTime,
    this.departureDate,
  });

  @override
  Widget build(BuildContext context) {
    final pekingRed = Color.fromRGBO(140, 0, 0, 1.0);

    final formattedDate =
        departureDate ?? DateFormat('yyyy-MM-dd').format(DateTime.now());

    // 组合完整的预约时段
    final fullDepartureTime = '$formattedDate $departureTime';

    return Scaffold(
      backgroundColor: Colors.grey[100], // 更淡的灰色背景
      body: SafeArea(
        child: LayoutBuilder(builder: (context, bounds) {
          final wide =
              bounds.maxWidth >= 600 && bounds.maxWidth > bounds.maxHeight;
          final details = Column(mainAxisSize: MainAxisSize.min, children: [
            Text(
              '预约签到',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: pekingRed,
              ),
            ),
            Divider(color: pekingRed),
            Text(
              '【$routeName】',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, color: Colors.black),
            ),
            Text(
              '预约时段：$fullDepartureTime',
              style: TextStyle(fontSize: 16, color: Colors.black),
            ),
          ]);
          final code = Container(
            width: 250,
            height: 250,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(15),
            ),
            child: QrImageView(
              data: qrCode,
              version: QrVersions.auto,
              size: 250.0,
              backgroundColor: Colors.white,
            ),
          );
          final close = SizedBox(
            width: 100, // 增加按钮宽度
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: ElevatedButton.styleFrom(
                backgroundColor: pekingRed,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4),
                ),
                padding: EdgeInsets.symmetric(vertical: 8), // 增加垂直内边距
              ),
              child: Text(
                '关 闭',
                style: TextStyle(
                  fontWeight: FontWeight.bold, // 加粗字体
                  fontSize: 14, // 稍微增加字体大小
                ),
              ),
            ),
          );
          // Keep the estimate separate from the original reservation time,
          // below the code on a phone and in the details pane on a fold.
          final hint = pickupHintForRoute(routeName);
          final footer = hint == null
              ? close
              : Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('$origin200Label · $hint',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: Colors.black87, fontSize: 14, height: 1.45)),
                  const SizedBox(height: 12),
                  close,
                ]);
          final fold = activeDivision(context);
          if (fold != null && fold.width > fold.height) {
            return TabletopTicket(
              code: code,
              details: details,
              action: footer,
              gap: fold.height,
            );
          }
          // A long route at accessibility sizes can be taller than the
          // viewport. Keep the QR in view without reducing its scan area.
          final codeFirst = hint != null &&
              (bounds.maxHeight < 640 ||
                  MediaQuery.textScalerOf(context).scale(16) > 21);
          return Column(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: wide
                      ? Row(children: [
                          Expanded(
                            child: Center(
                              child: SingleChildScrollView(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    details,
                                    const SizedBox(height: 20),
                                    footer,
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (fold != null) SizedBox(width: fold.width + 64),
                          Expanded(
                            child: Center(
                                child: FittedBox(
                                    fit: BoxFit.scaleDown, child: code)),
                          ),
                        ])
                      : Center(
                          child: SingleChildScrollView(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  codeFirst ? code : details,
                                  const SizedBox(height: 16),
                                  codeFirst ? details : code,
                                  const SizedBox(height: 16),
                                  footer,
                                ]),
                          ),
                        ),
                ),
              ),
              if (bounds.maxHeight >= 540) _buildSafariBottomBar(context),
            ],
          );
        }),
      ),
    );
  }

  Widget _buildSafariBottomBar(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: const Color.fromARGB(255, 239, 239, 239),
        border: Border(
          top: BorderSide(
            color: Colors.grey[400]!, // 灰色边框
            width: 0.5, // 边框宽度
          ),
        ),
      ),
      child: Column(
        children: [
          Container(
            margin: EdgeInsets.symmetric(horizontal: 28, vertical: 12),
            width: double.infinity,
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha((0.1 * 255).toInt()),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                Icon(Icons.extension, size: 18, color: Colors.grey[600]),
                SizedBox(width: 12),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      style: TextStyle(color: Colors.black87, fontSize: 18),
                      children: [
                        WidgetSpan(
                          child: Padding(
                            padding: EdgeInsets.only(right: 4),
                            child: Icon(Icons.lock,
                                size: 18, color: Colors.grey[600]),
                          ),
                        ),
                        TextSpan(text: 'wproc.pku.edu.cn'),
                      ],
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                Icon(Icons.refresh, size: 22, color: Colors.black),
              ],
            ),
          ),
          SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              Icon(Icons.arrow_back_ios, color: Colors.blue),
              Icon(Icons.arrow_forward_ios, color: Colors.blue),
              Icon(Icons.share, color: Colors.blue),
              Icon(Icons.book, color: Colors.blue),
              Icon(Icons.web_stories, color: Colors.blue),
            ],
          ),
        ],
      ),
    );
  }
}

/// On a horizontal fold the upper pane is for scanning, the lower for controls.
class TabletopTicket extends StatelessWidget {
  const TabletopTicket({
    super.key,
    required this.code,
    required this.details,
    required this.action,
    required this.gap,
  });

  final Widget code;
  final Widget details;
  final Widget action;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Expanded(
          child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: code))),
      SizedBox(height: gap + 32),
      Expanded(
          child: Center(
              child: SingleChildScrollView(
        primary: false,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          details,
          const SizedBox(height: 8),
          action,
        ]),
      ))),
    ]);
  }
}
