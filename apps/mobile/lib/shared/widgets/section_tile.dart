import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/content/models.dart';
import '../../core/navigation/routes.dart';
import '../../design/aurora/aurora_v3_tokens.dart';
import '../../l10n/generated/app_localizations.dart';

/// One section as a stop on the chapter's journey. Uses Material ListTile so the whole row
/// is a 56dp+ touch target and its tap action reaches screen readers unchanged.
class SectionTile extends StatelessWidget {
  const SectionTile({
    super.key,
    required this.section,
    required this.current,
    this.onPressed,
    this.indexLabel,
  });

  final Section section;
  final bool current;
  final VoidCallback? onPressed;
  final String? indexLabel;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final isPdfOnly = section.blocks == null;
    final tile = ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AuroraSpace.sm,
        vertical: AuroraSpace.xxs,
      ),
      minTileHeight: 56,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AuroraRadius.md),
      ),
      selected: current,
      selectedTileColor: v3.learningProgress.surface.withValues(alpha: 0.72),
      selectedColor: v3.textPrimary,
      leading: ExcludeSemantics(
        child: Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: current ? v3.actionPrimary : v3.surfaceSubtle,
            borderRadius: BorderRadius.circular(AuroraRadius.sm),
            border: Border.all(
              color: current ? v3.actionPrimary : v3.borderSubtle,
              width: 1.2,
            ),
          ),
          child: indexLabel != null
              ? Text(
                  indexLabel!,
                  style: v3.typography.caption.copyWith(
                    color: current ? v3.onActionPrimary : v3.textSecondary,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                )
              : Transform.rotate(
                  angle: 0.785398,
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: current ? v3.onActionPrimary : v3.surface,
                      borderRadius: BorderRadius.circular(2),
                      border: Border.all(
                        color: current ? v3.onActionPrimary : v3.textSecondary,
                        width: 1.4,
                      ),
                    ),
                  ),
                ),
        ),
      ),
      title: Text(
        section.title,
        style: v3.typography.bodyLarge.copyWith(
          color: v3.textPrimary,
          fontWeight: current ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      subtitle: isPdfOnly
          ? Text(
              AppLocalizations.of(context).learnPdfOnly,
              style: v3.typography.caption.copyWith(color: v3.textSecondary),
            )
          : null,
      trailing: Icon(
        current ? Icons.play_arrow_rounded : Icons.chevron_right_rounded,
        color: current ? v3.actionText : v3.textTertiary,
      ),
      onTap:
          onPressed ??
          () => context.go(Routes.section(section.chapterId, section.id)),
    );

    final wrapped = Material(
      type: MaterialType.transparency,
      borderRadius: BorderRadius.circular(AuroraRadius.md),
      clipBehavior: Clip.antiAlias,
      child: tile,
    );

    if (!current) return wrapped;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AuroraRadius.md),
        border: Border.all(color: v3.learningProgress.border),
      ),
      child: wrapped,
    );
  }
}
