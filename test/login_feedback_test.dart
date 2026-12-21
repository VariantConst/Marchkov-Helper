import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marchkov_helper/models/auth_challenge.dart';
import 'package:marchkov_helper/models/auth_exception.dart';
import 'package:marchkov_helper/providers/auth_provider.dart';
import 'package:marchkov_helper/screens/login/auth_verification_dialog.dart';
import 'package:marchkov_helper/screens/login/login_page.dart';
import 'package:marchkov_helper/widgets/shuttle_theme.dart';
import 'package:provider/provider.dart';

const _private = 'PRIVATE_RESPONSE https://example.invalid/?token=SECRET';
const _name = 'offline-user';
const _password = 'fixture-only';

// This fake has no repository or platform credential store. Every attempted
// sign-in ends here, before navigation to pages that would request live data.
class _OfflineAuth extends Fake with ChangeNotifier implements AuthProvider {
  AuthChallenge challenge = const AuthChallenge.none();
  Object? prepareError;
  Object? sendError;
  Object loginError = const AuthException.failure(AuthFailure.credentials);
  Completer<void>? pending;
  int preparations = 0;
  int logins = 0;
  int sends = 0;
  AuthVerificationType? verificationType;

  @override
  Future<AuthChallenge> prepareLogin(String username) async {
    preparations++;
    if (prepareError != null) throw prepareError!;
    return challenge;
  }

  @override
  Future<void> login(String username, String password,
      {AuthVerification? verification}) async {
    logins++;
    verificationType = verification?.type;
    await pending?.future;
    throw loginError;
  }

  @override
  Future<String> sendVerificationCode(String username) async {
    sends++;
    if (sendError != null) throw sendError!;
    return _private;
  }
}

Future<_OfflineAuth> _open(WidgetTester t,
    {Size size = const Size(390, 844), double scale = 1}) async {
  addTearDown(t.view.reset);
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  final auth = _OfflineAuth();
  await t.pumpWidget(
    ChangeNotifierProvider<AuthProvider>(
      create: (_) => auth,
      child: MaterialApp(
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: shuttleTheme(Colors.blue, Brightness.light)
            .copyWith(platform: TargetPlatform.iOS),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: LoginPage(),
      ),
    ),
  );
  await t.pumpAndSettle();
  return auth;
}

Future<void> _tap(WidgetTester t, String text) async {
  final target = find.text(text);
  await t.ensureVisible(target);
  await t.pump();
  await t.tap(target);
  await t.pump();
  await t.pumpAndSettle();
}

Future<void> _fill(WidgetTester t, {bool agree = true}) async {
  final fields = find.byType(TextFormField);
  await t.enterText(fields.first, _name);
  await t.enterText(fields.last, _password);
  await t.pumpAndSettle();
  if (agree) await _tap(t, '我已阅读并同意');
}

void _expectRetained(WidgetTester t, [String password = _password]) {
  final fields = t.widgetList<EditableText>(find.byType(EditableText));
  expect(fields.first.controller.text, _name);
  expect(fields.last.controller.text, password);
  expect(fields.last.obscureText, isTrue);
}

void _expectPrivateTextHidden() {
  final sensitive = RegExp(
      r'PRIVATE_RESPONSE|SECRET|example\.invalid|FormatException|StateError|Bad state|E01');
  expect(find.textContaining(sensitive, findRichText: true), findsNothing);
  expect(find.bySemanticsLabel(sensitive), findsNothing);
}

