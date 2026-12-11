import 'package:flutter/material.dart';

import '../../l10n/generated/app_localizations.dart';

/// Labelled text input with helper/error text and an accessible password reveal toggle.
class AdhyayTextField extends StatefulWidget {
  const AdhyayTextField({
    super.key,
    required this.label,
    this.controller,
    this.helper,
    this.validator,
    this.obscure = false,
    this.enabled = true,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.maxLines = 1,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController? controller;
  final String? helper;
  final FormFieldValidator<String>? validator;
  final bool obscure;
  final bool enabled;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final int maxLines;
  final ValueChanged<String>? onSubmitted;

  @override
  State<AdhyayTextField> createState() => _AdhyayTextFieldState();
}

class _AdhyayTextFieldState extends State<AdhyayTextField> {
  late bool _hidden = widget.obscure;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return TextFormField(
      controller: widget.controller,
      validator: widget.validator,
      enabled: widget.enabled,
      obscureText: _hidden,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      autofillHints: widget.autofillHints,
      maxLines: widget.obscure ? 1 : widget.maxLines,
      minLines: 1,
      onFieldSubmitted: widget.onSubmitted,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      style: Theme.of(context).textTheme.bodyLarge,
      decoration: InputDecoration(
        labelText: widget.label,
        helperText: widget.helper,
        helperMaxLines: 3,
        errorMaxLines: 3,
        suffixIcon: widget.obscure
            ? IconButton(
                tooltip: _hidden ? l10n.showPassword : l10n.hidePassword,
                icon: Icon(
                  _hidden
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                onPressed: () => setState(() => _hidden = !_hidden),
              )
            : null,
      ),
    );
  }
}
