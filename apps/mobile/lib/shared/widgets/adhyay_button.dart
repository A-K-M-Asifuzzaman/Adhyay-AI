import 'package:flutter/material.dart';

import '../../design/aurora/aurora_motion.dart';

enum AdhyayButtonVariant { primary, secondary, quiet }

/// The single button component. One primary button per view.
///
/// While [loading], the button is disabled and announces progress, which
/// prevents duplicate submissions without changing its size.
class AdhyayButton extends StatelessWidget {
  const AdhyayButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.variant = AdhyayButtonVariant.primary,
    this.loading = false,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final AdhyayButtonVariant variant;
  final bool loading;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final action = loading ? null : onPressed;
    final leading = loading
        ? SizedBox.square(
            dimension: 18,
            child: ExcludeSemantics(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                value: auroraLoadingValue(context),
              ),
            ),
          )
        : (icon == null ? null : Icon(icon, size: 20));
    final text = Text(label, textAlign: TextAlign.center);
    final Widget button = switch (variant) {
      AdhyayButtonVariant.primary =>
        leading == null
            ? FilledButton(onPressed: action, child: text)
            : FilledButton.icon(onPressed: action, icon: leading, label: text),
      AdhyayButtonVariant.secondary =>
        leading == null
            ? OutlinedButton(onPressed: action, child: text)
            : OutlinedButton.icon(
                onPressed: action,
                icon: leading,
                label: text,
              ),
      AdhyayButtonVariant.quiet =>
        leading == null
            ? TextButton(onPressed: action, child: text)
            : TextButton.icon(onPressed: action, icon: leading, label: text),
    };
    return Semantics(
      liveRegion: loading,
      child: expand ? SizedBox(width: double.infinity, child: button) : button,
    );
  }
}
