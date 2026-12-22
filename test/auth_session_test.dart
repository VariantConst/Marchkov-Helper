import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marchkov_helper/main.dart' show MyApp;
import 'package:marchkov_helper/models/auth_challenge.dart';
import 'package:marchkov_helper/models/auth_exception.dart';
import 'package:marchkov_helper/providers/auth_provider.dart';
import 'package:marchkov_helper/providers/theme_provider.dart';
import 'package:marchkov_helper/repositories/auth_repository.dart';
import 'package:marchkov_helper/screens/login/login_page.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repository extends Fake implements AuthRepository {
  @override
  String username = '';
  @override
  String password = '';
  String cookie = '';
  @override
  Future<String> get cookies async => cookie;
  @override
  String get loginResponse => '登录成功';
  @override
  Future<void> loadCredentials() async {}
  @override
  Future<void> loadUsername() async {}

  Object? reject;
  Completer<void>? started;
  Completer<void>? pending;
  bool failClear = false;
  int logins = 0;
  int logouts = 0;

  @override
  Future<void> login(String username, String password,
      {AuthVerification? verification}) async {
    logins++;
    started?.complete();
    await pending?.future;
    if (reject != null) throw reject!;
    this.username = username;
    this.password = password;
    cookie = 'fixture-$logins';
  }

  @override
  Future<void> logout() async {
    logouts++;
    username = password = cookie = '';
    if (failClear) throw StateError('secure storage unavailable');
  }
}

