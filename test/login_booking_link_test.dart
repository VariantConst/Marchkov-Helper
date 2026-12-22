import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marchkov_helper/screens/login/login_page.dart';

void main() {
  const channel = MethodChannel('plugins.flutter.io/url_launcher');
  const error = '无法打开浏览器，请从北大办事大厅进入班车预约';

  Future<void> openBooking(
      WidgetTester tester, Future<bool> Function(MethodCall) onLaunch) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, onLaunch);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(const MaterialApp(home: LoginPage()));
    final link = find.text('在浏览器打开北大班车预约');
    await tester.ensureVisible(link);
    await tester.tap(link);
    await tester.pumpAndSettle();
  }

  testWidgets('login opens the WProc shuttle hall in an external browser',
      (tester) async {
    final calls = <MethodCall>[];
    await openBooking(tester, (call) async {
      calls.add(call);
      return true;
    });

    expect(calls.single.method, 'launch');
    final args = calls.single.arguments as Map;
    expect(args['url'], 'https://wproc.pku.edu.cn/v2/reserve/hallView?id=1');
    expect(args['headers'], isEmpty);
    expect(args['useWebView'], isFalse);
    expect(args['useSafariVC'], isFalse);
    expect(args['universalLinksOnly'], isFalse);
    expect(find.text(error), findsNothing);
  });

  testWidgets('a rejected launch shows how to reach the booking page manually',
      (tester) async {
    await openBooking(tester, (_) async => false);
    expect(find.text(error), findsOneWidget);
  });

  testWidgets('a browser platform error also shows the fallback instructions',
      (tester) async {
    await openBooking(
        tester, (_) async => throw PlatformException(code: 'NO_BROWSER'));
    expect(find.text(error), findsOneWidget);
  });
}
