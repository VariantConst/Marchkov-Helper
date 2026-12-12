import 'package:flutter/foundation.dart';

import '../models/auth_challenge.dart';

enum AuthStage {
  prepare,
  captcha,
  publicKey,
  challenge,
  sendCode,
  encrypt,
  iaaa,
  exchange,
  wproc,
  save;

  // Only called after the HTTP 200 and JSON object checks.
  void reportIaaa(AuthResult result, Map<String, dynamic> json) {
    if (!kDebugMode) return;
    final errors = json['errors'];
    report(result, http: 200, code: errors is Map ? errors['code'] : null);
  }

  void report(AuthResult result, {int? http, Object? code}) {
    if (!kDebugMode) return;
    // Only protocol constants can cross the logging boundary.
    final safeCode = switch (code) {
      null => '-',
      'E01' || 'E03' || 'E04' || 'E05' || 'E07' => code,
      0 || '0' => '0',
      10042 || '10042' => '10042',
      _ => 'other',
    };
    final status = http != null && http >= 100 && http <= 599 ? http : '-';
    debugPrint('MH_AUTH stage=$name result=${result.name} '
        'http=$status code=$safeCode');
  }
}

enum AuthResult {
  ok,
  failed,
  received,
  invalidResponse,
  required,
  none,
  sms,
  email,
  otp,
  unsupported,
  lookupFailed,
  missingProof,
  rejected,
  redirect,
  network,
  tls,
}

void reportChallenge(Map<String, dynamic> json, AuthChallenge challenge) {
  if (!kDebugMode) return;
  final result = switch (challenge.type) {
    AuthVerificationType.sms =>
      challenge.emailVerification ? AuthResult.email : AuthResult.sms,
    AuthVerificationType.otp => AuthResult.otp,
    AuthVerificationType.none when !iaaaFlag(json['success']) =>
      AuthResult.lookupFailed,
    AuthVerificationType.none when iaaaFlag(json['isMobileAuthen']) =>
      AuthResult.unsupported,
    AuthVerificationType.none => switch (json['isMobileAuthen']) {
        false || 0 || '0' => AuthResult.none,
        String flag when flag.toLowerCase() == 'false' => AuthResult.none,
        _ => AuthResult.invalidResponse,
      },
  };
  AuthStage.challenge.reportIaaa(result, json);
}
