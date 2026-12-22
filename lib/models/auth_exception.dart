import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

const _networkHelp = '请尝试连接校园网。如果正在使用 VPN 或代理，请暂时关闭后重试。';

/// Only copy chosen by the app can cross the sign-in boundary. A service
/// message can contain user data even when the response looks like plain text.
enum AuthFailure {
  credentials('账号或密码错误', '请核对账号，并检查密码的大小写。', 'E01'),
  savedCredentials('登录信息已失效', '请使用最新的 ITS 密码重新登录。'),
  account('账号校验未通过', '请核对账号是否与登录北大统一认证（IAAA）网页时使用的账号一致。', 'E07'),
  captcha('需要图形验证码', '请先在浏览器中登录北大统一认证（IAAA），完成图形验证后再回到这里登录。', 'E03'),
  code('验证码错误或已过期', '请使用最近收到的短信或邮件验证码。如果已过期，请重新获取。', 'E04'),
  otp('手机令牌错误或已过期', '请打开手机令牌，使用当前显示的动态验证码重新登录。', 'E05'),
  verification('需要完成身份验证', '请重新登录，按北大统一认证（IAAA）的提示完成验证。'),
  unsupported('需要其他验证方式', '请在浏览器中登录北大统一认证（IAAA），完成身份验证后再重试。'),
  expired('本次登录已失效', '请返回登录页，重新登录并完成验证。'),
  sendCode('验证码发送失败', '请稍后重新获取。若仍未收到，请在北大统一认证（IAAA）中检查绑定的手机或邮箱。'),
  codeNetwork(
      '未能确认验证码是否已发送', '暂时无法连接北大统一认证（IAAA）。$_networkHelp 如果已收到验证码，可直接输入。'),
  iaaa('北大统一认证（IAAA）未完成', '请稍后重试。如果仍无法登录，请在浏览器中尝试登录北大统一认证。'),
  wproc('北大办事大厅（WPROC）登录未完成', '请稍后重试，或在浏览器中打开北大办事大厅，查看班车预约服务能否正常使用。'),
  network('网络连接不畅', _networkHelp),
  iaaaNetwork('无法连接北大统一认证（IAAA）', _networkHelp),
  wprocNetwork('无法连接北大办事大厅（WPROC）', _networkHelp),
  storage('无法保存登录信息', '请检查设备的可用存储空间，稍后重新登录。'),
  unknown('登录未完成', '请稍后重试。如果问题持续，请尝试在浏览器中登录北大办事大厅。');

  const AuthFailure(this.title, this.message, [this.iaaaCode]);
  final String title;
  final String message;
  final String? iaaaCode;

  static AuthFailure fromCode(Object? code, AuthFailure fallback) {
    if (code is String) {
      for (final failure in values) {
        if (failure.iaaaCode == code) return failure;
      }
    }
    return fallback;
  }

  AuthFailure get connectionIssue => switch (this) {
        iaaa => iaaaNetwork,
        wproc => wprocNetwork,
        sendCode => codeNetwork,
        _ => network,
      };
}

final class AuthException implements Exception {
  final AuthFailure? _failure;
  final String? _legacyCode;

  const AuthException.failure(AuthFailure failure)
      : _failure = failure,
        _legacyCode = null;

  // Preserve callers of the old constructor without storing or displaying
  // their free-form message. Only documented codes have a public meaning.
  const AuthException(String _, {String? code})
      : _failure = null,
        _legacyCode = code;

  AuthFailure get failure =>
      _failure ?? AuthFailure.fromCode(_legacyCode, AuthFailure.unknown);
  String? get code => failure.iaaaCode;
  String get message => failure.title;

  factory AuthException.fromIaaaResponse(Map<String, dynamic> json) {
    final errors = json['errors'];
    final code = errors is Map ? errors['code'] : null;
    return AuthException.failure(AuthFailure.fromCode(code, AuthFailure.iaaa));
  }

  factory AuthException.fromError(Object error,
      {AuthFailure fallback = AuthFailure.unknown}) {
    if (error is AuthException && error.failure != AuthFailure.unknown) {
      return error;
    }
    if (error is SocketException ||
        error is TimeoutException ||
        error is TlsException ||
        error is HttpException ||
        error is http.ClientException) {
      return AuthException.failure(fallback.connectionIssue);
    }
    return AuthException.failure(fallback);
  }

  @override
  String toString() => message;
}
