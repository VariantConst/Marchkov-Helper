import '../models/auth_exception.dart';

Map<String, dynamic> requireJsonObject(dynamic decoded, [String? _]) {
  if (decoded is Map<String, dynamic>) {
    return decoded;
  }
  if (decoded is Map && decoded.keys.every((key) => key is String)) {
    return Map<String, dynamic>.from(decoded);
  }
  throw const AuthException.failure(AuthFailure.unknown);
}

({String pem, String version})? parseIaaaKey(Map<String, dynamic> json) {
  final pem = json['key'];
  final version = json['version'];
  if (json['success'] != true ||
      pem is! String ||
      pem.trim().isEmpty ||
      version is! String ||
      version.trim().isEmpty) {
    return null;
  }
  return (pem: pem, version: version);
}

String requireIaaaToken(Map<String, dynamic> json) {
  final token = json['token'];
  if (json['success'] == true && token is String && token.trim().isNotEmpty) {
    return token;
  }
  throw AuthException.fromIaaaResponse(json);
}

bool isSuccessfulWprocResponse(Map<String, dynamic> json) {
  final errorCode = json['e'];
  return errorCode == 0 || errorCode == '0';
}

bool isExpiredWprocResponse(Map<String, dynamic> json) =>
    json['e'] == 10042 || json['e'] == '10042';
