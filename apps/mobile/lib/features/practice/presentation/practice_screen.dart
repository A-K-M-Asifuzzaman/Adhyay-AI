import 'package:flutter/material.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/tab_page.dart';

class PracticeScreen extends StatelessWidget {
  const PracticeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return TabPage(
      title: l10n.practiceTitle,
      children: [
        EmptyState(
          icon: Icons.quiz_outlined,
          title: l10n.practiceEmptyTitle,
          body: l10n.practiceEmptyBody,
        ),
      ],
    );
  }
}
