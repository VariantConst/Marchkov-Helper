import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/auth_challenge.dart';
import '../models/auth_exception.dart';
import '../models/user.dart';
import '../repositories/auth_repository.dart';

class AuthProvider with ChangeNotifier {
  AuthProvider({AuthRepository? repository})
      : _authRepository = repository ?? AuthRepository();

  final AuthRepository _authRepository;
  static const _lastRefreshKey = 'lastCookieRefreshDate';
  User? _user;
  String _loginResponse = '';
  String _cookies = '';

  // A refresh renews the cookie without changing the account session. A
  // sign-out followed by the same username is still a different session.
  int _sessionId = 0;
  int _cookieRevision = 0;
  int _expirationCount = 0;
  AuthFailure? _expirationReason;
  Future<void>? _refresh;
  http.Client? _readClient;
  Future<String>? _cookieRead;
  late Future<void> _pending = Future.value();

  // Reuse idle HTTPS connections between the timetable, personal list and
  // codes. Mutations have their own bounded client and are never replayed.
  http.Client get readClient => _readClient ??= http.Client();

  void _closeReads() {
    _readClient?.close();
    _readClient = null;
    _cookieRead = null;
  }

  @override
  void dispose() {
    _closeReads();
    super.dispose();
  }

  bool get isLoggedIn => _user != null;
  String get username => _user?.username ?? '';
  String get loginResponse => _loginResponse;
  String get cookies => _cookies;
  String get password => isLoggedIn ? _authRepository.password : '';
  int get sessionId => _sessionId;
  int get cookieRevision => _cookieRevision;
  int get expirationCount => _expirationCount;
  AuthFailure? get expirationReason => _expirationReason;

