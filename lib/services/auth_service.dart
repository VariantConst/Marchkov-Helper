import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:encrypt/encrypt.dart' as encrypt;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:pointycastle/asymmetric/api.dart';

import '../models/auth_challenge.dart';
import '../models/auth_exception.dart';
import '../models/user.dart';
import '../utils/auth_diagnostics.dart';
import '../utils/iaaa_response_parser.dart';
import 'credential_storage.dart';

class AuthService extends ChangeNotifier {
  static const _userAgent =
      'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';
  static const _wprocRedirectUrl =
      'https://wproc.pku.edu.cn/site/login/cas-login'
      '?redirect_url=https%3A%2F%2Fwproc.pku.edu.cn%2Fv2%2Fsite%2Findex';

  static final _iaaaOrigin = Uri.parse('https://iaaa.pku.edu.cn');
  static final _wprocCookieUri =
      Uri.parse('https://wproc.pku.edu.cn/site/reservation/');
  static const _allowedAuthHosts = {
    'iaaa.pku.edu.cn',
    'wproc.pku.edu.cn',
  };
  static final _oauthPageUri = Uri.https(
    'iaaa.pku.edu.cn',
    '/iaaa/oauth.jsp',
    {
      'appID': 'wproc',
      'appName': '办事大厅预约版',
      'redirectUrl': _wprocRedirectUrl,
    },
  );

  final http.Client _client;
  final HttpClient Function() _httpClientFactory;
  final CredentialStorage _credentialStorage;
  final Duration _requestTimeout;
  final Future<PersistCookieJar> Function()? _cookieJarFactory;
  // Resolve the platform directory only once a caller can handle failures.
  late final Future<PersistCookieJar> _cookieJarFuture =
      _cookieJarFactory?.call() ?? _createCookieJar();

  User? _user;
  String _loginResponse = '';
  String _password = '';
  String? _preparedUsername;
  ({String pem, String version})? _preparedKey;
  AuthChallenge _preparedChallenge = const AuthChallenge.none();

  AuthService({
    http.Client? client,
    HttpClient Function()? httpClientFactory,
    Future<PersistCookieJar> Function()? cookieJarFactory,
    CredentialStorage? credentialStorage,
    Duration requestTimeout = const Duration(seconds: 15),
  })  : _requestTimeout = requestTimeout,
        _client = client ?? http.Client(),
        _httpClientFactory = httpClientFactory ?? HttpClient.new,
        _cookieJarFactory = cookieJarFactory,
        _credentialStorage = credentialStorage ?? CredentialStorage();

  Future<PersistCookieJar> _createCookieJar() async {
    final appDocDir = await getApplicationDocumentsDirectory();
    return PersistCookieJar(
      storage: FileStorage('${appDocDir.path}/.cookies/'),
    );
  }

  bool get isLoggedIn => _user != null;
  String get username => _user?.username ?? '';
  String get loginResponse => _loginResponse;
  String get password => _password;

  Future<String> get cookies async {
    final cookieJar = await _cookieJarFuture;
    final wprocCookies = await cookieJar.loadForRequest(_wprocCookieUri);
    return wprocCookies
        .map((cookie) => '${cookie.name}=${cookie.value}')
        .join('; ');
  }

  Future<AuthChallenge> prepareLogin(String username) async {
    final normalizedUsername = username.trim();
    if (normalizedUsername.isEmpty) {
      throw const AuthException.failure(AuthFailure.account);
    }

    _clearPreparedLogin();
    try {
      final cookieJar = await _cookieJarFuture;
      await cookieJar.delete(_iaaaOrigin, true);
    } catch (_) {
      throw const AuthException.failure(AuthFailure.storage);
    }

    HttpClient? httpClient;
    try {
      httpClient = _httpClientFactory();
      final page =
          await _send(httpClient, 'GET', _oauthPageUri, AuthStage.prepare);
      AuthStage.prepare.report(
          page.statusCode == 200 ? AuthResult.ok : AuthResult.failed,
          http: page.statusCode);
      if (page.statusCode >= 400) throw page.failure;

      final captchaResponse = await _getJson(
        httpClient,
        Uri.parse('https://iaaa.pku.edu.cn/iaaa/isShowCode.do'),
        AuthStage.captcha,
      );
      final needsCaptcha = parseIaaaFlag(captchaResponse['success']);
      if (needsCaptcha == null) {
        AuthStage.captcha
            .reportIaaa(AuthResult.invalidResponse, captchaResponse);
        throw const AuthException.failure(AuthFailure.iaaa);
      }
      AuthStage.captcha.reportIaaa(
          needsCaptcha ? AuthResult.required : AuthResult.none,
          captchaResponse);
      if (needsCaptcha) {
        throw const AuthException.failure(AuthFailure.captcha);
      }

      final publicKeyResponse = await _getJson(
        httpClient,
        Uri.parse('https://iaaa.pku.edu.cn/iaaa/getPublicKey.do'),
        AuthStage.publicKey,
      );
      final publicKey = parseIaaaKey(publicKeyResponse);
      if (publicKey == null) {
        AuthStage.publicKey.reportIaaa(AuthResult.failed, publicKeyResponse);
        throw const AuthException.failure(AuthFailure.iaaa);
      }
      AuthStage.publicKey.reportIaaa(AuthResult.ok, publicKeyResponse);

      final mobileAuthUri = Uri.https(
        'iaaa.pku.edu.cn',
        '/iaaa/isMobileAuthen.do',
        {
          'userName': normalizedUsername,
          'appId': 'wproc',
          '_rand': _requestNonce(),
        },
      );
      final mobileAuthResponse = await _getJson(
        httpClient,
        mobileAuthUri,
        AuthStage.challenge,
      );

      _preparedUsername = normalizedUsername;
      _preparedKey = publicKey;
      _preparedChallenge = checkChallenge(mobileAuthResponse);
      return _preparedChallenge;
    } catch (error) {
      _clearPreparedLogin();
      throw AuthException.fromError(error, fallback: AuthFailure.iaaa);
    } finally {
      httpClient?.close(force: true);
    }
  }

