import 'package:flutter/material.dart';

import '../../app/theme/palette.dart';
import '../../app/theme/theme.dart';

/// A bordered surface. Quiet by default; with [emphasis], the Jamdani signature: an ink
/// outline and a hard shadow, for the one or two surfaces a screen is about.
class AdhyayCard extends StatelessWidget {
  const AdhyayCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(Space.lg),
    this.semanticLabel,
    this.emphasis = false,
    this.color,
  });

  final bool emphasis;

  /// Fill; defaults to the surface.
  final Color? color;

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Radii.card),
      side: emphasis
          ? BorderSide(color: p.ink, width: 1.5)
          : BorderSide(color: p.border),
    );
    final content = Padding(padding: padding, child: child);
    final card = Material(
      color: color ?? p.surface,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
    return Semantics(
      container: true,
      button: onTap != null,
      label: semanticLabel,
      child: emphasis
          ? DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(Radii.card),
                boxShadow: inkShadow(p),
              ),
              child: card,
            )
          : card,
    );
  }
}
