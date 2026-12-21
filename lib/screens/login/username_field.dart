import 'package:flutter/material.dart';
import 'autofill_menu.dart';

class UsernameField extends StatelessWidget {
  final FormFieldSetter<String> onSaved;
  final FormFieldValidator<String> validator;
  final bool readOnly;

  const UsernameField(
      {super.key,
      required this.onSaved,
      required this.validator,
      this.readOnly = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return TextFormField(
      readOnly: readOnly,
      contextMenuBuilder: loginContextMenu,
      autofillHints: const [AutofillHints.username],
      autocorrect: false,
      decoration: InputDecoration(
        filled: false,
        border: InputBorder.none,
        focusedBorder: InputBorder.none,
        errorBorder: InputBorder.none,
        focusedErrorBorder: InputBorder.none,
        enabledBorder: InputBorder.none,
        prefixIconConstraints: const BoxConstraints(minWidth: 49),
        contentPadding:
            const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        labelText: '学号、职工号或手机号',
        labelStyle: theme.textTheme.bodyMedium
            ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        prefixIcon: const Icon(Icons.person_outline_rounded, size: 21),
      ),
      style: theme.textTheme.bodyLarge,
      keyboardType: TextInputType.text,
      textInputAction: TextInputAction.next,
      onSaved: onSaved,
      validator: validator,
    );
  }
}
