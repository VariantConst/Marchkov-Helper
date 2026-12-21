import 'package:flutter/material.dart';
import 'autofill_menu.dart';

class PasswordField extends StatefulWidget {
  final FormFieldSetter<String> onSaved;
  final FormFieldValidator<String> validator;
  final bool readOnly;

  final VoidCallback? onSubmitted;

  const PasswordField(
      {super.key,
      this.onSubmitted,
      required this.onSaved,
      required this.validator,
      this.readOnly = false});

  @override
  PasswordFieldState createState() => PasswordFieldState();
}

class PasswordFieldState extends State<PasswordField> {
  bool _obscureText = true;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return TextFormField(
      readOnly: widget.readOnly,
      contextMenuBuilder: loginContextMenu,
      autofillHints: const [AutofillHints.password],
      keyboardType: TextInputType.visiblePassword,
      autocorrect: false,
      enableSuggestions: false,
      smartDashesType: SmartDashesType.disabled,
      smartQuotesType: SmartQuotesType.disabled,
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
        labelText: '密码',
        labelStyle: theme.textTheme.bodyMedium
            ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
        suffixIcon: Padding(
            padding: const EdgeInsets.only(right: 6),
            child: IconButton(
              tooltip: _obscureText ? "显示密码" : "隐藏密码",
              icon: Icon(
                _obscureText ? Icons.visibility : Icons.visibility_off,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              onPressed: () {
                setState(() {
                  _obscureText = !_obscureText;
                });
              },
            )),
      ),
      style: theme.textTheme.bodyLarge,
      onFieldSubmitted: (_) => widget.onSubmitted?.call(),
      textInputAction: TextInputAction.done,
      obscureText: _obscureText,
      onSaved: widget.onSaved,
      validator: widget.validator,
    );
  }
}
