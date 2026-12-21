import 'package:flutter/material.dart';
import 'display_division.dart';

/// The division is in window coordinates. Translate through the *actual*
/// content frame, which is asymmetric on Duo and with a Material rail.
class CalendarLayout extends StatelessWidget {
  const CalendarLayout({
    super.key,
    required this.controls,
    required this.schedule,
    this.expandedDetails,
  });

  final Widget controls;
  final Widget schedule;
  final Widget? expandedDetails;

  @override
  Widget build(BuildContext context) {
    final viewport = ShuttleViewport.of(context);
    final padding = MediaQuery.paddingOf(context);
    final region = activeDivision(context)
        ?.shift(-viewport.topLeft - Offset(padding.left, padding.top));
    return SafeArea(
        bottom: false,
        child: LayoutBuilder(builder: (context, bounds) {
          final width = bounds.maxWidth;
          final height = bounds.maxHeight;
          final fold = region?.intersect(Offset.zero & bounds.biggest);
          final tabletop = fold != null &&
              !fold.isEmpty &&
              fold.width > fold.height &&
              fold.top > 120 &&
              height - fold.bottom > 120;
          final book = fold != null &&
              !fold.isEmpty &&
              fold.width <= fold.height &&
              fold.left > 220 &&
              width - fold.right > 220;
          final wide = book || (width >= 680 && !tabletop);
          final first = wide
              ? book
                  ? fold.left
                  : (width * .45).clamp(300.0, 460.0)
              : tabletop
                  ? fold.top
                  : height * .58;
          return Flex(
            direction: wide ? Axis.horizontal : Axis.vertical,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ConstrainedBox(
                constraints: wide
                    ? BoxConstraints.tightFor(width: first)
                    : tabletop
                        ? BoxConstraints.tightFor(height: first)
                        : BoxConstraints(maxHeight: first),
                child: SingleChildScrollView(
                  primary: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      controls,
                      if ((wide || tabletop) && expandedDetails != null)
                        expandedDetails!,
                    ],
                  ),
                ),
              ),
              if (book || tabletop)
                SizedBox(width: fold.width, height: fold.height)
              else if (wide)
                const VerticalDivider(width: 1),
              Expanded(key: const ValueKey('schedule'), child: schedule),
            ],
          );
        }));
  }
}
