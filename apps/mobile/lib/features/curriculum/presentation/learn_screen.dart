import 'package:flutter/material.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/tab_page.dart';

/// The library. Books are listed only from the verified catalogue (S3); until then it is
/// honestly empty rather than filled with sample titles.
class LearnScreen extends StatelessWidget {
  const LearnScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return TabPage(
      title: l10n.learnTitle,
      children: [
        EmptyState(
          icon: Icons.auto_stories_outlined,
          title: l10n.learnEmptyTitle,
          body: l10n.learnEmptyBody,
        ),
      ],
    );
  }
}
