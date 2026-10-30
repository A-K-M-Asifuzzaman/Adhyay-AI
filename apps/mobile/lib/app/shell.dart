import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../l10n/generated/app_localizations.dart';
import 'theme/palette.dart';

/// Four primary destinations: a bottom bar on phones, a side rail from 600dp (tablets,
/// landscape phones) so content keeps a comfortable reading width. Profile is reached from
/// the profile button on every primary screen.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});

  static const railBreakpoint = 600.0;

  final StatefulNavigationShell shell;

  void _select(int index) =>
      // Re-tapping the current tab returns it to its root.
      shell.goBranch(index, initialLocation: index == shell.currentIndex);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final destinations = [
      (Icons.home_outlined, Icons.home_rounded, l10n.tabHome),
      (Icons.auto_stories_outlined, Icons.auto_stories, l10n.tabLearn),
      (Icons.forum_outlined, Icons.forum, l10n.tabTeacher),
      (Icons.quiz_outlined, Icons.quiz, l10n.tabPractice),
    ];
    final wide = MediaQuery.sizeOf(context).width >= railBreakpoint;

    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            SafeArea(
              right: false,
              child: NavigationRail(
                selectedIndex: shell.currentIndex,
                onDestinationSelected: _select,
                labelType: NavigationRailLabelType.all,
                groupAlignment: -0.85,
                destinations: [
                  for (final (icon, selected, label) in destinations)
                    NavigationRailDestination(
                      icon: Icon(icon),
                      selectedIcon: Icon(selected),
                      label: Text(label),
                    ),
                ],
              ),
            ),
            VerticalDivider(width: 1, color: context.palette.border),
            Expanded(child: shell),
          ],
        ),
      );
    }
    return Scaffold(
      body: shell,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: context.palette.border)),
        ),
        child: NavigationBar(
          selectedIndex: shell.currentIndex,
          onDestinationSelected: _select,
          destinations: [
            for (final (icon, selected, label) in destinations)
              NavigationDestination(
                icon: Icon(icon),
                selectedIcon: Icon(selected),
                label: label,
              ),
          ],
        ),
      ),
    );
  }
}
