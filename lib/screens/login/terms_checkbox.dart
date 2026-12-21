import 'package:flutter/material.dart';

class TermsCheckbox extends StatelessWidget {
  const TermsCheckbox(
      {super.key,
      required this.value,
      required this.onChanged,
      required this.onTermsTap});

  final bool value;
  final ValueChanged<bool?> onChanged;
  final VoidCallback onTermsTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Checkbox.adaptive(
          value: value,
          onChanged: onChanged,
          semanticLabel: '同意用户须知',
          activeColor: theme.colorScheme.primary,
        ),
        Expanded(
            child:
                Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
          ExcludeSemantics(
              child: InkWell(
            onTap: () => onChanged(!value),
            child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text('我已阅读并同意',
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant))),
          )),
          TextButton(
            onPressed: onTermsTap,
            style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                minimumSize: const Size(44, 44),
                textStyle: theme.textTheme.labelLarge?.copyWith(fontSize: 14)),
            child: const Text('用户须知'),
          ),
        ])),
      ],
    );
  }
}
