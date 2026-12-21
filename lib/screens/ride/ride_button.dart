import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../widgets/shuttle_control.dart';

class RideButton extends StatelessWidget {
  final bool isReservation;
  final bool isToggleLoading;
  final bool locked;
  final VoidCallback onPressed;

  const RideButton({
    super.key,
    required this.isReservation,
    required this.isToggleLoading,
    required this.onPressed,
    this.locked = false,
  });

  @override
  Widget build(BuildContext context) {
    void submit() {
      if (locked || isToggleLoading) return;
      HapticFeedback.lightImpact();
      onPressed();
    }

    if (!isReservation) {
      return SizedBox(
        width: 238,
        child: locked && !isToggleLoading
            ? const FilledButton(onPressed: null, child: Text('预约这班车'))
            : PrimaryAction(
                label: '预约这班车', busy: isToggleLoading, onPressed: submit),
      );
    }
    final colors = Theme.of(context).colorScheme;
    return TextButton(
      style: TextButton.styleFrom(
        foregroundColor: colors.onSurface,
        backgroundColor: colors.surfaceContainer,
        textStyle: Theme.of(context).textTheme.labelMedium,
        shape: const StadiumBorder(),
        minimumSize: const Size(84, 36),
        tapTargetSize: MaterialTapTargetSize.padded,
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 7),
      ),
      onPressed: isToggleLoading || locked ? null : submit,
      child: isToggleLoading
          ? const SizedBox.square(
              dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
          : const Text('取消预约'),
    );
  }
}
