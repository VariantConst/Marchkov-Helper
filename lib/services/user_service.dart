import 'wproc_client.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/auth_provider.dart';
import '../utils/iaaa_response_parser.dart';

class UserService {
  final AuthProvider authProvider;

  UserService(this.authProvider);

  Future<Map<String, String>> fetchUserInfo() async {
    final owner = authProvider.username;
    final session = authProvider.sessionId;
    bool sameAccount() =>
        authProvider.isLoggedIn &&
        authProvider.username == owner &&
        authProvider.sessionId == session;
    final prefs = await SharedPreferences.getInstance();
    if (!sameAccount()) return const {};
    final name = prefs.getString('name');
    final studentId = prefs.getString('studentId');
    final college = prefs.getString('college');

    if (name != null && studentId != null && college != null) {
      return {
        'name': name,
        'studentId': studentId,
        'college': college,
      };
    }

    final WprocResponse response;
    try {
      response = await WprocClient(authProvider).get(Uri.parse(
          'https://wproc.pku.edu.cn/site/reservation/get-sign-qrcode?type=1&resource_id=7&text=22:00'));
    } catch (_) {
      if (!sameAccount()) return const {};
      rethrow;
    }

    // A successful response for a signed-out account must not repopulate the
    // next user's profile. Start all writes before yielding to another event.
    if (!sameAccount()) return const {};
    final data = response.data;
    if (isSuccessfulWprocResponse(data)) {
      final userInfo = data['d']['name'].split('\r\n');
      // 显式指定 result 的类型
      final Map<String, String> result = {
        'name': userInfo[0],
        'studentId': userInfo[1],
        'college': userInfo[2],
      };

      await Future.wait([
        for (final entry in result.entries)
          prefs.setString(entry.key, entry.value),
      ]);

      return result;
    }
    throw Exception('获取用户信息失败');
  }
}
