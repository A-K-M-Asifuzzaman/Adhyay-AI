import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/palette.dart';
import '../../../core/content/models.dart';
import '../../../l10n/generated/app_localizations.dart';

/// One section as a stop on the chapter's river. A Material ListTile, so the whole row is
/// the 48dp+ target and its tap action reaches screen readers unchanged.
class SectionTile extends StatelessWidget {
  const SectionTile({super.key, required this.section, required this.current});

  final Section section;
  final bool current;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      minTileHeight: 56,
      selected: current,
      selectedColor: p.textPrimary,
      leading: ExcludeSemantics(
        child: Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: current ? p.action : p.surface,
            border: Border.all(
              color: current ? p.action : p.outlineStrong,
              width: 1.5,
            ),
          ),
        ),
      ),
      title: Text(section.title),
      subtitle: section.blocks == null
          ? Text(AppLocalizations.of(context).learnPdfOnly)
          : null,
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.go(Routes.section(section.chapterId, section.id)),
    );
  }
}
