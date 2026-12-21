import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../providers/auth_provider.dart';
import '../../providers/theme_provider.dart';
import '../../services/user_service.dart';
import '../login/login_page.dart';
import '../visualization/visualization_page.dart';
import 'about_page.dart';
import 'campus_vignette.dart';
import 'help_page.dart';
import 'ride_settings_page.dart';
import 'settings_components.dart';
import 'theme_settings_page.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  String _name = '';
  String _studentId = '';
  String _college = '';
  String _emoji = '🐴';
  bool _autoReservation = false;
  bool _loggingOut = false;

  @override
  void initState() {
    super.initState();
    _loadAccount();
  }

  Future<void> _loadAccount() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _name = prefs.getString('name') ?? '';
      _studentId = prefs.getString('studentId') ?? '';
      _college = prefs.getString('college') ?? '';
      _emoji = prefs.getString('selectedEmoji') ?? _emoji;
      _autoReservation = prefs.getBool('autoReservationEnabled') ?? false;
    });
    if (_name.isNotEmpty && _studentId.isNotEmpty && _college.isNotEmpty) {
      return;
    }

    // UserService owns the account cache. Keep any locally available details
    // on screen if the network is unavailable.
    try {
      final user =
          await UserService(context.read<AuthProvider>()).fetchUserInfo();
      if (!mounted || _loggingOut) return;
      setState(() {
        _name = user['name'] ?? _name;
        _studentId = user['studentId'] ?? _studentId;
        _college = user['college'] ?? _college;
      });
    } catch (_) {
      // Settings and the sign-out action work without a profile.
    }
  }

  Future<void> _selectEmoji() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (_) => _AvatarPicker(selected: _emoji),
    );
    if (!mounted || choice == null || choice == _emoji) return;
    HapticFeedback.selectionClick();
    setState(() => _emoji = choice);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('selectedEmoji', choice);
  }

  Future<void> _openRideSettings() async {
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => const RideSettingsPage()));
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() =>
          _autoReservation = prefs.getBool('autoReservationEnabled') ?? false);
    }
  }

  Future<void> _logout() async {
    if (_loggingOut) return;
    setState(() => _loggingOut = true);
    final authProvider = context.read<AuthProvider>();
    final navigator = Navigator.of(context);
    try {
      // Invalidate the session before clearing its caches. Any work still in
      // flight can then discard stale results instead of recreating these keys.
      try {
        await authProvider.logout();
      } finally {
        final prefs = await SharedPreferences.getInstance();
        await Future.wait([
          for (final key in const [
            'isLoggedIn',
            'username',
            'password',
            'name',
            'studentId',
            'college',
            'selectedEmoji',
            'cachedRideHistory',
            'cachedReservedBuses',
            'lastDauSentDate',
            'selected_time_range',
            'isBrightnessEnhanced',
          ])
            prefs.remove(key),
        ]);
      }
      // A tab switch can dispose SettingsPage while the credential store is
      // still clearing. Do not leave a signed-out tab or detail page behind.
      if (!navigator.mounted) return;
      navigator.pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => LoginPage()), (_) => false);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loggingOut = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('退出登录失败，请重试')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final preferences = context.watch<ThemeProvider?>();
    final mode = preferences?.themeMode;
    final screen = MediaQuery.sizeOf(context);
    final roomy = screen.width >= 640 && screen.height >= 520;
    final color = preferences == null
        ? null
        : themeSwatchTitle(preferences.selectedColor);
    return SettingsLayout(
      title: '设置',
      root: true,
      primary: SettingsSection(
        inset: 0,
        children: [
          _Profile(
            roomy: roomy,
            name: _name,
            college: _college,
            studentId: _studentId,
            emoji: _emoji,
            onEdit: _selectEmoji,
          ),
          SettingsRow(
            icon: CupertinoIcons.chart_bar_alt_fill,
            label: '预约历史',
            note: roomy ? '查看常用班次与出行趋势' : null,
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => VisualizationSettingsPage())),
          ),
        ],
      ),
      secondary:
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SettingsSection(inset: 54, children: [
          SettingsRow(
            label: '乘车设置',
            icon: Icons.directions_bus_outlined,
            note: roomy ? (_autoReservation ? '自动预约已开启' : '自动预约与乘车码亮度') : null,
            accessory:
                !roomy && _autoReservation ? const Text('自动预约已开启') : null,
            onTap: _openRideSettings,
          ),
          SettingsRow(
            label: '主题设置',
            icon: CupertinoIcons.paintbrush,
            note: roomy && mode != null
                ? [themeModeTitle(mode), if (color != null) color].join(' · ')
                : null,
            accessory: roomy || mode == null
                ? null
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.circle,
                          color: theme.colorScheme.primary, size: 10),
                      const SizedBox(width: 7),
                      Flexible(child: Text(themeModeTitle(mode))),
                    ],
                  ),
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const ThemeSettingsPage())),
          ),
        ]),
        const SizedBox(height: 20),
        SettingsSection(inset: 54, children: [
          SettingsRow(
            label: '帮助中心',
            note: roomy ? '常见问题与用户反馈' : null,
            icon: CupertinoIcons.question_circle,
            onTap: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const HelpPage())),
          ),
          SettingsRow(
            label: '关于应用',
            note: roomy ? '检查更新与查看源码' : null,
            icon: CupertinoIcons.info_circle,
            onTap: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const AboutPage())),
          ),
        ]),
        const SizedBox(height: 20),
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: theme.colorScheme.error,
            minimumSize: const Size(0, 48),
          ),
          onPressed: _loggingOut ? null : _logout,
          child: Text(_loggingOut ? '正在退出…' : '退出登录'),
        ),
      ]),
    );
  }
}

