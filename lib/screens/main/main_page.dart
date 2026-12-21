// lib/screens/main/main_page.dart
import 'package:flutter/material.dart';
import '../ride/ride_page.dart';
import 'main_navigation.dart';
import '../settings/settings_page.dart';
import '../reservation/reservation_page.dart';
import 'package:flutter/services.dart'; // 新增导入
import 'package:shared_preferences/shared_preferences.dart'; // 新增
import '../visualization/visualization_page.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/version_service.dart';
import '../../widgets/lakeside.dart';

class MainPage extends StatefulWidget {
  @override
  MainPageState createState() => MainPageState();
}

class MainPageState extends State<MainPage> {
  int? _selectedIndex;
  final _ridePageKey = GlobalKey<RidePageState>();
  bool _openedSchedule = false;

  @override
  void initState() {
    super.initState();
    _loadSelectedIndex();
    _checkAndShowAnnualSummaryDialog().then((_) {
      if (mounted) _checkForUpdates();
    });
    _silentlyRefreshCookie();
  }

  // 加载保存的页面索引
  Future<void> _loadSelectedIndex() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted || _selectedIndex != null) return;
    final saved = prefs.getInt('selectedMainPageIndex') ?? 0;
    setState(() {
      _selectedIndex = saved >= 0 && saved < 3 ? saved : 0;
      _openedSchedule = _selectedIndex == 1;
    });
  }

  // 保存当前页面索引
  Future<void> _saveSelectedIndex(int index) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('selectedMainPageIndex', index);
  }

  Future<void> _checkAndShowAnnualSummaryDialog() async {
    final now = DateTime.now();
    if (now.month != 12 && now.month != 1) return;
    final year = now.month == 12 ? now.year : now.year - 1;
    final key = 'annualSummaryDismissed_$year';
    final prefs = await SharedPreferences.getInstance();
    if (!mounted || prefs.getBool(key) == true) return;
    final choice = await showDialog<bool>(
      context: context,
      builder: (dialog) {
        final theme = Theme.of(dialog);
        return AlertDialog(
          backgroundColor: theme.scaffoldBackgroundColor,
          scrollable: true,
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 300),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Lakeside(),
              const SizedBox(height: 16),
              Text('$year 班车年度总结',
                  style: theme.textTheme.headlineSmall,
                  textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text('从第一次出发到最常坐的班次，回顾这一年的校园行程。',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('不再显示')),
            FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('查看年度总结')),
          ],
        );
      },
    );
    if (!mounted) return;
    if (choice == false) {
      await prefs.setBool(key, true);
    } else if (choice == true) {
      _onItemTapped(2);
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => VisualizationSettingsPage(),
      ));
    }
  }

  // 添加新的方法
  Future<void> _silentlyRefreshCookie() async {
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      await authProvider.silentlyRefreshCookie();
    } catch (e) {
      print('静默刷新 cookie 时出错: $e');
    }
  }

  // 添加检查更新的方法
  Future<void> _checkForUpdates() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final skipVersion = prefs.getString('skipVersion') ?? '';

      final versionService = VersionService();
      final currentVersion = await versionService.getCurrentVersion();
      final latestVersion = await versionService.getLatestVersion();

      if (latestVersion == null || !mounted) return;

      // 如果用户选择跳过了这个版本，则不再提示
      if (skipVersion == latestVersion) return;

      // 比较版本号
      if (VersionService.isNewer(latestVersion, currentVersion)) {
        if (!mounted) return;
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            scrollable: true,
            title: Row(
              children: [
                Icon(
                  Icons.system_update_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
                SizedBox(width: 8),
                const Expanded(child: Text('发现新版本')),
              ],
            ),
            content: Text('新版本 $latestVersion 已发布，是否前往更新？'),
            actions: [
              TextButton(
                onPressed: () async {
                  // 记住用户选择跳过此版本
                  await prefs.setString('skipVersion', latestVersion);
                  if (!context.mounted) return;
                  Navigator.of(context).pop();
                },
                child: Text('不再提示'),
              ),
              FilledButton.tonal(
                onPressed: () async {
                  Navigator.of(context).pop();
                  await launchUrl(
                    Uri.parse(VersionService.updateURL(latestVersion)),
                    mode: LaunchMode.externalApplication,
                  );
                },
                child: Text('前往更新'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      print('检查更新时出错: $e');
    }
  }

  void _onItemTapped(int index) {
    if (!mounted || index < 0 || index > 2) return;
    HapticFeedback.selectionClick(); // 修改为更轻柔的震动反馈
    setState(() {
      _selectedIndex = index;
      if (index == 1) _openedSchedule = true;
    });
    _saveSelectedIndex(index); // 保存选中的索引
    if (index == 0) {
      _ridePageKey.currentState?.refreshSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedIndex;
    // Do not mount the ride tab (which may auto-book) while resolving the
    // last selected destination or during a fold.
    if (selected == null) return const Scaffold();
    return MainNavigation(
      index: selected,
      onSelect: _onItemTapped,
      // Keep an in-flight booking and the selected day across tab changes.
      // The ride page is only ever mounted when explicitly shown.
      child: Stack(fit: StackFit.expand, children: [
        if (_openedSchedule)
          Offstage(
              offstage: selected != 1,
              child: TickerMode(
                  enabled: selected == 1,
                  child: ReservationPage(active: selected == 1))),
        if (selected == 0)
          RidePage(key: _ridePageKey, onOpenSchedule: () => _onItemTapped(1)),
        if (selected == 2) SettingsPage(),
      ]),
    );
  }
}
