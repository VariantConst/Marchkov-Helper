import 'package:flutter/cupertino.dart'
    show CupertinoSlidingSegmentedControl, CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'settings_components.dart';

// Stored as an index by previous releases. Display order is independent.
enum BrightnessControlMode {
  auto('按时段自动调节'),
  manual('手动覆盖'),
  none('跟随系统');

  final String label;
  const BrightnessControlMode(this.label);

  static BrightnessControlMode fromStoredIndex(int? index) {
    if (index == null || index < 0 || index >= values.length) {
      return BrightnessControlMode.none;
    }
    return values[index];
  }
}

class RideSettingsPage extends StatefulWidget {
  const RideSettingsPage({super.key});
  @override
  RideSettingsPageState createState() => RideSettingsPageState();
}

class RideSettingsPageState extends State<RideSettingsPage> {
  SharedPreferences? _prefs;
  bool _automatic = false;
  bool _safariStyle = false;
  BrightnessControlMode _mode = BrightnessControlMode.none;
  double _day = 75;
  double _night = 50;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _prefs = prefs;
      _automatic = prefs.getBool('autoReservationEnabled') ?? false;
      _safariStyle = prefs.getBool('safariStyleEnabled') ?? false;
      _mode =
          BrightnessControlMode.fromStoredIndex(prefs.getInt('brightnessMode'));
      _day = (prefs.getDouble('dayBrightness') ?? 75.0).clamp(50.0, 100.0);
      _night = (prefs.getDouble('nightBrightness') ?? 50.0).clamp(50.0, 100.0);
    });
  }

  Future<void> _setAutoBooking(bool value) async {
    if (value) {
      final accepted = await confirmSetting(
        context,
        title: '自动预约功能使用须知',
        message: '1. 我承诺不会滥用自动预约功能。\n\n'
            '2. 如果预约后不想乘坐，我会及时取消预约。\n\n'
            '3. 我理解频繁预约后取消可能会影响他人乘车。',
        cancel: '暂不开启',
        accept: '同意并开启',
      );
      if (!mounted || !accepted) return;
    }
    HapticFeedback.mediumImpact();
    setState(() => _automatic = value);
    await _prefs!.setBool('autoReservationEnabled', value);
  }

  Future<void> _reset() async {
    final accepted = await confirmSetting(
      context,
      title: '恢复默认设置',
      message: '将关闭自动预约和仿官方页面，恢复默认亮度并跟随系统。主题设置不受影响。',
      accept: '恢复默认',
      destructive: true,
      secondaryPane: true,
    );
    if (!mounted || !accepted) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _automatic = false;
      _safariStyle = false;
      _mode = BrightnessControlMode.none;
      _day = 75;
      _night = 50;
    });
    final prefs = _prefs!;
    await Future.wait([
      prefs.setBool('autoReservationEnabled', false),
      prefs.setBool('safariStyleEnabled', false),
      prefs.setInt('brightnessMode', _mode.index),
      prefs.setDouble('dayBrightness', _day),
      prefs.setDouble('nightBrightness', _night),
    ]);
  }

  void _setBrightnessMode(BrightnessControlMode mode) {
    if (mode == _mode) return;
    HapticFeedback.selectionClick();
    setState(() => _mode = mode);
    _prefs!.setInt('brightnessMode', mode.index);
  }

  @override
  Widget build(BuildContext context) {
    final prefs = _prefs;
    if (prefs == null) {
      return const SettingsLayout(
        title: '乘车设置',
        primary: Center(child: CircularProgressIndicator.adaptive()),
        secondary: SizedBox.shrink(),
      );
    }
    final theme = Theme.of(context);
    return SettingsLayout(
      title: '乘车设置',
      primary: SettingsSection(
        title: '预约与乘车码',
        children: [
          _ToggleRow(
            label: '自动预约班车',
            note: '若乘车页首个班次可预约，自动提交预约。',
            value: _automatic,
            onChanged: _setAutoBooking,
          ),
          _ToggleRow(
            label: '仿官方页面',
            note: '点按乘车码可切换到仿官方页面。',
            value: _safariStyle,
            onChanged: (value) {
              HapticFeedback.selectionClick();
              setState(() => _safariStyle = value);
              prefs.setBool('safariStyleEnabled', value);
            },
          ),
        ],
      ),
      secondary:
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SettingsSection(title: '二维码亮度', children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _BrightnessPicker(mode: _mode, onSelect: _setBrightnessMode),
                  const SizedBox(height: 12),
                  Text(
                      switch (_mode) {
                        BrightnessControlMode.none => '跟随系统亮度。',
                        BrightnessControlMode.auto => '按时段自动调节，离开乘车页后恢复系统亮度。',
                        BrightnessControlMode.manual => '点按乘车页的亮度按钮，使用下方设置。',
                      },
                      style: theme.textTheme.bodyMedium?.copyWith(
                        height: 1.4,
                        color: theme.colorScheme.onSurfaceVariant,
                      )),
                  AnimatedSize(
                    alignment: Alignment.topCenter,
                    curve: Curves.easeOutCubic,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    child: _mode == BrightnessControlMode.none
                        ? const SizedBox.shrink()
                        : Column(children: [
                            const SizedBox(height: 16),
                            const Divider(),
                            const SizedBox(height: 14),
                            _BrightnessSlider(
                              label: '白天亮度',
                              hours: '06:00 – 18:00',
                              icon: CupertinoIcons.sun_max,
                              value: _day,
                              onChanged: (value) {
                                setState(() => _day = value);
                                prefs.setDouble('dayBrightness', value);
                              },
                            ),
                            const SizedBox(height: 8),
                            _BrightnessSlider(
                              label: '夜间亮度',
                              hours: '18:00 – 06:00',
                              icon: CupertinoIcons.moon,
                              value: _night,
                              onChanged: (value) {
                                setState(() => _night = value);
                                prefs.setDouble('nightBrightness', value);
                              },
                            ),
                          ]),
                  ),
                ]),
          ),
        ]),
        const SizedBox(height: 16),
        TextButton.icon(
          onPressed: _reset,
          icon: const Icon(CupertinoIcons.arrow_counterclockwise, size: 18),
          label: const Text('恢复默认设置'),
        ),
      ]),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow(
      {required this.label,
      required this.note,
      required this.value,
      required this.onChanged});

  final String label;
  final String note;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SettingsRow(
        label: label,
        note: note,
        onTap: () => onChanged(!value),
        trailing: Switch.adaptive(
          value: value,
          onChanged: onChanged,
          activeTrackColor: Theme.of(context).colorScheme.primary,
        ),
      );
}

