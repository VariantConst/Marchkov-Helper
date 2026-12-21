import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/auth_provider.dart';
import '../utils/iaaa_response_parser.dart';

class UserService {
  final AuthProvider authProvider;

  UserService(this.authProvider);

  Future<Map<String, String>> fetchUserInfo() async {
    final owner = authProvider.username;
    bool sameAccount() =>
        authProvider.isLoggedIn && authProvider.username == owner;
    final prefs = await SharedPreferences.getInstance();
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

    // 如果本地没有数据，则从网络获取
    if (!sameAccount()) return const {};
    final cookies = await authProvider.getLatestCookies();
    if (!sameAccount()) return const {};
    final response = await http.get(
      Uri.parse(
          'https://wproc.pku.edu.cn/site/reservation/get-sign-qrcode?type=1&resource_id=7&text=22:00'),
      headers: {
        'Cookie': cookies,
      },
    );

    // A successful response for a signed-out account must not repopulate the
    // next user's profile. Start all writes before yielding to another event.
    if (!sameAccount()) return const {};
    if (response.statusCode == 200) {
      final data = json.decode(response.body);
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
    }
    throw Exception('获取用户信息失败');
  }
}
