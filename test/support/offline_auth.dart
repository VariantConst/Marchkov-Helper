import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:marchkov_helper/services/auth_service.dart';
import 'package:marchkov_helper/services/credential_storage.dart';

/// An in-memory script for AuthService. Never open sockets, read credentials,
/// save cookies, or record request bodies or query parameters.
class OfflineAuth extends Fake implements HttpClient {
  OfflineAuth(String testPublicKey)
      : responses = {
          'oauth.jsp': '',
          'isShowCode.do': {'success': false},
          'getPublicKey.do': {
            'success': true,
            'key': testPublicKey,
            'version': '1'
          },
          'isMobileAuthen.do': {'success': true, 'isMobileAuthen': false},
          'oauthlogin.do': {'success': true, 'token': 'fixture'},
          'cas-login': '',
          'list-page': {'e': 0},
        };

  final Map<String, Object> responses;
  final _jar = _CookieJar();
  final _store = _Storage();
  int closed = 0;

  int get cookieWrites => _jar.writes;
  bool get stored => _store.saved;
  set failSave(bool value) => _store.failSave = value;

  AuthService service({Duration timeout = const Duration(seconds: 15)}) {
    final auth = AuthService(
      client: MockClient((_) => fail('Unexpected request')),
      httpClientFactory: () => this,
      cookieJarFactory: () async => _jar,
      credentialStorage: _store,
      requestTimeout: timeout,
    );
    addTearDown(auth.dispose);
    return auth;
  }

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    final response = responses[url.pathSegments.last];
    if (response == null) fail('Unexpected request');
    if (response is Exception) throw response;
    return _Request(_Response(response));
  }

  @override
  void close({bool force = false}) {
    if (force) closed++;
  }
}

class _Request extends Fake implements HttpClientRequest {
  _Request(this.response);
  final _Response response;
  @override
  bool followRedirects = false;
  @override
  final headers = _Headers();
  @override
  final cookies = <Cookie>[];
  @override
  void write(Object? object) {}
  @override
  Future<HttpClientResponse> close() async => response;
}

class _Headers extends Fake implements HttpHeaders {
  _Headers({this.location});
  final String? location;
  @override
  ContentType? contentType;
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}
  @override
  String? value(String name) =>
      name == HttpHeaders.locationHeader ? location : null;
}

class _Response extends Fake implements HttpClientResponse {
  _Response(this.payload)
      : headers =
            _Headers(location: payload is Uri ? payload.toString() : null);
  final Object payload;
  @override
  final _Headers headers;
  @override
  final cookies = <Cookie>[];
  @override
  int get statusCode => payload is Uri
      ? 302
      : payload is int
          ? payload as int
          : 200;

  @override
  Stream<S> transform<S>(StreamTransformer<List<int>, S> transformer) {
    final body = payload is Uri ? '' : payload;
    final stream = body is Stream<List<int>>
        ? body
        : Stream<List<int>>.value(
            utf8.encode(body is String ? body : jsonEncode(body)));
    return stream.transform(transformer);
  }
}

class _CookieJar extends Fake implements PersistCookieJar {
  int writes = 0;
  @override
  Future<List<Cookie>> loadForRequest(Uri uri) async => [];
  @override
  Future<void> delete(Uri uri, [bool withDomainSharedCookie = false]) async {}
  @override
  Future<void> saveFromResponse(Uri uri, List<Cookie> cookies) async {
    writes++;
  }
}

class _Storage extends Fake implements CredentialStorage {
  bool saved = false;
  bool failSave = false;
  @override
  Future<void> save(String username, String password) async {
    if (failSave) throw StateError('PRIVATE_STORAGE_DETAILS');
    saved = true;
  }
}
