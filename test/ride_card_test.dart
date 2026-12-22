import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marchkov_helper/screens/ride/ride_card.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _through = '200号校区→新燕园校区→西二旗→肖家河→燕园校区';

Widget _buildRideCard({String route = '测试路线', String kind = '乘车码'}) {
  return MaterialApp(
    home: Scaffold(
      body: SizedBox(
        height: 700,
        child: RideCard(
          cardState: {
            'routeName': route,
            'date': '2080-06-01',
            'departureTime': '23:59',
            'codeType': kind,
            'qrCode': 'test-qr-code',
            'errorMessage': '',
          },
          isGoingToYanyuan: true,
          onMakeReservation: () {},
          onCancelReservation: () {},
          isToggleLoading: false,
        ),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
      'through service keeps its time, intermediate stops and actual pass',
      (tester) async {
    SharedPreferences.setMockInitialValues({'safariStyleEnabled': true});
    await tester.pumpWidget(_buildRideCard(route: _through));
    expect(find.text('23:59'), findsOneWidget);
    expect(find.text('200号始发'), findsOneWidget);
    expect(find.text('发车'), findsNothing);
    expect(find.text('经 新燕园（始发后约 20 分钟） · 西二旗 · 肖家河'), findsOneWidget);
    expect(find.text('200号校区'), findsOneWidget);
    expect(find.text('燕园校区'), findsOneWidget);
    await tester.tap(find.byType(QrImageView));
    await tester.pumpAndSettle();
    final page = tester
        .widget<SafariStyleQRCodePage>(find.byType(SafariStyleQRCodePage));
    expect(page.qrCode, 'test-qr-code');
    expect(page.routeName, _through);
    expect(find.text('预约时段：2080-06-01 23:59'), findsOneWidget);
    expect(find.text('【$_through】'), findsOneWidget);
    expect(find.textContaining('预计晚约 20 分钟到达新燕园'), findsOneWidget);
    expect(tester.getSize(find.byType(QrImageView)), const Size.square(250));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'the pickup notice follows the actual route, independent of pass state',
      (tester) async {
    for (final kind in ['乘车码', '临时码', '待预约', '未同步']) {
      await tester.pumpWidget(_buildRideCard(route: _through, kind: kind));
      expect(find.text('200号始发'), findsOneWidget);
      expect(find.textContaining('始发后约 20 分钟'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    for (final route in [
      '新燕园校区→燕园校区',
      '燕园校区→新燕园校区→200号校区',
      '200号校区→新燕园校区',
      '200号校区→燕园校区',
    ]) {
      await tester.pumpWidget(_buildRideCard(route: route));
      expect(find.text('发车'), findsOneWidget);
      expect(find.text('200号始发'), findsNothing);
      expect(find.textContaining('20 分钟'), findsNothing);
      expect(find.byType(QrImageView), findsOneWidget);
    }
  });

  testWidgets('QR tap explains how to enable the official-style page',
      (tester) async {
    SharedPreferences.setMockInitialValues({'safariStyleEnabled': false});
    await tester.pumpWidget(_buildRideCard());

    await tester.tap(find.byType(QrImageView));
    await tester.pumpAndSettle();

    expect(find.textContaining('开启仿官方页面'), findsOneWidget);
  });

  testWidgets('QR tap opens the official-style page when enabled',
      (tester) async {
    SharedPreferences.setMockInitialValues({'safariStyleEnabled': true});
    await tester.pumpWidget(_buildRideCard());

    await tester.tap(find.byType(QrImageView));
    await tester.pumpAndSettle();

    expect(find.text('预约签到'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is RichText &&
            widget.text.toPlainText().contains('wproc.pku.edu.cn'),
      ),
      findsOneWidget,
    );
  });
}
