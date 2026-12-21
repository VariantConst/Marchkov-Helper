import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marchkov_helper/models/ride_info.dart';
import 'package:marchkov_helper/screens/main/main_navigation.dart';
import 'package:marchkov_helper/screens/ride/ride_card.dart';
import 'package:marchkov_helper/screens/reservation/bus_button.dart';
import 'package:marchkov_helper/screens/reservation/reservation_calendar.dart';
import 'package:marchkov_helper/screens/visualization/ride_heatmap.dart';
import 'package:marchkov_helper/screens/visualization/visualization_page.dart';
import 'package:marchkov_helper/screens/settings/settings_page.dart';
import 'package:marchkov_helper/widgets/shuttle_theme.dart';
import 'package:marchkov_helper/providers/auth_provider.dart';
import 'package:marchkov_helper/providers/ride_history_provider.dart';
import 'package:marchkov_helper/providers/visualization_settings_provider.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _OfflineHistory extends RideHistoryProvider {
  _OfflineHistory() : super(AuthProvider());
  @override
  Future<void> loadRideHistory() async {}

  @override
  final rides = [
    for (var i = 1; i <= 36; i++)
      RideInfo(
        id: i,
        resourceName: '新燕园校区→燕园校区',
        statusName: i.isEven ? '已预约' : '已签到',
        appointmentTime:
            "${DateTime.now().subtract(Duration(days: i)).toIso8601String().split('T').first} 08:30",
        appointmentSignTime: i.isEven
            ? null
            : "${DateTime.now().subtract(Duration(days: i)).toIso8601String().split('T').first} 08:21",
      )
  ];
}