void main() {
  testWidgets('validation and consent precede inline credential feedback',
      (t) async {
    final auth = await _open(t);
    await _tap(t, '登录');
    expect(find.text('请输入密码'), findsOneWidget);
    await _fill(t, agree: false);
    await _tap(t, '登录');
    expect(auth.preparations, 0);
    expect(find.text('请先阅读并同意用户须知'), findsOneWidget);
    await _tap(t, '我已阅读并同意');
    expect(find.text('请先阅读并同意用户须知'), findsNothing);
    await _tap(t, '登录');
    expect(auth.logins, 1);
    expect(find.text('账号或密码错误'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    _expectRetained(t);
    _expectPrivateTextHidden();

    await t.enterText(find.byType(TextFormField).last, 'edited-fixture');
    await t.pumpAndSettle();
    expect(find.text('账号或密码错误'), findsNothing);
    auth.prepareError = const AuthException.failure(AuthFailure.iaaa);
    await _tap(t, '登录');
    expect(auth.preparations, 2);
    expect(auth.logins, 1);
    expect(find.textContaining('IAAA'), findsOneWidget);
    _expectRetained(t, 'edited-fixture');
  });

  testWidgets(
      'small screens expose the failing service and network advice on retry',
      (t) async {
    final auth = await _open(t, size: const Size(320, 568), scale: 1.5);
    await _fill(t);
    auth.prepareError = const AuthException.failure(AuthFailure.iaaaNetwork);
    await _tap(t, '登录');
    expect(find.textContaining('IAAA').hitTestable(), findsOneWidget);
    expect(find.textContaining('校园网').hitTestable(), findsOneWidget);
    expect(find.textContaining('VPN'), findsOneWidget);
    expect(find.textContaining('代理'), findsOneWidget);
    _expectRetained(t);

    auth.prepareError = null;
    auth.loginError = const AuthException.failure(AuthFailure.wprocNetwork);
    auth.pending = Completer<void>();
    await t.ensureVisible(find.text('登录'));
    await t.pumpAndSettle();
    await t.tap(find.text('登录'));
    await t.pump();
    expect(find.textContaining('IAAA'), findsNothing);
    for (final field in t.widgetList<EditableText>(find.byType(EditableText))) {
      expect(field.readOnly, isTrue);
    }
    auth.pending!.complete();
    await t.pumpAndSettle();
    expect(find.textContaining('WPROC').hitTestable(), findsOneWidget);
    expect(find.textContaining('VPN').hitTestable(), findsOneWidget);
    expect(find.text('账号或密码错误'), findsNothing);
    _expectRetained(t);
    _expectPrivateTextHidden();
  });

  testWidgets('unexpected exceptions and raw responses never become feedback',
      (t) async {
    final auth = await _open(t);
    await _fill(t);
    auth.loginError = StateError(_private);
    await _tap(t, '登录');
    expect(find.text('登录未完成'), findsOneWidget);
    _expectPrivateTextHidden();
    auth.loginError = AuthException.fromIaaaResponse({
      'errors': {'code': 'E01', 'msg': _private},
      'message': _private,
    });
    await _tap(t, '登录');
    expect(find.text('登录未完成'), findsNothing);
    expect(find.text('账号或密码错误'), findsOneWidget);
    _expectPrivateTextHidden();
    _expectRetained(t);
  });

  testWidgets(
      'verification sends are explicit and only display local status text',
      (t) async {
    final auth = await _open(t, size: const Size(320, 568));
    auth.challenge = const AuthChallenge(type: AuthVerificationType.sms);
    await _fill(t);
    await _tap(t, '登录');
    expect(find.byType(AuthVerificationDialog), findsOneWidget);
    expect(auth.sends, 0);
    auth.sendError = const AuthException.failure(AuthFailure.codeNetwork);
    await _tap(t, '获取短信验证码');
    expect(find.textContaining('VPN'), findsOneWidget);
    auth.sendError = const FormatException(_private);
    await _tap(t, '获取短信验证码');
    expect(find.textContaining('VPN'), findsNothing);
    expect(find.textContaining('验证码发送失败'), findsOneWidget);
    _expectPrivateTextHidden();
    auth.sendError = null;
    await _tap(t, '获取短信验证码');
    expect(auth.sends, 3);
    expect(find.text('短信验证码已发送'), findsOneWidget);
    expect(find.textContaining('验证码发送失败'), findsNothing);
    _expectPrivateTextHidden();
    await _tap(t, '继续登录');
    expect(find.text('请输入短信验证码'), findsOneWidget);
    expect(auth.logins, 0);
    await _tap(t, '取消');
    _expectRetained(t);
  });

  testWidgets(
      'email and authenticator challenges follow their own recovery paths',
      (t) async {
    final auth = await _open(t);
    await _fill(t);
    auth.challenge = const AuthChallenge(
        type: AuthVerificationType.sms, emailVerification: true);
    await _tap(t, '登录');
    await _tap(t, '获取邮件验证码');
    expect(find.text('邮件验证码已发送'), findsOneWidget);
    _expectPrivateTextHidden();
    await _tap(t, '取消');

    auth.challenge = const AuthChallenge(type: AuthVerificationType.otp);
    auth.loginError = const AuthException.failure(AuthFailure.otp);
    await _tap(t, '登录');
    expect(find.text('需要手机令牌'), findsOneWidget);
    expect(find.byIcon(Icons.send_outlined), findsNothing);
    final code = find.descendant(
        of: find.byType(AuthVerificationDialog),
        matching: find.byType(TextField));
    await t.enterText(code, '000000');
    await _tap(t, '继续登录');
    expect(auth.verificationType, AuthVerificationType.otp);
    expect(auth.sends, 1);
    expect(find.byType(AuthVerificationDialog), findsNothing);
    expect(find.text('手机令牌错误或已过期'), findsOneWidget);
    _expectRetained(t);
  });

  testWidgets(
      'tabletop keyboard moves the form above the fold without losing input',
      (t) async {
    await _open(t, size: const Size(669, 951));
    const fold = Rect.fromLTRB(0, 455.5, 669, 495.5);
    t.view.displayFeatures = [
      const ui.DisplayFeature(
        bounds: fold,
        type: ui.DisplayFeatureType.fold,
        state: ui.DisplayFeatureState.postureHalfOpened,
      ),
    ];
    t.view.padding =
        t.view.viewPadding = const FakeViewPadding(top: 82, bottom: 34);
    await t.pumpAndSettle();
    await _fill(t);
    expect(t.getRect(find.text('登录')).top, greaterThan(fold.bottom));
    t.view.viewInsets = const FakeViewPadding(bottom: 320);
    t.view.padding = const FakeViewPadding(top: 82);
    await t.pumpAndSettle();
    _expectRetained(t);
    await _tap(t, '登录');
    expect(t.getRect(find.text('账号或密码错误')).bottom, lessThan(fold.top));
    _expectRetained(t);
  });
}
