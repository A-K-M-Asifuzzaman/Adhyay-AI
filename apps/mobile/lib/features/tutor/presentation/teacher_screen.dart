import 'package:flutter/material.dart';

import '../../../app/theme/theme.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/widgets/adhyay_text_field.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/tab_page.dart';

/// The AI teacher. Questions are scoped to an open chapter, so the composer stays
/// disabled (and says why) until a book is open.
class TeacherScreen extends StatelessWidget {
  const TeacherScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return TabPage(
      title: l10n.teacherTitle,
      children: [
        EmptyState(
          icon: Icons.forum_outlined,
          title: l10n.teacherEmptyTitle,
          body: l10n.teacherEmptyBody,
        ),
        const SizedBox(height: Space.sm),
        AdhyayTextField(
          label: l10n.teacherComposerLabel,
          helper: l10n.teacherComposerHelper,
          enabled: false,
          maxLines: 3,
        ),
      ],
    );
  }
}
