import 'dart:io';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/version_service.dart';
import 'settings_components.dart';

class AboutPage extends StatefulWidget {
  const AboutPage({super.key, this.versions});

  final VersionService? versions;

  @override
  AboutPageState createState() => AboutPageState();
}

class AboutPageState extends State<AboutPage> {
  late final VersionService _versions = widget.versions ?? VersionService();
  String _version = '';
  String? _result;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _readVersion();
  }

  Future<void> _readVersion() async {
    try {
      final version = await _versions.getCurrentVersion();
      if (mounted) setState(() => _version = version);
    } catch (_) {
      // The website and source links still work without the platform plugin.
      if (mounted) setState(() => _result = '暂时无法读取当前版本');
    }
  }

  Future<void> _checkUpdate() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _result = null;
    });
    try {
      if (_version.isEmpty) await _readVersion();
      if (!mounted || _version.isEmpty) return;
      final latest = await _versions.getLatestVersion();
      if (!mounted) return;
      if (latest == null) {
        _result = '暂时无法检查更新，请稍后重试';
      } else if (VersionService.isNewer(latest, _version)) {
        setState(() => _result = '可更新至 v$latest');
        final accepted = await confirmSetting(
          context,
          title: '发现新版本',
          message: '当前版本为 v$_version。要更新至 v$latest 吗？',
          accept: '更新',
          secondaryPane: true,
        );
        if (accepted && mounted) {
          await _visit(VersionService.updateURL(latest));
        }
      } else {
        _result = '当前已是最新版本';
      }
    } catch (_) {
      _result = '检查更新时出现错误，请稍后重试';
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _visit(String url) async {
    try {
      if (await launchUrl(Uri.parse(url),
          mode: LaunchMode.externalApplication)) {
        return;
      }
    } catch (_) {
      // Some platforms throw rather than returning false for unsupported URLs.
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('无法打开链接，请稍后重试')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final loading = _checking && _result == null;
    final trailing = Icon(CupertinoIcons.arrow_up_right,
        color: colors.onSurfaceVariant, size: 17);
    return SettingsLayout(
      title: '关于应用',
      primary: _Identity(version: _version),
      secondary: Column(children: [
        SettingsSection(inset: 54, children: [
          SettingsRow(
            label: '检查更新',
            note: loading ? '正在检查…' : _result,
            icon: CupertinoIcons.arrow_clockwise,
            trailing: loading
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator.adaptive(strokeWidth: 2))
                : null,
            onTap: _checking ? null : _checkUpdate,
          ),
          SettingsRow(
            label: Platform.isAndroid ? '版本下载' : '访问官网',
            note: Platform.isAndroid ? 'GitHub 最新正式版' : null,
            icon: CupertinoIcons.globe,
            trailing: trailing,
            onTap: () => _visit(Platform.isAndroid
                ? VersionService.releases
                : VersionService.website),
          ),
          SettingsRow(
            label: '代码仓库',
            note: VersionService.project,
            icon: CupertinoIcons.chevron_left_slash_chevron_right,
            trailing: trailing,
            onTap: () => _visit(VersionService.repository),
          ),
        ]),
        const SizedBox(height: 24),
        Text('© VariantConst 2024',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: colors.onSurfaceVariant)),
      ]),
    );
  }
}

class _Identity extends StatelessWidget {
  const _Identity({required this.version});
  final String version;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  blurRadius: 24,
                  offset: const Offset(0, 9),
                  color: Colors.blue.withValues(alpha: .18),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: SvgPicture.asset('assets/helper.svg',
                  width: 92, height: 92, excludeFromSemantics: true),
            ),
          ),
          const SizedBox(height: 20),
          Text('Marchkov Helper',
              style: theme.textTheme.headlineSmall,
              textAlign: TextAlign.center),
          const SizedBox(height: 5),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('新燕园人的出行助手',
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: colors.onSurfaceVariant),
                  textAlign: TextAlign.center),
              if (version.isNotEmpty)
                Text('v$version',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.primary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    )),
            ],
          ),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: AspectRatio(
              aspectRatio: 360 / 94,
              child: SvgPicture.asset('assets/campus.svg',
                  colorFilter: ColorFilter.mode(
                      colors.primary.withValues(alpha: .75), BlendMode.srcIn),
                  excludeFromSemantics: true),
            ),
          ),
        ],
      ),
    );
  }
}
