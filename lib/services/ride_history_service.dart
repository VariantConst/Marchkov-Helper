import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/ride_info.dart';
import '../providers/auth_provider.dart';
import '../utils/iaaa_response_parser.dart';

class RideHistoryService {
  final AuthProvider _authProvider;

  RideHistoryService(this._authProvider);

  Future<List<RideInfo>> getRideHistory() async {
    // 检查用户是否已登录
    if (!_authProvider.isLoggedIn) {
      throw Exception('未找到用户凭证');
    }

    final account = _authProvider.username;
    var ended = false;
    void observeSession() {
      if (!_authProvider.isLoggedIn || _authProvider.username != account) {
        ended = true;
      }
    }

    // Sign-out invalidates the session before clearing local caches.
    // Observe both the provider and the persisted flag. Once ended, even a
    // subsequent sign-in to the same account must not revive this fetch.
    _authProvider.addListener(observeSession);
    try {
      final prefs = await SharedPreferences.getInstance();
      bool current() =>
          !ended &&
          _authProvider.isLoggedIn &&
          _authProvider.username == account &&
          prefs.getBool('isLoggedIn') == true;
      if (!current()) return [];
      return await _loadHistory(prefs, current);
    } finally {
      _authProvider.removeListener(observeSession);
    }
  }

  Future<List<RideInfo>> _loadHistory(
      SharedPreferences prefs, bool Function() current) async {
    // 获取缓存的预约历史
    final cachedHistory = _getCachedRideHistory(prefs);
    final lastFetchDate =
        cachedHistory?.lastFetchDate ?? DateTime.fromMillisecondsSinceEpoch(0);
    final cachedRides = cachedHistory?.rides ?? [];

    // 计算需要获取的日期范围，使用北京时间
    final dateFormat = DateFormat('yyyy-MM-dd');
    final today = DateTime.now();
    final startDate = lastFetchDate.subtract(Duration(days: 1));
    final endDate = today;

    // 构建URL，只请求 status=4 和 status=5 的信息
    final dateStringStart = dateFormat.format(startDate);
    final dateStringEnd = dateFormat.format(endDate);
    final urlStrings = [
      'https://wproc.pku.edu.cn/site/reservation/my-list-time?p=1&page_size=0&status=4&sort_time=true&sort=desc&date_sta=$dateStringStart&date_end=$dateStringEnd',
      'https://wproc.pku.edu.cn/site/reservation/my-list-time?p=1&page_size=0&status=5&sort_time=true&sort=desc&date_sta=$dateStringStart&date_end=$dateStringEnd',
    ];

    // 发起请求获取新的预约历史
    List<RideInfo> allNewRides = [];
    for (String url in urlStrings) {
      final rides = await _fetchRideHistory(url);
      if (!current()) return [];
      allNewRides.addAll(rides);
    }

    // 合并新旧数据
    final mergedRides = _mergeRides(cachedRides, allNewRides, lastFetchDate);

    // 更新缓存
    // Keep the final check and the preference write in the same event turn.
    if (!current()) return [];
    await _updateCachedRideHistory(prefs, mergedRides, today);

    return current() ? mergedRides : [];
  }

  Future<List<RideInfo>> _fetchRideHistory(String url) async {
    final response = await http.get(
      Uri.parse(url),
      headers: {
        'Cookie': await _authProvider.getLatestCookies(),
      },
    );

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      if (isSuccessfulWprocResponse(data)) {
        List<dynamic> rideData = data['d']['data'];
        return rideData.map((ride) {
          return RideInfo.fromJson(ride);
        }).toList();
      } else {
        throw Exception(data['m']);
      }
    } else {
      throw Exception('请求失败, 状态码: ${response.statusCode}');
    }
  }

  CachedRideHistory? _getCachedRideHistory(SharedPreferences prefs) {
    final data = prefs.getString('cachedRideHistory');
    if (data != null) {
      return CachedRideHistory.fromJson(json.decode(data));
    }
    return null;
  }

  Future<void> _updateCachedRideHistory(SharedPreferences prefs,
      List<RideInfo> rides, DateTime lastFetchDate) async {
    final cachedHistory =
        CachedRideHistory(lastFetchDate: lastFetchDate, rides: rides);
    await prefs.setString(
        'cachedRideHistory', json.encode(cachedHistory.toJson()));
  }

  List<RideInfo> _mergeRides(List<RideInfo> cachedRides,
      List<RideInfo> newRides, DateTime lastFetchDate) {
    // 使用字符串比较避免日期解析错误
    final lastFetchTimeString =
        DateFormat('yyyy-MM-dd HH:mm:ss').format(lastFetchDate);

    // 过滤掉缓存中在 lastFetchDate 之后的记录
    final filteredCachedRides = cachedRides.where((ride) {
      return ride.appointmentTime.compareTo(lastFetchTimeString) < 0;
    }).toList();

    // 创建一个 Map 以便合并
    final Map<int, RideInfo> mergedRidesMap = {
      for (var ride in filteredCachedRides) ride.id: ride
    };

    for (var newRide in newRides) {
      mergedRidesMap[newRide.id] = newRide;
    }

    // 将 Map 转换为 List 并按预约时间降序排序
    final mergedRides = mergedRidesMap.values.toList();
    mergedRides.sort((a, b) => b.appointmentTime.compareTo(a.appointmentTime));

    return mergedRides;
  }
}
