import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Layout events and Flutter viewport updates can arrive a frame apart.
/// A stale (rotated or closed) view must never dictate the next layout.
Rect? _region(Size size, List<double>? values, int start) {
  if (values == null ||
      (values.length != 10 && values.length != 6) ||
      values.length < start + 4 ||
      !values.every((n) => n.isFinite) ||
      (size.width - values[0]).abs() > 1 ||
      (size.height - values[1]).abs() > 1) {
    return null;
  }
  final rect = Rect.fromLTRB(values[start], values[start + 1],
          values[start + 2], values[start + 3])
      .intersect(Offset.zero & size);
  return rect.isEmpty ? null : rect;
}

Rect? divisionForSize(Size size, List<double>? values) {
  final rect = _region(size, values, 2);
  if (rect == null) return null;
  return rect.width > rect.height
      ? Rect.fromLTRB(0, rect.top, size.width, rect.bottom)
      : Rect.fromLTRB(rect.left, 0, rect.right, size.height);
}

Rect? barForSize(Size size, List<double>? values) => _region(size, values, 6);

Rect? activeDivision(BuildContext context) {
  for (final feature in MediaQuery.displayFeaturesOf(context)) {
    if ((feature.type == ui.DisplayFeatureType.fold &&
            feature.state == ui.DisplayFeatureState.postureHalfOpened) ||
        feature.type == ui.DisplayFeatureType.hinge) {
      return feature.bounds;
    }
  }
  return null;
}

/// Full scene coordinates of our content after navigation chrome and
/// horizontal insets. The page still owns its top/bottom SafeArea.
class ShuttleViewport extends InheritedWidget {
  const ShuttleViewport(
      {super.key, required this.bounds, required super.child});
  final Rect bounds;

  static Rect of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShuttleViewport>()?.bounds ??
      Offset.zero & MediaQuery.sizeOf(context);

  @override
  bool updateShouldNotify(ShuttleViewport oldWidget) =>
      oldWidget.bounds != bounds;
}

/// Independent of the fold. A closed Duo has a bar guide and no division.
class VerticalBarRegion extends InheritedWidget {
  const VerticalBarRegion(
      {super.key, required this.bounds, required super.child});

  final Rect? bounds;
  static Rect? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<VerticalBarRegion>()?.bounds;

  @override
  bool updateShouldNotify(VerticalBarRegion oldWidget) =>
      bounds != oldWidget.bounds;
}

class DisplayDivision extends StatelessWidget {
  const DisplayDivision({super.key, required this.child});
  final Widget child;

  static final _events = const EventChannel('marchkov/display-division')
      .receiveBroadcastStream()
      .map((event) => (event as List).cast<double>());

  @override
  Widget build(BuildContext context) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return child;
    return StreamBuilder<List<double>>(
      stream: _events,
      builder: (context, snapshot) {
        final media = MediaQuery.of(context);
        final rect = divisionForSize(media.size, snapshot.data);
        // Keep descendants mounted while window traits, active display and
        // fold change so an open form or a reservation isn't restarted.
        return VerticalBarRegion(
          bounds: barForSize(media.size, snapshot.data),
          child: MediaQuery(
            data: rect == null
                ? media
                : media.copyWith(displayFeatures: [
                    ...media.displayFeatures
                        .where((f) => f.type != ui.DisplayFeatureType.fold),
                    ui.DisplayFeature(
                        bounds: rect,
                        type: ui.DisplayFeatureType.fold,
                        state: ui.DisplayFeatureState.postureHalfOpened),
                  ]),
            child: child,
          ),
        );
      },
    );
  }
}
