import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:marchkov_helper/providers/auth_provider.dart';
import 'package:marchkov_helper/repositories/auth_repository.dart';
import 'package:marchkov_helper/providers/theme_provider.dart';
import 'package:marchkov_helper/screens/settings/about_page.dart';
import 'package:marchkov_helper/screens/settings/help_page.dart';
import 'package:marchkov_helper/screens/settings/ride_settings_page.dart';
import 'package:marchkov_helper/screens/settings/settings_page.dart';
import 'package:marchkov_helper/screens/settings/theme_settings_page.dart';
import 'package:marchkov_helper/services/user_service.dart';
import 'package:marchkov_helper/services/version_service.dart';
import 'package:marchkov_helper/widgets/display_division.dart';
import 'package:marchkov_helper/widgets/shuttle_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _OfflineRepository extends Fake implements AuthRepository {
  @override
  Future<void> logout() async {}
}

class _Auth extends AuthProvider {
  _Auth() : super(repository: _OfflineRepository());

  Completer<void>? pending;
  int signOuts = 0;
  @override
  String username = 'local-user';
  @override
  bool get isLoggedIn => username.isNotEmpty;
  @override
  Future<String> getLatestCookies() async => '';

  @override
  Future<void> logout() async {
    signOuts++;
    username = '';
    await pending?.future;
    await super.logout();
  }
}

class _Versions extends VersionService {
  final latest = Completer<String?>();
  int checks = 0;

  @override
  Future<String> getCurrentVersion() async => '3.2.0';

  @override
  Future<String?> getLatestVersion() {
    checks++;
    return latest.future;
  }
}

const _cover = Size(466, 678);
const _book = Size(951, 669);
const _desk = Size(669, 951);
const _vertical = Rect.fromLTRB(455.5, 0, 495.5, 669);
const _horizontal = Rect.fromLTRB(0, 455.5, 669, 495.5);

void _pose(WidgetTester t, Size size, {bool leftBar = false}) {
  t.view.physicalSize = size;
  final padding = size == _desk
      ? const FakeViewPadding(top: 82, bottom: 34)
      : size == _book || size == _cover
          ? FakeViewPadding(
              top: 0,
              bottom: 34,
              right: leftBar ? 0 : 84,
              left: leftBar ? 84 : 0)
          : const FakeViewPadding(top: 24, bottom: 24);
  t.view.padding = padding;
  t.view.viewPadding = padding;
  t.view.displayFeatures = [
    if (size == _book || size == _desk)
      ui.DisplayFeature(
          bounds: size == _book ? _vertical : _horizontal,
          type: ui.DisplayFeatureType.fold,
          state: ui.DisplayFeatureState.postureHalfOpened)
  ];
}

Future<SharedPreferences> _launch(WidgetTester t, Widget page,
    {Size size = _cover,
    TargetPlatform platform = TargetPlatform.iOS,
    double scale = 1,
    Map<String, Object> stored = const {},
    _Auth? auth}) async {
  addTearDown(t.view.reset);
  t.view.devicePixelRatio = 1;
  _pose(t, size);
  SharedPreferences.setMockInitialValues({
    'name': '示例用户',
    'college': '物理学院',
    'studentId': '2400010000',
    ...stored
  });
  await t.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>(create: (_) => auth ?? _Auth()),
      ChangeNotifierProvider(create: (_) => ThemeProvider()),
    ],
    child: Consumer<ThemeProvider>(builder: (context, prefs, _) {
      ThemeData palette(Brightness brightness) =>
          shuttleTheme(prefs.selectedColor, brightness)
              .copyWith(platform: platform);
      return MaterialApp(
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: palette(Brightness.light),
        darkTheme: palette(Brightness.dark),
        themeMode: prefs.themeMode,
        builder: (context, child) {
          final media = MediaQuery.of(context);
          final left = media.padding.left == 84;
          final side = left || media.padding.right == 84;
          return VerticalBarRegion(
            bounds: side
                ? Rect.fromLTWH(left ? 12 : media.size.width - 72, 183, 56, 250)
                : null,
            child: MediaQuery(
                data: media.copyWith(textScaler: TextScaler.linear(scale)),
                child: child!),
          );
        },
        home: page,
      );
    }),
  ));
  await t.pumpAndSettle();
  return SharedPreferences.getInstance();
}

