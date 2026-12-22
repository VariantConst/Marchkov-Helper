import 'dart:convert';

import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/ride_info.dart';
import '../providers/auth_provider.dart';
import '../utils/iaaa_response_parser.dart';
import 'wproc_client.dart';

typedef _Login = ({String account, int session});

class _HistoryRequest {
  _HistoryRequest(this.login);
  final _Login login;
  late final Future<List<RideInfo>> result;
}

class RideHistoryService {
  // The boarding and history pages use separate service instances. Retain a
  // shared request only for the lifetime of this login and this fetch.
  static final _pending = Expando<_HistoryRequest>();
  static const _cacheKey = 'cachedRideHistory';

  final AuthProvider _authProvider;
  RideHistoryService(this._authProvider);

  _Login get _login =>
      (account: _authProvider.username, session: _authProvider.sessionId);

  bool _active(_Login login) =>
      login.account.isNotEmpty && _authProvider.isLoggedIn && _login == login;

  bool _current(_Login login, SharedPreferences prefs) =>
      _active(login) &&
      prefs.get('isLoggedIn') == true &&
      (prefs.get('username') == null || prefs.get('username') == login.account);

  /// Local ordering hint only. Never wait for the network or mutate the cache.
  Future<List<RideInfo>> cachedRideHistory() async {
    final login = _login;
    if (!_active(login)) return const [];
    final prefs = await SharedPreferences.getInstance();
    if (!_current(login, prefs)) return const [];
    return _getCachedRideHistory(prefs, login.account)?.rides ?? const [];
  }

  Future<List<RideInfo>> getRideHistory() {
    final login = _login;
    if (!_active(login)) return Future.error(Exception('未找到用户凭证'));
    final previous = _pending[_authProvider];
    if (previous != null && previous.login == login) return previous.result;

    final request = _HistoryRequest(login);
    _pending[_authProvider] = request;
    void clear() {
      if (_pending[_authProvider] == request) _pending[_authProvider] = null;
    }

    void observeSession() {
      if (!_active(login)) clear();
    }

    _authProvider.addListener(observeSession);
    request.result = _fetch(request).whenComplete(() {
      _authProvider.removeListener(observeSession);
      clear();
    });
    return request.result;
  }

  Future<List<RideInfo>> _fetch(_HistoryRequest request) async {
    final prefs = await SharedPreferences.getInstance();
    bool current() =>
        _pending[_authProvider] == request && _current(request.login, prefs);
    if (!current()) return const [];
    final account = request.login.account;
    final cached = _getCachedRideHistory(prefs, account);
    final lastFetch =
        cached?.lastFetchDate ?? DateTime.fromMillisecondsSinceEpoch(0);
    final format = DateFormat('yyyy-MM-dd');
    final today = DateTime.now();
    final start = format.format(lastFetch.subtract(const Duration(days: 1)));
    final end = format.format(today);
    try {
      // Preserve the status merge order even if the responses arrive in reverse.
      final pages = await Future.wait([
        for (final status in [4, 5])
          _fetchRideHistory(
            'https://wproc.pku.edu.cn/site/reservation/my-list-time?p=1&page_size=0&status=$status&sort_time=true&sort=desc&date_sta=$start&date_end=$end',
          ),
      ]);
      if (!current()) return const [];
      final merged = _mergeRides(
          cached?.rides ?? const [], pages.expand((p) => p), lastFetch);
      // Keep the session check and preference mutation in the same event turn.
      final history = CachedRideHistory(lastFetchDate: today, rides: merged);
      await prefs.setString(
          _cacheKey,
          jsonEncode({
            'owner': account,
            ...history.toJson(),
          }));
      return current() ? merged : const [];
    } catch (_) {
      if (!current()) return const [];
      rethrow;
    }
  }

  Future<List<RideInfo>> _fetchRideHistory(String url) async {
    final data = (await WprocClient(_authProvider).get(Uri.parse(url))).data;
    if (!isSuccessfulWprocResponse(data)) throw Exception(data['m']);
    final rideData = data['d']['data'] as List;
    return rideData.map((ride) => RideInfo.fromJson(ride)).toList();
  }

  CachedRideHistory? _getCachedRideHistory(
      SharedPreferences prefs, String account) {
    final data = prefs.get(_cacheKey);
    if (data is! String) return null;
    try {
      final json = jsonDecode(data);
      if (json is! Map<String, dynamic>) return null;
      // Older installations stored the owner in the login preferences only.
      // An explicit cache owner always takes precedence over that fallback.
      final owner =
          json.containsKey('owner') ? json['owner'] : prefs.get('username');
      if (owner != account) return null;
      final history = CachedRideHistory.fromJson(json);
      if (history.lastFetchDate.isAfter(DateTime.now()) ||
          history.rides
              .any((ride) => DateTime.tryParse(ride.appointmentTime) == null)) {
        return null;
      }
      return history;
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  List<RideInfo> _mergeRides(List<RideInfo> cachedRides,
      Iterable<RideInfo> newRides, DateTime lastFetchDate) {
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