class _Profile extends StatelessWidget {
  const _Profile({
    required this.roomy,
    required this.name,
    required this.college,
    required this.studentId,
    required this.emoji,
    required this.onEdit,
  });

  final bool roomy;
  final String name;
  final String college;
  final String studentId;
  final String emoji;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final avatar = Tooltip(
      message: '更换头像',
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onEdit,
          customBorder: const CircleBorder(),
          child: Stack(children: [
            CircleAvatar(
              backgroundColor: colors.surface,
              radius: roomy ? 36 : 30,
              child: Text(emoji,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(fontSize: roomy ? 39 : 32)),
            ),
            Positioned(
                right: 0,
                bottom: 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colors.primary,
                    border: Border.all(color: colors.surface, width: 1.5),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(CupertinoIcons.pencil,
                        color: colors.onPrimary, size: 13),
                  ),
                )),
          ]),
        ),
      ),
    );

    final details =
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(name.isEmpty ? '我的账户' : name,
          style: roomy
              ? theme.textTheme.headlineSmall
              : theme.textTheme.titleLarge),
      if (college.isNotEmpty) ...[
        const SizedBox(height: 4),
        Text(college,
            style:
                roomy ? theme.textTheme.bodyLarge : theme.textTheme.bodyMedium),
      ],
      if (studentId.isNotEmpty) ...[
        const SizedBox(height: 3),
        Text(studentId,
            style: theme.textTheme.bodySmall?.copyWith(
              letterSpacing: .45,
              color: colors.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            )),
      ],
    ]);

    return LayoutBuilder(builder: (context, bounds) {
      final portrait = roomy && bounds.maxWidth < 500;
      final stacked = portrait ||
          bounds.maxWidth < 300 ||
          MediaQuery.textScalerOf(context).scale(16) > 20;
      final artWidth = roomy
          ? (bounds.maxWidth * (portrait ? .71 : .46)).clamp(158.0, 276.0)
          : (bounds.maxWidth * .48).clamp(110.0, 196.0);
      return Ink(
        color: colors.primary.withValues(alpha: dark ? .105 : .062),
        child: Stack(
          alignment: Alignment.centerLeft,
          children: [
            Positioned(
              right: 0,
              bottom: 0,
              child: SizedBox(
                  width: artWidth,
                  child: CampusVignette(ink: colors.primary, dark: dark)),
            ),
            Container(
              constraints: BoxConstraints(
                  minHeight: portrait ? 254 : (roomy ? 202 : 142)),
              alignment: Alignment.centerLeft,
              padding:
                  EdgeInsets.fromLTRB(roomy ? 24 : 18, 22, artWidth * .6, 22),
              child: stacked
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                          avatar,
                          SizedBox(height: portrait ? 22 : 12),
                          details,
                        ])
                  : Row(children: [
                      avatar,
                      const SizedBox(width: 13),
                      Expanded(child: details),
                    ]),
            ),
          ],
        ),
      );
    });
  }
}

class _AvatarPicker extends StatelessWidget {
  const _AvatarPicker({required this.selected});
  final String selected;
  static const _choices = [
    '🐴',
    '😀',
    '😎',
    '🎉',
    '🚀',
    '🐼',
    '🦄',
    '🐶',
    '🐱',
    '🦊',
    '🦁',
    '🐯',
    '🐨',
    '🐻',
    '🐸',
    '🐙',
    '🐵',
    '🐷',
    '🐮',
    '🐔',
    '🦉',
    '🦇',
    '🦋',
    '🐝',
    '🐞',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Dialog(
      backgroundColor: colors.surface,
      insetPadding: const EdgeInsets.all(18),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: SizedBox(
        width: 324,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 18),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              const SizedBox(width: 6),
              Expanded(child: Text('更换头像', style: theme.textTheme.titleLarge)),
              IconButton(
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                icon: const Icon(CupertinoIcons.xmark_circle_fill),
                color: colors.onSurfaceVariant,
                onPressed: () => Navigator.pop(context),
              ),
            ]),
            const SizedBox(height: 8),
            Flexible(
              child: GridView.count(
                shrinkWrap: true,
                crossAxisCount: 5,
                mainAxisSpacing: 4,
                crossAxisSpacing: 4,
                children: [
                  for (final emoji in _choices)
                    Semantics(
                      button: true,
                      selected: emoji == selected,
                      child: Material(
                        color: emoji == selected
                            ? colors.primary.withValues(alpha: .12)
                            : Colors.transparent,
                        shape: CircleBorder(
                            side: emoji == selected
                                ? BorderSide(color: colors.primary, width: 1.6)
                                : BorderSide.none),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => Navigator.pop(context, emoji),
                          child: Center(
                              child: Text(emoji,
                                  textScaler: TextScaler.noScaling,
                                  style: const TextStyle(fontSize: 27))),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
