import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../design/aurora/aurora_glass.dart';
import '../design/aurora/aurora_motion.dart';
import '../design/aurora/aurora_tokens.dart';
import '../l10n/generated/app_localizations.dart';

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
    final media = MediaQuery.of(context);
    final width =
        (media.size.width - media.padding.horizontal - 32) / labels.length - 8;
    var tallest = 0.0;
    for (final label in labels) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textScaler: MediaQuery.textScalerOf(context),
        textDirection: Directionality.of(context),
      )..layout(maxWidth: width.clamp(1, double.infinity).toDouble());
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
    final tokens = AuroraTokens.of(context);
    final reduced = auroraReducedMotion(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= railBreakpoint;
        return Scaffold(
          body: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wide)
                SafeArea(
                  right: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
                    child: AuroraGlassPanel(
                      level: AuroraSurface.primary,
                      frosted: false,
                      radius: tokens.radiusXl,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: SizedBox(
                        width: auroraLargeText(context) ? 140 : 94,
                        child: NavigationRail(
                          backgroundColor: Colors.transparent,
                          scrollable: true,
                          selectedIndex: shell.currentIndex,
                          onDestinationSelected: _select,
                          labelType: NavigationRailLabelType.all,
                          groupAlignment: -1,
                          destinations: [
                            for (final (icon, selected, label) in destinations)
                              NavigationRailDestination(
                                icon: Icon(icon),
                                selectedIcon: Icon(selected),
                                label: Text(label, textAlign: TextAlign.center),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              Expanded(
                key: const ValueKey('indexed-destinations'),
                child: shell,
              ),
            ],
          ),
          bottomNavigationBar:
              wide || MediaQuery.viewInsetsOf(context).bottom > 0
              ? null
              : SafeArea(
                  top: false,
                  minimum: EdgeInsets.fromLTRB(
                    16,
                    0,
                    16,
                    auroraLargeText(context) ? 0 : 8,
                  ),
                  child: AuroraGlassPanel(
                    level: AuroraSurface.primary,
                    frosted: false,
                    radius: tokens.radiusXl,
                    padding: EdgeInsets.zero,
                    child: NavigationBar(
                      backgroundColor: Colors.transparent,
                      animationDuration: reduced
                          ? Duration.zero
                          : tokens.motionBase,
                      height: barHeight(context, [
                        for (final (_, _, l) in destinations) l,
                      ]),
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
                ),
        );
      },
    );
  }
}
