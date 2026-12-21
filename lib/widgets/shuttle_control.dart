import 'shuttle_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

bool get useUIKit => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

/// The native control is kept mounted across theme and posture changes.
/// Reconcile the latest state even if it changed during platform view creation.
class ShuttleControl extends StatefulWidget {
  const ShuttleControl(
      {super.key, required this.state, required this.onSelect});
  final Map<String, Object> state;
  final ValueChanged<int> onSelect;

  @override
  State<ShuttleControl> createState() => _ShuttleControlState();
}

class _ShuttleControlState extends State<ShuttleControl> {
  MethodChannel? _channel;
  Map<String, Object>? _lastSent;

  void _connect(int id) {
    if (!mounted) return;
    _channel = MethodChannel('marchkov/controls/$id')
      ..setMethodCallHandler((call) async {
        if (mounted && call.method == 'select') {
          widget.onSelect(call.arguments as int);
        }
      });
    _lastSent = null;
    _sync();
  }

  void _sync() {
    final theme = Theme.of(context);
    final action = widget.state.containsKey('label');
    final primary = theme.colorScheme.primary;
    final state = {
      ...widget.state,
      'dark': theme.brightness == Brightness.dark,
      'tint': argb32(action ? prominentGlassFill(primary) : primary),
      'onTint': argb32(action ? Colors.white : theme.colorScheme.onPrimary),
    };
    if (!mapEquals(_lastSent, state)) {
      _channel?.invokeMethod<void>('update', state);
      _lastSent = state;
    }
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _sync();
    return UiKitView(
      viewType: 'marchkov/controls',
      creationParams: _lastSent,
      creationParamsCodec: const StandardMessageCodec(),
      onPlatformViewCreated: _connect,
    );
  }
}

class PrimaryAction extends StatelessWidget {
  const PrimaryAction(
      {super.key,
      required this.label,
      required this.busy,
      required this.onPressed});
  final String label;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final height =
        MediaQuery.textScalerOf(context).scale(18).clamp(18.0, 45.0) + 34;
    return SizedBox(
      height: height,
      child: useUIKit
          ? ShuttleControl(
              state: {'label': label, 'busy': busy},
              onSelect: (_) {
                if (!busy) onPressed();
              })
          : FilledButton(
              onPressed: busy ? null : onPressed,
              child: busy
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(label,
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w600)),
            ),
    );
  }
}