void main() {
  test(
      'prominent glass actions preserve title and surface contrast for every swatch',
      () {
    for (final seed in const [
      Color(0xff8c0000),
      Colors.purple,
      Colors.green,
      Colors.teal,
      Colors.blue,
      Colors.cyan,
      Colors.yellow
    ]) {
      for (final mode in Brightness.values) {
        final theme = shuttleTheme(seed, mode);
        final fill =
            prominentGlassFill(theme.colorScheme.primary).computeLuminance() +
                .05;
        final background =
            theme.scaffoldBackgroundColor.computeLuminance() + .05;
        expect(1.05 / fill, greaterThanOrEqualTo(4.5));
        expect(background > fill ? background / fill : fill / background,
            greaterThanOrEqualTo(3.0));
      }
    }
  });

  test('system status symbols follow the app appearance on both platforms', () {
    for (final mode in Brightness.values) {
      final theme = shuttleTheme(Colors.blue, mode);
      final style = shuttleOverlay(theme);
      expect(style.statusBarBrightness, mode);
      expect(style.statusBarIconBrightness, isNot(mode));
      expect(style.systemNavigationBarIconBrightness, isNot(mode));
      expect(style.systemNavigationBarColor, theme.scaffoldBackgroundColor);
    }
  });

  const bus = {
    'bus_id': 42,
    'abscissa': '2026-12-22',
    'yaxis': '08:00',
    'route_name': '新燕园校区→燕园校区'
  };
  const key = '422026-12-22 08:00';

  testWidgets('only pending actions animate and duplicate taps are ignored',
      (t) async {
    int taps = 0;
    int details = 0;
    Widget button(bool pending) => MaterialApp(
        home: Scaffold(
            body: BusButton(
                busData: bus,
                reservedBuses: const {key: true},
                onBusCardTap: (_) => taps++,
                showBusDetails: (_) => details++,
                buttonCooldowns:
                    pending ? const {key: 'cancelling'} : const {})));
    await t.pumpWidget(button(false));
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(t.binding.transientCallbackCount, 0);
    await t.longPress(find.text('08:00'));
    expect(details, 1);
    expect(taps, 0);
    await t.tap(find.text('08:00'));
    expect(taps, 1);
    await t.pumpWidget(button(true));
    await t.tap(find.text('取消中'));
    expect(taps, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('trip summary opens details for booked services only', (t) async {
    Map<String, dynamic>? selected;
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ReservedTrips(buses: [
      bus,
      {...bus, 'yaxis': '12:00'}
    ], reserved: const {
      key: true
    }, onDetails: (b) => selected = b))));
    expect(find.text('12:00'), findsNothing);
    await t.tap(find.text('08:00'));
    expect(selected, bus);
  });

  testWidgets(
      'Duo carousel clears the actual 40 point fold with either system sidebar',
      (t) async {
    addTearDown(t.view.reset);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(951, 669);
    const division = Rect.fromLTRB(455.5, 0, 495.5, 669);
    t.view.displayFeatures = [
      const ui.DisplayFeature(
          bounds: division,
          type: ui.DisplayFeatureType.fold,
          state: ui.DisplayFeatureState.postureHalfOpened)
    ];
    final controller = PageController(viewportFraction: .9);
    addTearDown(controller.dispose);
    for (final inset in [
      const FakeViewPadding(right: 84, bottom: 34),
      const FakeViewPadding(left: 84, bottom: 34)
    ]) {
      t.view.viewPadding = inset;
      t.view.padding = inset;
      await t.pumpWidget(MaterialApp(
          theme: shuttleTheme(Colors.blue, Brightness.light),
          home: MainNavigation(
              index: 0,
              onSelect: (_) {},
              child: SafeArea(
                  child: Center(
                      child: SizedBox(
                          height: 490,
                          child: PageView(
                            controller: controller,
                            children: [
                              RideCard(
                                cardState: const {
                                  'routeName': '新燕园校区→燕园校区',
                                  'departureTime': '23:59',
                                  'codeType': '乘车码',
                                  'qrCode': 'sample',
                                  'errorMessage': ''
                                },
                                isGoingToYanyuan: true,
                                isToggleLoading: false,
                                onMakeReservation: () => fail('booking'),
                                onCancelReservation: () => fail('cancellation'),
                              )
                            ],
                          )))))));
      await t.pumpAndSettle();
      expect(t.getRect(find.byType(QrImageView)).left,
          greaterThan(division.right + 12));
      expect(t.getRect(find.text('23:59')).right, lessThan(division.left));
    }
  });

  testWidgets('heatmap handles one year and multiple years in both themes',
      (t) async {
    addTearDown(t.view.reset);
    t.view.devicePixelRatio = 1;
    final history = _OfflineHistory();
    for (final size in [
      const Size(839, 523),
      const Size(292, 320),
      const Size(350, 480)
    ]) {
      t.view.physicalSize = size;
      for (final brightness in Brightness.values) {
        await t.pumpWidget(MaterialApp(
            theme: shuttleTheme(Colors.blue, brightness),
            home: Scaffold(
                body: RideHeatmap(rides: [
              ...history.rides,
              if (brightness == Brightness.dark)
                RideInfo(
                    id: 80,
                    appointmentTime: '2023-01-01 09:00',
                    resourceName: '样例',
                    statusName: '已预约')
            ]))));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }
    }
  });

  testWidgets('settings and history tabs navigate with offline records',
      (t) async {
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues(
        {'name': '示例用户', 'college': '测试学院', 'studentId': '样例'});
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(951, 669);
    t.view.viewPadding =
        t.view.padding = const FakeViewPadding(right: 84, bottom: 34);
    await t.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AuthProvider()),
          ChangeNotifierProvider<RideHistoryProvider>(
              create: (_) => _OfflineHistory()),
          ChangeNotifierProvider(
              create: (_) => VisualizationSettingsProvider()),
        ],
        child: MaterialApp(
            theme: shuttleTheme(Colors.blue, Brightness.dark),
            home: SettingsPage())));
    await t.pumpAndSettle();
    expect(find.text('示例用户'), findsOneWidget);
    await t.tap(find.text('预约历史'));
    await t.pumpAndSettle();
    expect(find.byType(VisualizationSettingsPage), findsOneWidget);
    for (final tab in ['预约日历', '热力图', '违约统计', '出发时间', '签到时间']) {
      final label = find.text(tab).first;
      await t.ensureVisible(label);
      await t.pumpAndSettle();
      await t.tap(label);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: tab);
    }
    await t.tap(find.text('全部'));
    await t.pumpAndSettle();
    await t.tap(find.text('过去半年'));
    await t.pumpAndSettle();
    expect(find.text('半年'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