  // AuthService writes cookies and secure storage during login. Queue cleanup
  // behind any in-flight writer and before the next interactive sign-in.
  Future<T> _serialize<T>(Future<T> Function() run) {
    final result = _pending.then((_) => run());
    _pending = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<AuthChallenge> prepareLogin(String username) =>
      _serialize(() => _authRepository.prepareLogin(username));

  Future<String> sendVerificationCode(String username) =>
      _authRepository.sendVerificationCode(username);

  Future<void> login(String username, String password,
      {AuthVerification? verification}) {
    final session = _sessionId;
    return _serialize(() => _signIn(session, username.trim(), password,
        verification: verification, refreshing: false));
  }

  void _checkSession(int session) {
    if (session != _sessionId) {
      throw const AuthException.failure(AuthFailure.expired);
    }
  }

  Future<void> _signIn(int session, String account, String password,
      {AuthVerification? verification, required bool refreshing}) async {
    _checkSession(session);
    await _authRepository.login(account, password, verification: verification);
    _checkSession(session);
    final fresh = await _authRepository.cookies;
    final prefs = await SharedPreferences.getInstance();
    _checkSession(session);
    await prefs.setString(_lastRefreshKey, DateTime.now().toIso8601String());
    if (!refreshing) await prefs.setBool('isLoggedIn', true);
    _checkSession(session);
    _cookies = fresh;
    _cookieRead = null;
    _cookieRevision++;
    _loginResponse = _authRepository.loginResponse;
    if (!refreshing) {
      _sessionId++;
      _expirationReason = null;
      _user = User(username: account, token: '');
      notifyListeners();
    }
  }

  Future<void> logout() => _endSession();

  Future<void> _endSession([AuthFailure? reason]) {
    _sessionId++;
    _closeReads();
    _user = null;
    _loginResponse = '';
    _cookies = '';
    _refresh = null;
    _expirationReason = reason;
    if (reason != null) _expirationCount++;
    final cleanup = _serialize(() async {
      await Future.wait([_authRepository.logout(), _clearAccountData()]);
    });
    // Stop reads, writes and cache updates immediately, even if the platform
    // takes time to clear the keychain or a previous login is still finishing.
    notifyListeners();
    return cleanup;
  }

  Future<void> _clearAccountData() async {
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      for (final key in const [
        'isLoggedIn',
        _lastRefreshKey,
        'username',
        'password',
        'name',
        'studentId',
        'college',
        'selectedEmoji',
        'cachedRideHistory',
        'cachedReservedBuses',
        'lastDauSentDate',
        'selected_time_range',
        'isBrightnessEnhanced',
      ])
        prefs.remove(key),
    ]);
  }

  Future<bool> checkLoginState() async {
    if (_expirationReason != null) return false;
    final session = _sessionId;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('isLoggedIn') != true) return false;
    await _authRepository.loadUsername();
    final account = _authRepository.username;
    final saved = await _authRepository.cookies;
    if (session != _sessionId) return isLoggedIn;
    if (account.trim().isEmpty || saved.isEmpty) {
      await _endSession(AuthFailure.expired);
      return false;
    }
    _user = User(username: account, token: '');
    _cookies = saved;
    notifyListeners();
    return true;
  }

  Future<String> getLatestCookies() {
    final pending = _cookieRead;
    if (pending != null) return pending;
    late final Future<String> read;
    read = _loadCookies().whenComplete(() {
      if (identical(read, _cookieRead)) _cookieRead = null;
    });
    return _cookieRead = read;
  }

  Future<String> _loadCookies() async {
    final session = _sessionId;
    final revision = _cookieRevision;
    if (!isLoggedIn) throw const AuthException.failure(AuthFailure.expired);
    final value = await _authRepository.cookies;
    _checkSession(session);
    if (revision == _cookieRevision) _cookies = value;
    return _cookies;
  }

  Future<bool> silentlyRefreshCookie() async {
    final session = _sessionId;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!isLoggedIn || session != _sessionId) return false;
      final last = DateTime.tryParse(prefs.getString(_lastRefreshKey) ?? '');
      final today = DateTime.now();
      if (last?.year == today.year &&
          last?.month == today.month &&
          last?.day == today.day) {
        return true;
      }
      await reloginWithSavedCredentials();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> reloginWithSavedCredentials() {
    final session = _sessionId;
    return _refresh ??= _refreshSaved(session).whenComplete(() {
      if (session == _sessionId) _refresh = null;
    });
  }

  Future<void> _refreshSaved(int session) async {
    try {
      await _serialize(() async {
        _checkSession(session);
        if (!isLoggedIn) throw const AuthException.failure(AuthFailure.expired);
        await _authRepository.loadCredentials();
        _checkSession(session);
        final password = _authRepository.password;
        if (_authRepository.username != username || password.isEmpty) {
          throw const AuthException.failure(AuthFailure.savedCredentials);
        }
        await _signIn(session, username, password, refreshing: true);
      });
    } on AuthException catch (error) {
      // Only a rejection of saved credentials can invalidate a live login.
      // A typo on the login form or a transient network failure cannot.
      if (session == _sessionId &&
          isLoggedIn &&
          (error.failure == AuthFailure.credentials ||
              error.failure == AuthFailure.account ||
              error.failure == AuthFailure.savedCredentials)) {
        await _endSession(AuthFailure.savedCredentials);
      }
      rethrow;
    }
  }

  /// A confirmed WProc rejection bypasses the daily refresh interval. A
  /// response from an older cookie must never invalidate its replacement.
  Future<void> recoverSession(int session, int revision,
      {required bool retried}) async {
    _checkSession(session);
    if (revision != _cookieRevision) return;
    if (retried) {
      await _endSession(AuthFailure.expired);
      throw const AuthException.failure(AuthFailure.expired);
    }
    try {
      await reloginWithSavedCredentials();
      _checkSession(session);
    } on AuthException catch (error) {
      // When WProc has already signed out, a challenge must be completed
      // interactively. A daily background check alone does not imply this.
      if (session == _sessionId &&
          (error.failure == AuthFailure.expired ||
              error.failure == AuthFailure.verification ||
              error.failure == AuthFailure.captcha ||
              error.failure == AuthFailure.unsupported)) {
        await _endSession(error.failure);
      }
      rethrow;
    }
  }
}
