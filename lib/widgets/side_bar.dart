import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'display_division.dart';
import 'shuttle_control.dart';

/// A pushed page owns the leading control of the same bar as the primary
/// destinations. Its existing SafeArea remains responsible for the content.
class ShuttleSubpage extends StatelessWidget {
  const ShuttleSubpage({super.key, required this.child, this.onBack});

  final Widget child;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final bar = VerticalBarRegion.of(context);
    void back() {
      if (ModalRoute.of(context)?.isCurrent == false) return;
      if (onBack != null) {
        onBack!();
      } else {
        Navigator.of(context).maybePop();
      }
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        if (bar != null)
          Positioned(
            left: bar.left,
            top: bar.top,
            width: bar.width,
            height: bar.width,
            child: useUIKit
                ? ShuttleControl(
                    state: const {'back': true}, onSelect: (_) => back())
                : Material(
                    color: Theme.of(context).colorScheme.surface,
                    shape: const CircleBorder(),
                    child: IconButton(
                      onPressed: back,
                      tooltip: '返回',
                      icon: const Icon(CupertinoIcons.chevron_back, size: 20),
                    ),
                  ),
          ),
      ],
    );
  }
}
