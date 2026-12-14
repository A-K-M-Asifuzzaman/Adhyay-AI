import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/navigation/routes.dart';
import '../design/aurora/aurora_motion.dart';
import '../design/aurora/aurora_v3_components.dart';
import '../design/aurora/aurora_v3_motion.dart';
import '../design/aurora/aurora_v3_tokens.dart';
import '../l10n/generated/app_localizations.dart';
import '../shared/offline_banner.dart';

/// Five primary destinations in the Aurora 3.0 application shell:
/// Home | Learn | AI Teacher (central featured) | Practice | Profile.
///
/// Uses [AuroraV3NavigationBar] on phones and [AuroraV3NavigationRail] from 600dp
/// (extended from 1120dp). Hides the bottom bar automatically when the keyboard is open
/// or on full-focus timed exam attempts, and intercepts Android system back on non-Home
/// tab roots to return smoothly to Home.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});

  static const railBreakpoint = 600.0;
  static const extendedRailBreakpoint = 1120.0;

  static const _primaryRoots = <String>{
    Routes.home,
    Routes.learn,
    Routes.teacher,
    Routes.practice,
    Routes.profile,
  };

  final StatefulNavigationShell shell;

  void _select(int index) {
    // Re-tapping the current tab returns that branch cleanly to its root.
    shell.goBranch(index, initialLocation: index == shell.currentIndex);
  }

  /// Context-aware visibility: never let the bottom bar crowd the keyboard/composer or
  /// distract during a timed assessment attempt.
  static bool hideBottomBarForPath(String path) => path.contains('/attempt/');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final currentPath = GoRouterState.of(context).uri.path;
    final atNonHomeRoot =
        shell.currentIndex != 0 && _primaryRoots.contains(currentPath);
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final hideBottomBar = keyboardOpen || hideBottomBarForPath(currentPath);
    final largeText = auroraLargeText(context);

    final items = [
      AuroraV3NavItem(
        icon: Icons.home_outlined,
        selectedIcon: Icons.home_rounded,
        label: l10n.tabHome,
      ),
      AuroraV3NavItem(
        icon: Icons.auto_stories_outlined,
        selectedIcon: Icons.auto_stories_rounded,
        label: l10n.tabLearn,
      ),
      AuroraV3NavItem(
        icon: Icons.auto_awesome_outlined,
        selectedIcon: Icons.auto_awesome_rounded,
        label: l10n.tabTeacher,
        featured: true,
      ),
      AuroraV3NavItem(
        icon: Icons.quiz_outlined,
        selectedIcon: Icons.quiz_rounded,
        label: l10n.tabPractice,
      ),
      AuroraV3NavItem(
        icon: Icons.person_outline_rounded,
        selectedIcon: Icons.person_rounded,
        label: l10n.profileTitle,
        tooltip: l10n.profileOpen,
      ),
    ];

    return PopScope(
      canPop: !atNonHomeRoot,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && atNonHomeRoot) {
          AuroraHaptics.trigger(AuroraHapticKind.selection);
          shell.goBranch(0);
        }
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= railBreakpoint;
          final extended =
              constraints.maxWidth >= extendedRailBreakpoint && !largeText;

          return Scaffold(
            backgroundColor: v3.canvas,
            body: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (wide)
                  SafeArea(
                    right: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AuroraSpace.sm,
                        AuroraSpace.sm,
                        AuroraSpace.xxs,
                        AuroraSpace.sm,
                      ),
                      child: AuroraV3NavigationRail(
                        items: items,
                        selectedIndex: shell.currentIndex,
                        onSelect: _select,
                        extended: extended,
                        header: _RailBrandMark(extended: extended),
                      ),
                    ),
                  ),
                Expanded(
                  key: const ValueKey('indexed-destinations'),
                  child: shell,
                ),
              ],
            ),
            bottomNavigationBar: wide || hideBottomBar
                ? null
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: AuroraSpace.md,
                        ),
                        child: OfflineBanner(),
                      ),
                      AuroraV3NavigationBar(
                        items: items,
                        selectedIndex: shell.currentIndex,
                        onSelect: _select,
                      ),
                    ],
                  ),
          );
        },
      ),
    );
  }
}

class _RailBrandMark extends StatelessWidget {
  const _RailBrandMark({required this.extended});

  final bool extended;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final dot = Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: v3.learningProgress.accent,
        shape: BoxShape.circle,
      ),
    );
    if (!extended) {
      return ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AuroraSpace.xxs),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              dot,
              const SizedBox(height: 4),
              Text(
                'অধ্যায়',
                style: v3.typography.label.copyWith(
                  color: v3.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AuroraSpace.sm,
          vertical: AuroraSpace.xxs,
        ),
        child: Row(
          children: [
            dot,
            const SizedBox(width: AuroraSpace.xs),
            Flexible(
              child: Text(
                'অধ্যায়',
                overflow: TextOverflow.ellipsis,
                style: v3.typography.title.copyWith(
                  color: v3.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                'Adhyay',
                overflow: TextOverflow.ellipsis,
                style: v3.typography.caption.copyWith(
                  color: v3.textTertiary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