  @visibleForTesting
  static AuthChallenge checkChallenge(Map<String, dynamic> response) {
    final challenge = AuthChallenge.fromIaaaResponse(response);
    reportChallenge(response, challenge);
    if (!iaaaFlag(response['success'])) {
      throw AuthException.fromIaaaResponse(response);
    }
    // A malformed or unsupported challenge is distinct from an explicit
    // indication that no additional verification is needed.
    final mobile = parseIaaaFlag(response['isMobileAuthen']);
    if (mobile == null) throw const AuthException.failure(AuthFailure.iaaa);
    if (mobile && !challenge.requiresVerification) {
      throw const AuthException.failure(AuthFailure.unsupported);
    }
    return challenge;
  }

  Future<String> sendVerificationCode(String username) async {
    _ensurePreparedFor(username);
    if (_preparedChallenge.type != AuthVerificationType.sms) {
      throw const AuthException.failure(AuthFailure.expired);
    }

    HttpClient? httpClient;
    try {
      httpClient = _httpClientFactory();
      final uri = Uri.https(
        'iaaa.pku.edu.cn',
        '/iaaa/sendSMSCode.do',
        {
          'userName': username.trim(),
          'appId': 'wproc',
          '_rand': _requestNonce(),
        },
      );
      final json = await _getJson(httpClient, uri, AuthStage.sendCode);
      AuthStage.sendCode.reportIaaa(
          json['success'] == true ? AuthResult.ok : AuthResult.failed, json);
      if (json['success'] != true) {
        throw const AuthException.failure(AuthFailure.sendCode);
      }
      return _preparedChallenge.emailVerification ? '邮件验证码已发送' : '短信验证码已发送';
    } catch (error) {
      throw AuthException.fromError(error, fallback: AuthFailure.sendCode);
    } finally {
      httpClient?.close(force: true);
    }
  }

  Future<void> login(
    String username,
    String password, {
    AuthVerification? verification,
  }) async {
    final normalizedUsername = username.trim();
    if (_preparedUsername != normalizedUsername || _preparedKey == null) {
      await prepareLogin(normalizedUsername);
    }
    _validateVerification(verification);

    HttpClient? httpClient;
    try {
      httpClient = _httpClientFactory();
      final key = _preparedKey!;
      final String encryptedPassword;
      try {
        encryptedPassword = encryptPassword(password, key.pem);
      } catch (_) {
        AuthStage.encrypt.report(AuthResult.failed);
        rethrow;
      }
      AuthStage.encrypt.report(AuthResult.ok);
      final response = await _send(
        httpClient,
        'POST',
        Uri.parse('https://iaaa.pku.edu.cn/iaaa/oauthlogin.do'),
        AuthStage.iaaa,
        form: {
          'appid': 'wproc',
          'userName': normalizedUsername,
          'password': encryptedPassword,
          'keyVersion': key.version,
          'randCode': '',
          'smsCode': verification?.type == AuthVerificationType.sms
              ? verification!.code.trim()
              : '',
          'otpCode': verification?.type == AuthVerificationType.otp
              ? verification!.code.trim()
              : '',
          'remTrustChk': (verification?.rememberDevice ?? false).toString(),
          'redirUrl': _wprocRedirectUrl,
        },
      );
      final json = _decodeJson(response);
      final String token;
      try {
        token = requireIaaaToken(json);
      } on AuthException catch (error) {
        AuthStage.iaaa.report(
            json['success'] == true
                ? AuthResult.missingProof
                : AuthResult.rejected,
            http: response.statusCode,
            code: error.code);
        rethrow;
      }
      AuthStage.iaaa.report(AuthResult.ok, http: response.statusCode);

      try {
        await _fetchWprocCookies(httpClient, token);
        await _validateWprocSession(httpClient);
      } catch (error) {
        throw AuthException.fromError(error, fallback: AuthFailure.wproc);
      }

      try {
        await _saveCredentials(normalizedUsername, password);
      } catch (_) {
        AuthStage.save.report(AuthResult.failed);
        throw const AuthException.failure(AuthFailure.storage);
      }
      AuthStage.save.report(AuthResult.ok);
      _user = User(username: normalizedUsername, token: '');
      _password = password;
      _loginResponse = '登录成功';
      _clearPreparedLogin();
      notifyListeners();
    } catch (error) {
      throw AuthException.fromError(error, fallback: AuthFailure.iaaa);
    } finally {
      httpClient?.close(force: true);
    }
  }