const _privateData = {
  'username': 'fixture',
  'password': 'legacy',
  'name': 'name',
  'studentId': '000',
  'selectedEmoji': 'avatar',
  'college': 'college',
  'cachedReservedBuses': 'personal',
  'cachedRideHistory': 'history',
  'selected_time_range': 'lastYear',
  'lastCookieRefreshDate': '2025-01-01',
};
const _deviceData = {
  'cachedBusData': 'timetable',
  'cachedDate': 'service-date',
  'brightnessMode': 1,
  'themeMode': 'system',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Repository repo;
  late AuthProvider auth;
  setUp(() {
    SharedPreferences.setMockInitialValues({..._privateData, ..._deviceData});
    repo = _Repository();
    auth = AuthProvider(repository: repo);
  });
  tearDown(() => auth.dispose());

  void expectClean(SharedPreferences prefs) {
    expect(auth.isLoggedIn, isFalse);
    expect(auth.cookies, isEmpty);
    expect(auth.username, isEmpty);
    expect(auth.loginResponse, isEmpty);
    expect(repo.logouts, 1);
    expect(prefs.getKeys(), unorderedEquals(_deviceData.keys));
  }

  test('a daily check rejected after an ITS password change signs out once',
      () async {
    await auth.login('fixture', 'old');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('lastCookieRefreshDate', '2025-01-01');
    repo.reject = const AuthException.failure(AuthFailure.credentials);
    expect(
        await Future.wait([
          auth.silentlyRefreshCookie(),
          auth.silentlyRefreshCookie(),
        ]),
        [false, false]);
    expect(repo.logins, 2);
    expect(auth.expirationReason, AuthFailure.savedCredentials);
    expectClean(prefs);
    expect(await auth.silentlyRefreshCookie(), isFalse);
    expect(await auth.checkLoginState(), isFalse);
    expect(repo.logouts, 1);

    repo.reject = null;
    await auth.login('fixture', 'new');
    expect(auth.expirationReason, isNull);
    expect(auth.isLoggedIn, isTrue);
    expect(await auth.silentlyRefreshCookie(), isTrue);
    expect(repo.logins, 3);
  });

  test('a bad password submitted manually remains a form error', () async {
    repo.reject = const AuthException.failure(AuthFailure.credentials);
    await expectLater(
        auth.login('fixture', 'typo'), throwsA(isA<AuthException>()));
    expect(auth.expirationReason, isNull);
    expect(repo.logouts, 0);
  });

  test('failed background checks keep an otherwise usable login', () async {
    await auth.login('fixture', 'old');
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('lastCookieRefreshDate');
    for (final error in [
      const SocketException('offline'),
      const HandshakeException('tls'),
      TimeoutException('slow'),
      for (final failure in [
        AuthFailure.iaaa,
        AuthFailure.wproc,
        AuthFailure.network,
        AuthFailure.captcha,
        AuthFailure.code,
        AuthFailure.otp,
        AuthFailure.verification,
        AuthFailure.storage,
      ])
        AuthException.failure(failure),
    ]) {
      repo.reject = error;
      expect(await auth.silentlyRefreshCookie(), isFalse);
      expect(auth.isLoggedIn, isTrue, reason: error.toString());
      expect(auth.cookies, 'fixture-1');
      expect(auth.expirationCount, 0);
      expect(repo.logouts, 0);
      expect(prefs.getString('cachedRideHistory'), 'history');
    }
  });

  test('an expired WProc session requiring MFA returns to interactive login',
      () async {
    await auth.login('fixture', 'old');
    repo.reject = const AuthException.failure(AuthFailure.verification);
    await expectLater(
      auth.recoverSession(auth.sessionId, auth.cookieRevision, retried: false),
      throwsA(isA<AuthException>()),
    );
    expect(auth.expirationReason, AuthFailure.verification);
    expectClean(await SharedPreferences.getInstance());
  });

  for (final missing in ['account', 'cookie']) {
    test('cold start clears personal data for a missing $missing', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('isLoggedIn', true);
      if (missing != 'account') repo.username = 'fixture';
      if (missing != 'cookie') repo.cookie = 'fixture';
      expect(await auth.checkLoginState(), isFalse);
      expectClean(prefs);
    });
  }

  test('a late saved login cannot revive the account or erase the next one',
      () async {
    await auth.login('fixture', 'old');
    repo.started = Completer<void>();
    repo.pending = Completer<void>();
    final refresh = expectLater(
        auth.reloginWithSavedCredentials(), throwsA(isA<AuthException>()));
    await repo.started!.future;
    final signOut = auth.logout();
    expect(auth.isLoggedIn, isFalse);
    final next = auth.login('fixture', 'new');
    repo.started = null;
    repo.pending!.complete();
    await Future.wait([refresh, signOut, next]);
    expect(repo.logouts, 1);
    expect(repo.password, 'new');
    expect(auth.cookies, 'fixture-3');
    expect(auth.isLoggedIn, isTrue);
    expect(auth.expirationCount, 0);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('isLoggedIn'), isTrue);
    expect(prefs.containsKey('cachedRideHistory'), isFalse);
  });

  test('a storage error cannot keep a rejected session or its profile live',
      () async {
    await auth.login('fixture', 'old');
    repo.failClear = true;
    repo.reject = const AuthException.failure(AuthFailure.credentials);
    await expectLater(auth.reloginWithSavedCredentials(), throwsStateError);
    expectClean(await SharedPreferences.getInstance());
    expect(auth.expirationCount, 1);
  });

  testWidgets('expired session removes protected pages and dialogs',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(providers: [
      ChangeNotifierProvider.value(value: auth),
      ChangeNotifierProvider(create: (_) => ThemeProvider()),
    ], child: MyApp()));
    await tester.pumpAndSettle();
    await auth.login('fixture', 'old');
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pushReplacement(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('乘车页'))));
    await tester.pumpAndSettle();
    navigator.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('行程详情'))));
    await tester.pumpAndSettle();
    showDialog<void>(
      context: tester.element(find.text('行程详情')),
      builder: (_) => const Dialog(child: Text('乘车码')),
    );
    await tester.pumpAndSettle();
    expect(find.text('乘车码'), findsOneWidget);

    repo.reject = const AuthException.failure(AuthFailure.credentials);
    await expectLater(
        auth.reloginWithSavedCredentials(), throwsA(isA<AuthException>()));
    await tester.pumpAndSettle();
    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.text('登录信息已失效'), findsOneWidget);
    expect(find.text('请使用最新的 ITS 密码重新登录。'), findsOneWidget);
    expect(find.text('乘车码', skipOffstage: false), findsNothing);
    expect(find.text('行程详情', skipOffstage: false), findsNothing);
    expect(find.text('乘车页', skipOffstage: false), findsNothing);
    expect(
        tester.state<NavigatorState>(find.byType(Navigator)).canPop(), isFalse);
    await tester.enterText(find.byType(TextFormField).first, 'fixture');
    await tester.pumpAndSettle();
    expect(find.text('登录信息已失效'), findsNothing);
    expect(tester.takeException(), isNull);
  },
      variant: const TargetPlatformVariant(
          {TargetPlatform.iOS, TargetPlatform.android}));
}
