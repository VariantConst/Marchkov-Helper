import 'auth_exception.dart';

/// The UI never needs the original exception, server text, or an error code.
class LoginFeedback {
  final String title;
  final String message;
  final AuthFailure _failure;

  LoginFeedback._(this._failure)
      : title = _failure.title,
        message = _failure.message;

  factory LoginFeedback.fromError(Object error) =>
      LoginFeedback._(AuthException.fromError(error).failure);

  factory LoginFeedback.sendingCode(Object error) => LoginFeedback._(
      AuthException.fromError(error, fallback: AuthFailure.sendCode).failure);

  bool get credentials => _failure == AuthFailure.credentials;
}