Future<void> _tap(WidgetTester t, String text) async {
  final target = find.text(text);
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('Red is the initial and settled default without a saved color',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    final theme = ThemeProvider();
    addTearDown(theme.dispose);
    expect(theme.selectedColor, const Color(0xff8c0000));
    await t.pumpAndSettle();
    expect(themeSwatchTitle(theme.selectedColor), '红色');
    expect((await SharedPreferences.getInstance()).containsKey('selectedColor'),
        isFalse);
  });

  testWidgets('an existing blue preference still overrides the default',
      (t) async {
    final prefs = await _launch(t, const ThemeSettingsPage(),
        stored: {'selectedColor': argb32(Colors.blue)});
    final context = t.element(find.byType(ThemeSettingsPage));
    expect(themeSwatchTitle(context.read<ThemeProvider>().selectedColor), '蓝色');
    expect(prefs.getInt('selectedColor'), argb32(Colors.blue));
  });

  testWidgets('Duo cover keeps profile, emoji selection and theme preferences',
      (t) async {
    final prefs = await _launch(t, const SettingsPage());
    expect(find.text('示例用户'), findsOneWidget);
    expect(t.getRect(find.text('预约历史')).right, lessThan(382));
    await t.tap(find.byTooltip('更换头像'));
    await t.pumpAndSettle();
    await _tap(t, '🐼');
    expect(prefs.getString('selectedEmoji'), '🐼');
    await _tap(t, '主题设置');
    final back = find.byIcon(CupertinoIcons.chevron_back);
    expect(t.getCenter(back).dx, greaterThan(382));
    await _tap(t, '深色模式');
    await _tap(t, '青绿');
    expect(prefs.getInt('selectedColor'), argb32(Colors.teal));
    await _tap(t, '红色');
    expect(prefs.getString('themeMode'), ThemeMode.dark.toString());
    expect(prefs.getInt('selectedColor'), 0xff8c0000);
    await t.tap(back);
    await t.pumpAndSettle();
    expect(find.text('深色模式'), findsOneWidget);
    expect(find.text('🐼'), findsOneWidget);
    expect(prefs.getInt('selectedMainPageIndex'), 2);
    expect(isSameColor(Colors.green.shade700, Colors.green), isTrue);
  });

  testWidgets('booking still requires consent and updates the settings summary',
      (t) async {
    final prefs = await _launch(t, const SettingsPage());
    await _tap(t, '乘车设置');
    await _tap(t, '自动预约班车');
    await _tap(t, '暂不开启');
    expect(prefs.getBool('autoReservationEnabled') ?? false, isFalse);
    await _tap(t, '自动预约班车');
    await _tap(t, '同意并开启');
    expect(prefs.getBool('autoReservationEnabled'), isTrue);
    await t.tap(find.byIcon(CupertinoIcons.chevron_back));
    await t.pumpAndSettle();
    expect(find.text('自动预约已开启'), findsOneWidget);
  });

  testWidgets(
      'brightness mode, levels and reset preserve unrelated preferences',
      (t) async {
    final prefs = await _launch(t, const RideSettingsPage(),
        size: const Size(390, 844),
        platform: TargetPlatform.android,
        stored: const {
          'selectedEmoji': '🐱',
          'brightnessMode': 123,
          'autoReservationEnabled': true,
          'safariStyleEnabled': true,
        });
    expect(find.byType(Slider), findsNothing);
    await _tap(t, '自动');
    expect(prefs.getInt('brightnessMode'), BrightnessControlMode.auto.index);
    final slider = find.byType(Slider).last;
    await t.ensureVisible(slider);
    await t.tap(slider);
    await t.pumpAndSettle();
    expect(prefs.getDouble('nightBrightness'), 75);
    await _tap(t, '手动');
    expect(prefs.getInt('brightnessMode'), BrightnessControlMode.manual.index);
    await _tap(t, '恢复默认设置');
    await _tap(t, '恢复默认');
    expect(prefs.getInt('brightnessMode'), BrightnessControlMode.none.index);
    expect(prefs.getDouble('dayBrightness'), 75);
    expect(prefs.getDouble('nightBrightness'), 50);
    expect(prefs.getBool('autoReservationEnabled'), isFalse);
    expect(prefs.getBool('safariStyleEnabled'), isFalse);
    expect(prefs.getString('selectedEmoji'), '🐱');
    expect(find.byType(Slider), findsNothing);
  });

  testWidgets(
      'Duo dialogs stay in their pane and brightness reads as a percentage',
      (t) async {
    final prefs = await _launch(t, const RideSettingsPage(), size: _book);
    await _tap(t, '自动预约班车');
    expect(t.getRect(find.text('同意并开启')).right, lessThan(_vertical.left));
    await _tap(t, '暂不开启');
    await _tap(t, '自动');
    final night = find.semantics.byLabel(RegExp('夜间亮度'));
    expect(night.evaluate().single.value, '50%');
    expect(night.evaluate().single.increasedValue, '55%');
    t.semantics.increase(night);
    await t.pumpAndSettle();
    expect(prefs.getDouble('nightBrightness'), 55);
    expect(night.evaluate().single.value, '55%');
    await _tap(t, '恢复默认设置');
    expect(t.getRect(find.text('恢复默认')).left, greaterThan(_vertical.right));
    await _tap(t, '取消');
    expect(prefs.getDouble('nightBrightness'), 55);
  });

  testWidgets(
      'help answers survive changes in posture and email copies locally',
      (t) async {
    final messenger = t.binding.defaultBinaryMessenger;
    String? copied;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = call.arguments['text'];
      return null;
    });
    addTearDown(() =>
        messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await _launch(t, const HelpPage(), size: _book);
    await _tap(t, '乘车码什么时候出现？');
    for (final left in [true, false]) {
      _pose(t, _book, leftBar: left);
      await t.pumpAndSettle();
      expect(t.getRect(find.text('预约与乘车')).right, lessThan(_vertical.left));
      expect(
          t.getRect(find.text('设置与常见问题')).left, greaterThan(_vertical.right));
      expect(find.textContaining('30 分钟'), findsOneWidget);
    }
    _pose(t, _desk);
    await t.pumpAndSettle();
    expect(t.getRect(find.text('预约与乘车')).bottom, lessThan(_horizontal.top));
    expect(
        t.getRect(find.text('设置与常见问题')).top, greaterThan(_horizontal.bottom));
    expect(find.textContaining('30 分钟'), findsOneWidget);
    await _tap(t, 'shuttle@variantconst.com');
    expect(copied, 'shuttle@variantconst.com');
    expect(find.text('邮箱已复制'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    expect(find.text('复制开发者邮箱'), findsOneWidget);
  });

  testWidgets('checking versions is explicit, single-flight and cancelable',
      (t) async {
    final versions = _Versions();
    await _launch(t, AboutPage(versions: versions), size: _book);
    expect(find.textContaining('v3.2.0'), findsOneWidget);
    expect(versions.checks, 0);
    await t.tap(find.text('检查更新'));
    await t.pump();
    await t.tap(find.text('检查更新'));
    expect(versions.checks, 1);
    versions.latest.complete('3.3.0');
    await t.pumpAndSettle();
    expect(t.getRect(find.text('发现新版本')).left, greaterThan(_vertical.right));
    await _tap(t, '取消');
    expect(find.text('可更新至 v3.3.0'), findsOneWidget);
    expect(find.textContaining('v3.2.0'), findsOneWidget);
  });

  testWidgets('signing out once clears account state but keeps device settings',
      (t) async {
    final auth = _Auth()..pending = Completer<void>();
    final onSettings = ValueNotifier(true);
    addTearDown(onSettings.dispose);
    final prefs = await _launch(
        t,
        ValueListenableBuilder<bool>(
          valueListenable: onSettings,
          builder: (_, active, __) =>
              active ? const SettingsPage() : const Text('离开设置'),
        ),
        auth: auth,
        stored: const {
          'cachedRideHistory': 'fixture',
          'cachedReservedBuses': 'private',
          'cachedBusData': 'timetable',
          'cachedDate': 'service_date',
          'selectedEmoji': '🦋',
          'brightnessMode': 1,
        });
    await t.tap(find.text('退出登录'));
    await t.tap(find.text('退出登录'));
    onSettings.value = false;
    await t.pump();
    expect(find.text('离开设置'), findsOneWidget);
    auth.pending!.complete();
    await t.pumpAndSettle();
    expect(auth.signOuts, 1);
    expect(find.text('离开设置'), findsNothing);
    for (final key in [
      'name',
      'studentId',
      'college',
      'selectedEmoji',
      'cachedRideHistory',
      'cachedReservedBuses'
    ]) {
      expect(prefs.containsKey(key), isFalse);
    }
    expect(prefs.getInt('brightnessMode'), 1);
    expect(prefs.getString('cachedBusData'), 'timetable');
    expect(prefs.getString('cachedDate'), 'service_date');
  });

  test('late account details cannot refill a cleared or switched profile',
      () async {
    for (final next in ['', 'other-user', 'local-user']) {
      SharedPreferences.setMockInitialValues({});
      final auth = _Auth();
      final details = await http.runWithClient(
        () => UserService(auth).fetchUserInfo(),
        () => MockClient((_) async {
          if (next.isEmpty) {
            await auth.logout();
          } else {
            auth.username = next;
          }
          return http.Response(
              r'{"e":0,"d":{"name":"Example\r\n000001\r\nScience"}}', 200);
        }),
      );
      final prefs = await SharedPreferences.getInstance();
      if (next == 'local-user') {
        expect(details['name'], 'Example');
        expect(prefs.getString('studentId'), '000001');
        expect(prefs.getString('college'), 'Science');
      } else {
        expect(details, isEmpty);
        expect(prefs.getKeys(), isEmpty);
      }
      auth.dispose();
    }
  });

  testWidgets('all settings pages reflow for larger text, dark mode and folds',
      (t) async {
    for (final page in [
      const SettingsPage(),
      const RideSettingsPage(),
      const ThemeSettingsPage(),
      const HelpPage(),
      AboutPage(versions: _Versions()),
    ]) {
      await _launch(t, page,
          size: const Size(320, 568),
          scale: 2,
          stored: const {
            'themeMode': 'ThemeMode.dark',
            'brightnessMode': 0,
            'dayBrightness': 100.0,
            'college': '计算机科学技术与人工智能学院',
          });
      for (final size in [_cover, _book, _desk]) {
        _pose(t, size);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: '${page.runtimeType} $size');
      }
      await t.pumpWidget(const SizedBox());
    }
  });
}
