import 'dart:convert';
import 'dart:io';
import 'package:pub_semver/pub_semver.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:http/http.dart' as http;

class VersionService {
  static const project = 'VariantConst/Marchkov-Helper';
  static const repository = 'https://github.com/$project';
  static const releases = '$repository/releases/latest';
  static const website = 'https://shuttle.variantconst.com';
  static const _timeout = Duration(seconds: 10);

  static bool isNewer(String latest, String current) =>
      Version.parse(latest) > Version.parse(current);

  static String? androidVersion(Map<String, dynamic> release) {
    final tag = release['tag_name'];
    final assets = release['assets'];
    if (release['draft'] != false ||
        release['prerelease'] != false ||
        tag is! String ||
        !RegExp(r'^v\d+\.\d+\.\d+$').hasMatch(tag) ||
        assets is! List ||
        !assets.any((a) =>
            a is Map &&
            a['name'] == 'marchkov-helper-$tag.apk' &&
            a['state'] == 'uploaded')) {
      return null;
    }
    return tag.substring(1);
  }

  Future<String> getCurrentVersion() async {
    PackageInfo packageInfo = await PackageInfo.fromPlatform();
    return packageInfo.version;
  }

  Future<String?> getLatestVersion() async {
    try {
      final url = Platform.isAndroid
          ? 'https://api.github.com/repos/$project/releases/latest'
          : '$website/api/version';
      final response = await http.get(Uri.parse(url)).timeout(_timeout);
      if (response.statusCode != 200) return null;
      if (Platform.isAndroid) {
        return androidVersion(jsonDecode(utf8.decode(response.bodyBytes)));
      }
      return Version.parse(response.body.trim()).toString();
    } catch (e) {
      return null;
    }
  }

  static String updateURL(String version) => Platform.isAndroid
      ? '$repository/releases/tag/v${Version.parse(version)}'
      : Platform.isIOS
          ? 'https://apps.apple.com/cn/app/id6560109356'
          : website;
}
