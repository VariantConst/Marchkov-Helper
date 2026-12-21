import 'package:flutter/cupertino.dart'
    show CupertinoIcons, CupertinoDialogAction;
import 'package:flutter/material.dart';

import '../../widgets/display_division.dart';
import '../../widgets/side_bar.dart';
import '../../widgets/shuttle_control.dart';

/// Two independently scrollable panes on a large display, a single list on a
/// phone. Convert the crease from scene coordinates before applying any padding.
class SettingsLayout extends StatelessWidget {
  const SettingsLayout({
    super.key,
    required this.title,
    required this.primary,
    required this.secondary,
    this.root = false,
    this.onBack,
  });

  final String title;
  final Widget primary;
  final Widget secondary;
  final bool root;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    final origin =
        ShuttleViewport.of(context).topLeft + Offset(safe.left, safe.top);
    final division = activeDivision(context)?.shift(-origin);

    Widget pane(Widget content, String name, {double top = 6}) {
      return SingleChildScrollView(
        key: PageStorageKey('$title-$name'),
        primary: false,
        padding: EdgeInsets.fromLTRB(20, top, 20, 24),
        child: content,
      );
    }

    final heading = _Heading(title: title, root: root, onBack: onBack);
    Widget headed(Widget content) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            heading,
            Expanded(child: content),
          ],
        );

    final page = Scaffold(
      body: SafeArea(
        child: LayoutBuilder(builder: (context, constraints) {
          final size = constraints.biggest;
          if (division != null &&
              division.width > division.height &&
              division.top > 140 &&
              (size.height - division.bottom) > 100) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: division.top,
                  child: headed(pane(primary, 'upper')),
                ),
                SizedBox(height: division.height),
                Expanded(child: pane(secondary, 'lower', top: 16)),
              ],
            );
          }
          final book = division != null &&
              division.height > division.width &&
              division.left >= 240 &&
              size.width - division.right >= 240;
          if (book || size.width >= 690) {
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: book ? size.width : 1040),
                child: LayoutBuilder(builder: (context, bounds) {
                  final left = book ? division.left : bounds.maxWidth * .48;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: left, child: heading),
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(width: left, child: pane(primary, 'left')),
                            if (book) SizedBox(width: division.width),
                            Expanded(child: pane(secondary, 'right')),
                          ],
                        ),
                      ),
                    ],
                  );
                }),
              ),
            );
          }
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: headed(pane(
                  Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        primary,
                        const SizedBox(height: 22),
                        secondary,
                      ]),
                  'single')),
            ),
          );
        }),
      ),
    );
    return root ? page : ShuttleSubpage(onBack: onBack, child: page);
  }
}

class _Heading extends StatelessWidget {
  const _Heading({required this.title, required this.root, this.onBack});

  final String title;
  final bool root;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final large = root || VerticalBarRegion.of(context) != null;
    void back() {
      if (ModalRoute.of(context)?.isCurrent == false) return;
      if (onBack != null) {
        onBack!();
      } else {
        Navigator.maybePop(context);
      }
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(20, large ? 22 : 12, 20, 14),
      child: Row(children: [
        if (!large) ...[
          if (useUIKit)
            SizedBox.square(
              dimension: 44,
              child: ShuttleControl(
                  state: const {'back': true}, onSelect: (_) => back()),
            )
          else
            IconButton(
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              icon: const Icon(CupertinoIcons.chevron_back, size: 20),
              style: IconButton.styleFrom(
                backgroundColor: theme.colorScheme.surface,
                foregroundColor: theme.colorScheme.onSurface,
                minimumSize: const Size.square(44),
                shape: const CircleBorder(),
              ),
              onPressed: back,
            ),
          const SizedBox(width: 14),
        ],
        Expanded(
          child: Semantics(
            header: true,
            child: Text(title,
                style: large
                    ? theme.textTheme.headlineLarge
                    : theme.textTheme.headlineSmall),
          ),
        ),
      ]),
    );
  }
}

class SettingsSectionTitle extends StatelessWidget {
  const SettingsSectionTitle(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 0, 10),
        child: Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
      );
}

class SettingsSection extends StatelessWidget {
  const SettingsSection({
    super.key,
    this.title,
    this.inset = 18,
    required this.children,
  });
  final String? title;
  final double inset;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null) SettingsSectionTitle(title!),
        Material(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i != 0) Divider(indent: inset, endIndent: 18, height: 1),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// A label, optional supporting text, and a trailing affordance. Let the
/// label expand vertically, even when iOS Larger Text is enabled.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.label,
    this.onTap,
    this.icon,
    this.note,
    this.trailing,
    this.accessory,
  });
  final IconData? icon;
  final String label;
  final String? note;
  final VoidCallback? onTap;
  final Widget? trailing;
  final Widget? accessory;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final large = MediaQuery.textScalerOf(context).scale(14) > 18;
    final inline = !large && MediaQuery.sizeOf(context).width >= 360;
    final secondaryStyle = theme.textTheme.bodyMedium!.copyWith(
      color: colors.onSurfaceVariant,
      height: 1.38,
    );
    final supporting = note == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(note!, style: secondaryStyle),
          );
    final value = accessory == null
        ? null
        : DefaultTextStyle(
            style: secondaryStyle,
            textAlign: inline ? TextAlign.end : TextAlign.start,
            child: Align(
                alignment:
                    inline ? Alignment.centerRight : Alignment.centerLeft,
                child: accessory!),
          );

    return MergeSemantics(
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 58),
          child: Container(
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.fromLTRB(18, 13, 16, 13),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 22, color: colors.primary),
                      const SizedBox(width: 14),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(label,
                              style: theme.textTheme.bodyLarge
                                  ?.copyWith(fontWeight: FontWeight.w500)),
                          if (!large && supporting != null) supporting,
                        ],
                      ),
                    ),
                    if (inline && value != null) ...[
                      const SizedBox(width: 6),
                      Expanded(child: value),
                    ],
                    const SizedBox(width: 10),
                    trailing ??
                        Icon(CupertinoIcons.chevron_forward,
                            size: 16,
                            color:
                                colors.onSurfaceVariant.withValues(alpha: .72)),
                  ],
                ),
                if (large && supporting != null) supporting,
                if (!inline && value != null)
                  Padding(padding: const EdgeInsets.only(top: 6), child: value),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<bool> confirmSetting(
  BuildContext context, {
  required String title,
  required String message,
  required String accept,
  String cancel = '取消',
  bool destructive = false,
  bool secondaryPane = false,
}) async {
  final platform = Theme.of(context).platform;
  final cupertino =
      platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
  final result = await showAdaptiveDialog<bool>(
    context: context,
    barrierDismissible: true,
    // Keep a dialog in the pane that owns its trigger, in either orientation.
    anchorPoint: secondaryPane
        ? const Offset(double.maxFinite, double.maxFinite)
        : Offset.zero,
    builder: (context) {
      Widget action(String text, bool value) {
        void finish() => Navigator.pop(context, value);
        if (cupertino) {
          return CupertinoDialogAction(
            onPressed: finish,
            isDestructiveAction: value && destructive,
            child: Text(text),
          );
        }
        return TextButton(
          onPressed: finish,
          style: value && destructive
              ? TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                )
              : null,
          child: Text(text),
        );
      }

      return AlertDialog.adaptive(
        scrollable: true,
        title: Text(title),
        content: Text(message),
        actions: [action(cancel, false), action(accept, true)],
      );
    },
  );
  return result ?? false;
}
