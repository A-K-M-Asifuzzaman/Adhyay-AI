import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/palette.dart';
import '../../core/content/models.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../core/navigation/routes.dart';

/// One section as a stop on the chapter's river. A Material ListTile, so the whole row is
/// the 48dp+ target and its tap action reaches screen readers unchanged.
class SectionTile extends StatelessWidget {
  const SectionTile({
    super.key,
    required this.section,
    required this.current,
    this.onPressed,
  });

  final Section section;
  final bool current;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      minTileHeight: 56,
      selected: current,
      selectedColor: p.textPrimary,
      // A diamond knot, as on the Home map; the section being read is marigold.
      leading: ExcludeSemantics(
        child: SizedBox.square(
          dimension: 24,
          child: Center(
            child: Transform.rotate(
              angle: 0.785398,
              child: Container(
                width: 15,
                height: 15,
                decoration: BoxDecoration(
                  color: current ? p.accent : p.surface,
                  borderRadius: BorderRadius.circular(2),
                  border: Border.all(color: p.textPrimary, width: 1.6),
                ),
              ),
            ),
          ),
        ),
      ),
      title: Text(section.title),
      subtitle: section.blocks == null
          ? Text(AppLocalizations.of(context).learnPdfOnly)
          : null,
      trailing: const Icon(Icons.chevron_right),
      onTap:
          onPressed ??
          () => context.go(Routes.section(section.chapterId, section.id)),
    );
  }
}
