import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// The trip must remain identifiable through a fold or a confirmation tap.
/// Only the caller can mutate the still-current ticket after this returns.
Future<bool> confirmCancellation(
  BuildContext context, {
  required String date,
  required String time,
  required String route,
}) async {
  final apple = Theme.of(context).platform == TargetPlatform.iOS;
  final approved = await showAdaptiveDialog<bool>(
      context: context,
      builder: (dialog) {
        void choose(bool choice) => Navigator.pop(dialog, choice);
        const title = Text('取消这趟预约？');
        final info = Text('$date  $time\n$route',
            textAlign: apple ? TextAlign.center : TextAlign.start);
        if (apple) {
          return CupertinoAlertDialog(
            title: title,
            content:
                Padding(padding: const EdgeInsets.only(top: 8), child: info),
            actions: [
              CupertinoDialogAction(
                  isDefaultAction: true,
                  textStyle:
                      TextStyle(color: Theme.of(dialog).colorScheme.onSurface),
                  onPressed: () => choose(false),
                  child: const Text('保留预约')),
              CupertinoDialogAction(
                  isDestructiveAction: true,
                  onPressed: () => choose(true),
                  child: const Text('取消预约')),
            ],
          );
        }
        return AlertDialog(
          title: title,
          scrollable: true,
          content: info,
          actions: [
            TextButton(
                style: TextButton.styleFrom(
                    foregroundColor: Theme.of(dialog).colorScheme.onSurface),
                onPressed: () => choose(false),
                child: const Text('保留预约')),
            TextButton(
                onPressed: () => choose(true),
                style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error),
                child: const Text('取消预约')),
          ],
        );
      });
  return approved == true;
}
