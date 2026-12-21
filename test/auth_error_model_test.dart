import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:marchkov_helper/models/auth_exception.dart';
import 'package:marchkov_helper/models/login_feedback.dart';
import 'package:marchkov_helper/utils/iaaa_response_parser.dart';

class _OpaqueError {
  @override
  String toString() => throw StateError('Do not inspect this exception');
}

void main() {
  test('only recognized IAAA codes select account and verification messages',
      () {
    for (final pair in {
      'E01': AuthFailure.credentials,
      'E03': AuthFailure.captcha,
      'E04': AuthFailure.code,
      'E05': AuthFailure.otp,
      'E07': AuthFailure.account,
      'E01\nPRIVATE': AuthFailure.iaaa,
      'PRIVATE': AuthFailure.iaaa,
    }.entries) {
      final exception = AuthException.fromIaaaResponse({
        'errors': {'code': pair.key, 'msg': 'PRIVATE'},
        'message': 'PRIVATE'
      });
      final feedback = LoginFeedback.fromError(exception);
      expect(exception.failure, pair.value);
      expect(feedback.credentials, pair.value == AuthFailure.credentials);
      expect(feedback.title, pair.value.title);
      expect(feedback.message, pair.value.message);
      expect(
          '${exception.code} $exception ${feedback.title} ${feedback.message}',
          isNot(contains('PRIVATE')));
    }
  });

  test('unknown errors are never rendered or parsed as server responses', () {
    for (final error in [
      _OpaqueError(),
      const AuthException('PRIVATE', code: 'PRIVATE'),
      const FormatException('PRIVATE E01'),
      StateError('PRIVATE'),
      'E01',
      {'code': 'E01', 'msg': 'PRIVATE'},
    ]) {
      final feedback = LoginFeedback.fromError(error);
      expect(feedback.credentials, isFalse);
      expect(feedback.title, AuthFailure.unknown.title);
      expect(feedback.message, AuthFailure.unknown.message);
    }
    expect(
        LoginFeedback.fromError(const AuthException('PRIVATE', code: 'E01'))
            .credentials,
        isTrue);
    expect(
        () => requireJsonObject(['PRIVATE'], 'PRIVATE'),
        throwsA(isA<AuthException>().having(
            (e) => e.message, 'safe title', AuthFailure.unknown.title)));
  });

  test('connection advice is fixed and identifies the failed service', () {
    for (final error in [
      const SocketException('PRIVATE'),
      const HandshakeException('PRIVATE'),
      const HttpException('PRIVATE'),
      http.ClientException('PRIVATE'),
      TimeoutException('PRIVATE'),
    ]) {
      expect(LoginFeedback.fromError(error).title, AuthFailure.network.title);
      for (final pair in {
        AuthFailure.iaaa: 'IAAA',
        AuthFailure.wproc: 'WPROC',
        AuthFailure.sendCode: '验证码',
      }.entries) {
        final feedback = LoginFeedback.fromError(
            AuthException.fromError(error, fallback: pair.key));
        expect(feedback.title, contains(pair.value));
        expect(feedback.message,
            allOf(contains('校园网'), contains('VPN'), contains('代理')));
        expect('${feedback.title} ${feedback.message}',
            isNot(contains('PRIVATE')));
        expect(feedback.credentials, isFalse);
      }
    }
  });
}
