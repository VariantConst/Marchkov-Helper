import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'settings_components.dart';

class HelpPage extends StatefulWidget {
  const HelpPage({super.key});

  @override
  State<HelpPage> createState() => _HelpPageState();
}

class _HelpPageState extends State<HelpPage> {
  // Keep the reader's place when opening the phone moves a section to the
  // other pane. The question text identifies one item on this screen.
  final _open = <String>{};

  static const _start = {
    '怎样预约或取消班车？':
        '在「预约」选择日期，长按时间查看线路，轻点时间预约。取消时请点按已约班次，核对时间和路线后确认。展开为左右两栏时，还可以按始发站筛选。',
    '乘车码什么时候出现？': '发车前后 30 分钟内，在「乘车」查看已预约班次的乘车码。想提前预约其他时段，请前往「预约」。',
    '错过发车时间怎么办？': '已发车的班次无法再预约。已预约时可查看乘车码，未预约时应用会尝试获取临时码。',
    '为什么这些班次排在前面？': '「乘车」会优先显示你常坐的路线和时段。打开「设置」中的「预约历史」可更新本机记录，查看常用路线和乘车频率。',
  };

  static const _preferences = {
    '如何开启自动预约？':
        '在「设置」中打开「乘车设置」，开启「自动预约班车」并阅读使用须知。乘车页加载后，若首个班次可预约，应用会自动提交预约。取消后，本次登录期间不会自动重订同一班，仍可手动预约。',
    '如何调节二维码亮度？':
        '在「乘车设置」选择「自动」，按白天和夜间分别调节。离开乘车页会恢复系统亮度。选择「手动」后，可在乘车页点按亮度按钮切换。',
    '如何切换乘车码样式？': '在「乘车设置」开启「仿官方页面」后，点按乘车码即可切换。默认关闭。',
    '班次加载缓慢怎么办？': '请检查网络，尝试切换到校园网或暂时关闭代理。若仍无法加载，可退出后重新登录。',
  };

  static const _email = 'shuttle@variantconst.com';

  bool? _copied;
  Timer? _resetCopyLabel;

  @override
  void dispose() {
    _resetCopyLabel?.cancel();
    super.dispose();
  }

  Future<void> _copyAddress() async {
    bool copied;
    try {
      await Clipboard.setData(const ClipboardData(text: _email));
      copied = true;
    } catch (_) {
      copied = false;
    }
    if (!mounted) return;
    _resetCopyLabel?.cancel();
    setState(() => _copied = copied);
    _resetCopyLabel = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = null);
    });
  }

  Widget _group(String title, Map<String, String> items) => SettingsSection(
        title: title,
        children: [
          for (final entry in items.entries)
            _Question(
              question: entry.key,
              answer: entry.value,
              open: _open.contains(entry.key),
              onPressed: () => setState(() {
                if (!_open.remove(entry.key)) _open.add(entry.key);
              }),
            ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SettingsLayout(
      title: '帮助中心',
      primary: _group('预约与乘车', _start),
      secondary: Column(children: [
        _group('设置与常见问题', _preferences),
        const SizedBox(height: 22),
        SettingsSection(
          title: '用户反馈',
          children: [
            Semantics(
              liveRegion: true,
              child: SettingsRow(
                label: switch (_copied) {
                  true => '邮箱已复制',
                  false => '复制失败，请重试',
                  null => '复制开发者邮箱',
                },
                note: _email,
                trailing: Icon(
                    _copied == true
                        ? CupertinoIcons.check_mark_circled_solid
                        : CupertinoIcons.doc_on_doc,
                    color: colors.primary,
                    size: 21),
                onTap: _copyAddress,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text('欢迎来信反馈问题、提出建议或申请加入用户交流群。',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: colors.onSurfaceVariant)),
          ),
        ),
      ]),
    );
  }
}

class _Question extends StatelessWidget {
  const _Question({
    required this.question,
    required this.answer,
    required this.open,
    required this.onPressed,
  });

  final String question;
  final String answer;
  final bool open;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 210);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          expanded: open,
          button: true,
          child: InkWell(
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 13, 16, 13),
                child: Row(children: [
                  Expanded(
                    child: Text(question,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: open ? colors.primary : colors.onSurface,
                          fontWeight: open ? FontWeight.w600 : FontWeight.w500,
                        )),
                  ),
                  const SizedBox(width: 12),
                  AnimatedRotation(
                    turns: open ? .5 : 0,
                    curve: Curves.easeOutCubic,
                    duration: duration,
                    child: Icon(CupertinoIcons.chevron_down,
                        color: open ? colors.primary : colors.onSurfaceVariant,
                        size: 17),
                  ),
                ]),
              ),
            ),
          ),
        ),
        AnimatedSize(
          alignment: Alignment.topLeft,
          duration: duration,
          curve: Curves.easeOutCubic,
          child: open
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                  child: Text(answer,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.6,
                      )),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}