  @visibleForTesting
  static String encryptPassword(String password, String publicKeyPem) {
    final parsedKey =
        encrypt.RSAKeyParser().parse(publicKeyPem) as RSAPublicKey;
    final encrypter = encrypt.Encrypter(
      encrypt.RSA(
        publicKey: parsedKey,
        encoding: encrypt.RSAEncoding.PKCS1,
      ),
    );
    return encrypter.encrypt(password).base64;
  }

  Future<void> _fetchWprocCookies(
    HttpClient httpClient,
    String token,
  ) async {
    var uri = Uri.https(
      'wproc.pku.edu.cn',
      '/site/login/cas-login',
      {
        'redirect_url': 'https://wproc.pku.edu.cn/v2/site/index',
        '_rand': _requestNonce(),
        'token': token,
      },
    );

    for (var redirectCount = 0; redirectCount < 5; redirectCount++) {
      // A WPROC redirect may lead back to IAAA. Attribute failures to
      // the destination of this request, not to the start of the chain.
      final stage =
          uri.host == _iaaaOrigin.host ? AuthStage.iaaa : AuthStage.exchange;
      final response = await _send(httpClient, 'GET', uri, stage);
      AuthStage.exchange.report(
          _isRedirect(response.statusCode)
              ? AuthResult.redirect
              : AuthResult.received,
          http: response.statusCode);
      if (response.statusCode >= 400) throw response.failure;
      if (!_isRedirect(response.statusCode) || response.location == null) {
        return;
      }
      uri = uri.resolve(response.location!);
    }
    throw const AuthException.failure(AuthFailure.wproc);
  }

