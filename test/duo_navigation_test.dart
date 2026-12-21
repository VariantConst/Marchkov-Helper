import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marchkov_helper/screens/main/main_navigation.dart';
import 'package:marchkov_helper/widgets/display_division.dart';
import 'package:marchkov_helper/widgets/shuttle_control.dart';
import 'package:marchkov_helper/widgets/side_bar.dart';

const outer = Size(466, 678);
const inner = Size(951, 669);
const outerGuide = Rect.fromLTRB(394, 174, 442, 644);

void main() {
  test('the outer screen has a vertical guide but no active hinge', () {
    const closed = <double>[466, 678, 0, 0, 0, 0, 394, 174, 442, 644];
    expect(divisionForSize(outer, closed), isNull);
    expect(barForSize(outer, closed), outerGuide);
    expect(barForSize(inner, closed), isNull);
    expect(barForSize(outer, [...closed.take(8), double.nan, 9]), isNull);
    expect(barForSize(outer, closed.take(6).toList()), isNull);
    final box = sideTabFrame(outerGuide);
    expect(box.bottom, outerGuide.bottom);
    expect(box.top, greaterThanOrEqualTo(outerGuide.top));
    expect(box.width, 48);
    expect(box.height / 3, greaterThanOrEqualTo(44));
    expect(box.left, greaterThan(382));
  });

  test('guide bounds are respected for either edge and small vertical space',
      () {
    for (final region in [
      const Rect.fromLTRB(14, 160, 62, 423),
      const Rect.fromLTRB(400, 200, 460, 344),
      const Rect.fromLTRB(878, 152, 935, 638),
    ]) {
      final frame = sideTabFrame(region);
      expect(region.intersect(frame), frame);
      expect(frame.center.dx, region.center.dx);
      expect(frame.bottom, region.bottom);
    }
  });

  testWidgets(
      'iOS changes native bar axis and edge without remounting its controls',
      (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final messenger = t.binding.defaultBinaryMessenger;
    int creates = 0;
    messenger.setMockMethodCallHandler(SystemChannels.platform_views,
        (method) async {
      if (method.method == 'create') {
        creates++;
        final args = method.arguments as Map;
        expect(args['viewType'], 'marchkov/controls');
        final channel = MethodChannel("marchkov/controls/${args['id']}");
        messenger.setMockMethodCallHandler(channel, (_) async => null);
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      }
      return null;
    });
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
      t.view.reset();
    });
    t.view.devicePixelRatio = 1;
    const content = ValueKey('body');
    int presses = 0;
    Future<void> layout(Size size, EdgeInsets padding, Rect? bar) async {
      t.view.physicalSize = size;
      await t.pumpWidget(MaterialApp(
          home: VerticalBarRegion(
              bounds: bar,
              child: MediaQuery(
                  data: MediaQueryData(
                      size: size, padding: padding, viewPadding: padding),
                  child: MainNavigation(
                      index: 1,
                      onSelect: (_) => presses++,
                      child: const SizedBox.expand(key: content))))));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
    }

    await layout(
        outer, const EdgeInsets.only(right: 84, bottom: 34), outerGuide);
    final controls = find.byType(ShuttleControl);
    final original = t.state(controls);
    expect(t.widget<ShuttleControl>(controls).state['rail'], true);
    expect(t.getRect(controls), sideTabFrame(outerGuide));
    expect(t.getRect(find.byKey(content)), const Rect.fromLTWH(0, 0, 382, 678));
    expect(find.byType(BottomNavigationBar), findsNothing);

    const left = Rect.fromLTRB(24, 174, 72, 430);
    await layout(const Size(678, 466),
        const EdgeInsets.only(left: 84, bottom: 34), left);
    expect(t.state(controls), same(original));
    expect(t.getRect(controls), sideTabFrame(left));
    expect(t.getRect(find.byKey(content)).left, 84);
    await layout(
        const Size(669, 951), const EdgeInsets.only(top: 82, bottom: 34), null);
    expect(t.widget<ShuttleControl>(controls).state['rail'], false);
    expect(t.getRect(controls).bottom, lessThanOrEqualTo(951 - 34));
    expect(
        t.getRect(controls).overlaps(t.getRect(find.byKey(content))), isFalse);

    await layout(
        outer, const EdgeInsets.only(right: 84, bottom: 34), outerGuide);
    expect(t.state(controls), same(original));
    expect(t.getRect(controls), sideTabFrame(outerGuide));
    expect(presses, 0);
    expect(creates, 1);
    await t.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a pushed page puts its back affordance at the top of the guide',
      (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = outer;
    addTearDown(t.view.reset);
    int backs = 0;
    await t.pumpWidget(MaterialApp(
        home: VerticalBarRegion(
            bounds: outerGuide,
            child: ShuttleSubpage(
                onBack: () => backs++, child: const Scaffold()))));
    final back = find.byTooltip('返回');
    final frame = t.getRect(back);
    expect(frame.top, outerGuide.top);
    expect(frame.right, outerGuide.right);
    await t.tap(back);
    expect(backs, 1);
  });
}
