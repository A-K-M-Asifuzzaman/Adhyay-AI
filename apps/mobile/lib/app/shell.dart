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

  /// Tall enough for every label at the learner's text size. Bengali labels such as
  /// "এআই শিক্ষক" wrap to two lines at large sizes; a fixed height clipped them. Labels are
  /// never shrunk or capped: the bar grows instead (never below the theme's 72dp).
  static double barHeight(BuildContext context, List<String> labels) {
    final theme = Theme.of(context).navigationBarTheme;
    final style = theme.labelTextStyle?.resolve({WidgetState.selected});
    // Each destination gets an equal share of the width (measured: 80dp at 320dp).
    final width = MediaQuery.sizeOf(context).width / labels.length;
    var tallest = 0.0;
    for (final label in labels) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textScaler: MediaQuery.textScalerOf(context),
        textDirection: Directionality.of(context),
      )..layout(maxWidth: width);
      tallest = tallest < painter.height ? painter.height : tallest;
      painter.dispose();
    }
    // Indicator (32) + gap (4) + label; the bar adds no padding of its own (measured: a
    // one-line Bengali label is 36dp and fits the 72dp bar exactly).
    final needed = 32 + 4 + tallest;
    final base = theme.height ?? 72;
    return needed > base ? needed : base;
  }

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
          height: barHeight(context, [for (final (_, _, l) in destinations) l]),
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