  Future<void> _validateWprocSession(HttpClient httpClient) async {
    final now = DateTime.now();
    final date = '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    final uri = Uri.https(
      'wproc.pku.edu.cn',
      '/site/reservation/list-page',
      {
        'hall_id': '1',
        'time': date,
        'p': '1',
        'page_size': '0',
      },
    );
    final response = await _send(httpClient, 'GET', uri, AuthStage.wproc);
    final json = _decodeJson(response);
    if (!isSuccessfulWprocResponse(json)) {
      AuthStage.wproc.report(AuthResult.rejected,
          http: response.statusCode, code: json['e']);
      if (isExpiredWprocResponse(json)) {
        throw const AuthException.failure(AuthFailure.expired);
      }
      throw const AuthException.failure(AuthFailure.wproc);
    }
    AuthStage.wproc
        .report(AuthResult.ok, http: response.statusCode, code: json['e']);
  }

  Future<Map<String, dynamic>> _getJson(
    HttpClient httpClient,
    Uri uri,
    AuthStage stage,
  ) async {
    final response = await _send(httpClient, 'GET', uri, stage);
    return _decodeJson(response);
  }

  Map<String, dynamic> _decodeJson(_NetworkResponse response) {
    if (response.statusCode != HttpStatus.ok) {
      response.stage.report(AuthResult.failed, http: response.statusCode);
      throw response.failure;
    }
    try {
      return requireJsonObject(jsonDecode(response.body));
    } catch (_) {
      response.stage
          .report(AuthResult.invalidResponse, http: response.statusCode);
      throw AuthException.failure(response.stage.failure);
    }
  }

  Future<_NetworkResponse> _send(
    HttpClient httpClient,
    String method,
    Uri uri,
    AuthStage stage, {
    Map<String, String>? form,
  }) async {
    // One deadline for the whole request. Time out the current await rather
    // than a detached task that could later proceed to send or persist data.
    final clock = Stopwatch()..start();
    Future<T> step<T>(Future<T> Function() start) {
      final left = _requestTimeout - clock.elapsed;
      if (left <= Duration.zero) throw TimeoutException(null);
      return start().timeout(left);
    }

    int? status;
    try {
      if (uri.scheme != 'https' || !_allowedAuthHosts.contains(uri.host)) {
        throw AuthException.failure(stage.failure);
      }

      final request = await step(() => httpClient.openUrl(method, uri));
      request.followRedirects = false;
      request.headers.set(HttpHeaders.userAgentHeader, _userAgent);
      request.headers.set(
        HttpHeaders.acceptHeader,
        'application/json, text/javascript, */*; q=0.01',
      );
      final jar = await step(() => _cookieJarFuture);
      request.cookies.addAll(await step(() => jar.loadForRequest(uri)));

      if (form != null) {
        request.headers.contentType = ContentType(
            'application', 'x-www-form-urlencoded',
            charset: 'utf-8');
        request.write(Uri(queryParameters: form).query);
      }

      final response = await step(request.close);
      status = response.statusCode;
      final responseBody =
          await step(() => response.transform(utf8.decoder).join());
      await step(() => jar.saveFromResponse(uri, response.cookies));
      return _NetworkResponse(
        stage: stage,
        statusCode: response.statusCode,
        body: responseBody,
        location: response.headers.value(HttpHeaders.locationHeader),
      );
    } catch (error) {
      stage.report(
          switch (error) {
            SocketException() || TimeoutException() => AuthResult.network,
            HandshakeException() => AuthResult.tls,
            _ => AuthResult.failed,
          },
          http: status);
      throw AuthException.fromError(error, fallback: stage.failure);
    }
  }

  void _validateVerification(AuthVerification? verification) {
    if (!_preparedChallenge.requiresVerification) {
      return;
    }
    if (verification == null ||
        verification.type != _preparedChallenge.type ||
        verification.code.trim().isEmpty) {
      throw const AuthException.failure(AuthFailure.verification);
    }
  }

  void _ensurePreparedFor(String username) {
    if (_preparedUsername != username.trim() || _preparedKey == null) {
      throw const AuthException.failure(AuthFailure.expired);
    }
  }

  void _clearPreparedLogin() {
    _preparedUsername = null;
    _preparedKey = null;
    _preparedChallenge = const AuthChallenge.none();
  }

  static bool _isRedirect(int statusCode) =>
      statusCode == HttpStatus.movedPermanently ||
      statusCode == HttpStatus.found ||
      statusCode == HttpStatus.seeOther ||
      statusCode == HttpStatus.temporaryRedirect ||
      statusCode == HttpStatus.permanentRedirect;

  static String _requestNonce() =>
      DateTime.now().microsecondsSinceEpoch.toString();

  Future<void> logout() async {
    _user = null;
    _loginResponse = '';
    _password = '';
    _clearPreparedLogin();
    try {
      await _clearCredentials();
    } finally {
      await (await _cookieJarFuture).deleteAll();
      notifyListeners();
    }
  }

  Future<void> _saveCredentials(String username, String password) async {
    await _credentialStorage.save(username, password);
  }

  Future<void> _clearCredentials() async {
    await _credentialStorage.clear();
  }

  Future<void> loadUsername() async {
    final savedUsername = await _credentialStorage.readUsername();
    if (savedUsername != null) {
      _user = User(username: savedUsername, token: '');
      notifyListeners();
    }
  }

  Future<void> loadCredentials() async {
    final credentials = await _credentialStorage.readCredentials();
    if (credentials == null) {
      _password = '';
    } else {
      _user = User(username: credentials.username, token: '');
      _password = credentials.password;
      notifyListeners();
    }
  }

  Future<http.Response> get(Uri url) async {
    return _client.get(
      url,
      headers: {
        'Cookie': await cookies,
        'User-Agent': _userAgent,
      },
    );
  }

  @override
  void dispose() {
    _client.close();
    super.dispose();
  }
}

extension on AuthStage {
  AuthFailure get failure => switch (this) {
        AuthStage.exchange || AuthStage.wproc => AuthFailure.wproc,
        AuthStage.sendCode => AuthFailure.sendCode,
        _ => AuthFailure.iaaa,
      };
}

class _NetworkResponse {
  final AuthStage stage;
  final int statusCode;
  final String body;
  final String? location;

  AuthException get failure =>
      AuthException.failure(statusCode == HttpStatus.requestTimeout ||
              statusCode == HttpStatus.gatewayTimeout
          ? stage.failure.connectionIssue
          : stage.failure);

  const _NetworkResponse({
    required this.stage,
    required this.statusCode,
    required this.body,
    required this.location,
  });
}
