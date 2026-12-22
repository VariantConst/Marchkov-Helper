import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/auth_exception.dart';
import '../providers/auth_provider.dart';
import '../utils/iaaa_response_parser.dart';

typedef WprocResponse = ({String body, Map<String, dynamic> data});

/// Only the authenticated shuttle endpoints use this client. Authentication
/// itself must never recurse here when validating a newly issued cookie.
class WprocClient {
  WprocClient(this._auth);
  final AuthProvider _auth;

  Future<WprocResponse> get(Uri uri) {
    final session = _auth.sessionId;
    return _request(() async {
      final cookies = await _auth.getLatestCookies();
      if (!_auth.isLoggedIn || _auth.sessionId != session) {
        throw const AuthException.failure(AuthFailure.expired);
      }
      return _auth.readClient.get(uri,
          headers: {'Cookie': cookies}).timeout(const Duration(seconds: 15));
    }, readOnly: true);
  }

  Future<Map<String, dynamic>> submit(
      Future<http.Response> Function() send) async {
    final response = await _request(send, readOnly: false);
    return response.data;
  }

  Future<WprocResponse> _request(Future<http.Response> Function() send,
      {required bool readOnly}) async {
    final session = _auth.sessionId;
    for (var attempt = 0; attempt < 2; attempt++) {
      final revision = _auth.cookieRevision;
      final response = await send();
      if (_auth.sessionId != session || !_auth.isLoggedIn) {
        throw const AuthException.failure(AuthFailure.expired);
      }
      if (response.statusCode != 200) {
        throw Exception('请求失败，状态码: ${response.statusCode}');
      }
      final body = response.body;
      final data = requireJsonObject(jsonDecode(body));
      if (!isExpiredWprocResponse(data)) {
        return (body: body, data: data);
      }

      await _auth.recoverSession(session, revision, retried: attempt > 0);
      if (!readOnly) {
        // The original POST may already have taken effect. Let the caller
        // reconcile against live reservations instead of repeating it.
        throw StateError('登录状态已更新，请先刷新并核对预约');
      }
    }
    throw const AuthException.failure(AuthFailure.expired);
  }
}