class _BrightnessPicker extends StatelessWidget {
  const _BrightnessPicker({required this.mode, required this.onSelect});
  final BrightnessControlMode mode;
  final ValueChanged<BrightnessControlMode> onSelect;

  static const _modes = {
    BrightnessControlMode.none: '系统',
    BrightnessControlMode.auto: '自动',
    BrightnessControlMode.manual: '手动',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (theme.platform == TargetPlatform.iOS ||
        theme.platform == TargetPlatform.macOS) {
      return CupertinoSlidingSegmentedControl<BrightnessControlMode>(
        groupValue: mode,
        backgroundColor: colors.onSurface.withValues(alpha: .075),
        thumbColor: colors.surface,
        children: {
          for (final choice in _modes.entries)
            choice.key: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(choice.value,
                  semanticsLabel: choice.key.label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: choice.key == mode
                        ? colors.primary
                        : colors.onSurfaceVariant,
                    fontWeight:
                        choice.key == mode ? FontWeight.w600 : FontWeight.w500,
                  )),
            ),
        },
        onValueChanged: (value) {
          if (value != null) onSelect(value);
        },
      );
    }
    return SegmentedButton<BrightnessControlMode>(
      showSelectedIcon: false,
      segments: [
        for (final choice in _modes.entries)
          ButtonSegment(
              value: choice.key,
              label: Text(choice.value, semanticsLabel: choice.key.label)),
      ],
      selected: {mode},
      onSelectionChanged: (values) => onSelect(values.single),
    );
  }
}

class _BrightnessSlider extends StatelessWidget {
  const _BrightnessSlider(
      {required this.label,
      required this.hours,
      required this.icon,
      required this.value,
      required this.onChanged});
  final String label;
  final String hours;
  final IconData icon;
  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    const numbers = [FontFeature.tabularFigures()];
    void change(double next) {
      if (value == next) return;
      HapticFeedback.selectionClick();
      onChanged(next);
    }

    // CupertinoSlider reports the thumb position (0–100%) even for our
    // 50–100% range. Expose the actual brightness to VoiceOver instead.
    String percent(double v) => '${v.round()}%';
    final up = (value + 5).clamp(50.0, 100.0);
    final down = (value - 5).clamp(50.0, 100.0);
    return Semantics(
      slider: true,
      excludeSemantics: true,
      label: '$label，$hours',
      value: percent(value),
      increasedValue: percent(up),
      decreasedValue: percent(down),
      onIncrease: value < 100 ? () => change(up) : null,
      onDecrease: value > 50 ? () => change(down) : null,
      child: Column(children: [
        Row(children: [
          Icon(icon, size: 20, color: colors.primary),
          const SizedBox(width: 8),
          Expanded(
              child: Wrap(
            spacing: 8,
            runSpacing: 3,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(label,
                  style: theme.textTheme.bodyLarge
                      ?.copyWith(fontWeight: FontWeight.w500)),
              Text(hours,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontFeatures: numbers,
                  )),
            ],
          )),
          const SizedBox(width: 4),
          Text(percent(value),
              style: theme.textTheme.titleMedium?.copyWith(
                color: colors.primary,
                fontFeatures: numbers,
              )),
        ]),
        Slider.adaptive(
          value: value,
          min: 50,
          max: 100,
          divisions: 10,
          activeColor: colors.primary,
          inactiveColor: colors.outlineVariant,
          onChanged: change,
        ),
      ]),
    );
  }
}
