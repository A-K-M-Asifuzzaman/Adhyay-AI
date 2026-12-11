import 'package:adhyay/app/app.dart';
import 'package:adhyay/app/router.dart';
import 'package:adhyay/app/shell.dart';
import 'package:adhyay/app/theme/theme.dart';
import 'package:adhyay/design/aurora/aurora_v3_components.dart';
import 'package:adhyay/features/reader/presentation/reader_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

void main() {
  testWidgets(
    'phone shell has five Aurora 3.0 tabs with central featured AI Teacher',
    (tester) async {
      await pumpApp(tester);
      expect(find.byType(AuroraV3NavigationBar), findsOneWidget);
      expect(find.byType(AuroraV3NavigationRail), findsNothing);
      final bar = tester.widget<AuroraV3NavigationBar>(
        find.byType(AuroraV3NavigationBar),
      );
      expect(bar.items, hasLength(5));
      expect(bar.items.map((i) => i.label).toList(), [
        'Home',
        'Learn',
        'AI Teacher',
        'Practice',
        'Profile',
      ]);
      expect(bar.items[2].featured, isTrue, reason: 'central AI Teacher');
      expect(
        find.text('Learn from the page, not from guesses.'),
        findsOneWidget,
      );

      for (final (tab, title) in [
        ('Learn', 'Your library'),
        ('AI Teacher', 'What are you curious about?'),
        ('Practice', 'No practice sets yet'),
        ('Profile', 'Appearance'),
        ('Home', 'How a lesson works'),
      ]) {
        await tester.tap(
          find.descendant(
            of: find.byType(AuroraV3NavigationBar),
            matching: find.text(tab),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget, reason: tab);
      }
    },
  );

  testWidgets(
    'profile tab stays inside shell and preserves previous tab state',
    (tester) async {
      await pumpApp(tester);
      final router = ProviderScope.containerOf(
        tester.element(find.byType(AdhyayApp)),
      ).read(routerProvider);

      // Open a section inside Learn, then visit Profile and return to Learn.
      router.go(Routes.section('demo-ch-1', 'demo-sec-1-1'));
      await tester.pumpAndSettle();
      expect(find.byType(ReaderScreen), findsOneWidget);

      await tester.tap(find.byTooltip('Profile and settings'));
      await tester.pumpAndSettle();
      expect(find.text('Appearance'), findsOneWidget);
      expect(
        find.byType(AuroraV3NavigationBar),
        findsOneWidget,
        reason: 'Profile is a primary shell destination',
      );
      expect(find.byType(BackButton), findsNothing);

      await tester.tap(
        find.descendant(
          of: find.byType(AuroraV3NavigationBar),
          matching: find.text('Learn'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byType(ReaderScreen),
        findsOneWidget,
        reason: 'Learn stack survived switching to Profile',
      );
    },
  );

  testWidgets('deep linking opens every primary destination directly', (
    tester,
  ) async {
    await pumpApp(tester);
    final router = ProviderScope.containerOf(
      tester.element(find.byType(AdhyayApp)),
    ).read(routerProvider);

    for (final (route, expectedIndex, expectedText) in [
      (Routes.profile, 4, 'Appearance'),
      (Routes.teacher, 2, 'What are you curious about?'),
      (Routes.practice, 3, 'No practice sets yet'),
      (Routes.learn, 1, 'Your library'),
      (Routes.home, 0, 'How a lesson works'),
    ]) {
      router.go(route);
      await tester.pumpAndSettle();
      final bar = tester.widget<AuroraV3NavigationBar>(
        find.byType(AuroraV3NavigationBar),
      );
      expect(bar.selectedIndex, expectedIndex, reason: route);
      expect(find.text(expectedText), findsOneWidget, reason: route);
    }
  });

  testWidgets(
    'Android system back pops sub-routes first and returns non-Home roots to Home',
    (tester) async {
      await pumpApp(tester);
      final router = ProviderScope.containerOf(
        tester.element(find.byType(AdhyayApp)),
      ).read(routerProvider);

      // Push a nested route under Learn; system back must pop back to Learn root.
      router.go(Routes.learn);
      await tester.pumpAndSettle();
      router.push(Routes.official);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<AuroraV3NavigationBar>(find.byType(AuroraV3NavigationBar))
            .selectedIndex,
        1,
      );
      expect(find.text('Your library'), findsOneWidget);

      // At Learn root, system back returns smoothly to Home (index 0).
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<AuroraV3NavigationBar>(find.byType(AuroraV3NavigationBar))
            .selectedIndex,
        0,
      );

      // At Profile root, system back also returns smoothly to Home.
      router.go(Routes.profile);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<AuroraV3NavigationBar>(find.byType(AuroraV3NavigationBar))
            .selectedIndex,
        4,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<AuroraV3NavigationBar>(find.byType(AuroraV3NavigationBar))
            .selectedIndex,
        0,
      );
    },
  );

  testWidgets(
    'bottom navigation hides smoothly when keyboard opens so composer stays clear',
    (tester) async {
      await pumpApp(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(AuroraV3NavigationBar),
          matching: find.text('AI Teacher'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AuroraV3NavigationBar), findsOneWidget);

      // Simulate on-screen keyboard open while on AI Teacher: bottom bar hides and
      // composer stays unobstructed.
      tester.view.viewInsets = FakeViewPadding(
        bottom: 300 * tester.view.devicePixelRatio,
      );
      await pumpApp(tester);
      final router = ProviderScope.containerOf(
        tester.element(find.byType(AdhyayApp)),
      ).read(routerProvider);
      router.go(Routes.teacher);
      await tester.pumpAndSettle();
      expect(find.byType(AuroraV3NavigationBar), findsNothing);
      expect(find.byType(TextField), findsOneWidget);

      // Dismiss keyboard: navigation bar returns cleanly.
      tester.view.viewInsets = FakeViewPadding.zero;
      await pumpApp(tester);
      expect(find.byType(AuroraV3NavigationBar), findsOneWidget);
      expect(
        AppShell.hideBottomBarForPath('/practice/set/1/attempt/2'),
        isTrue,
      );
      expect(AppShell.hideBottomBarForPath(Routes.teacher), isFalse);
    },
  );

  testWidgets('tablets use compact rail and wide screens use extended rail', (
    tester,
  ) async {
    await pumpApp(tester, size: tablet);
    expect(find.byType(AuroraV3NavigationRail), findsOneWidget);
    expect(find.byType(AuroraV3NavigationBar), findsNothing);
    expect(
      tester
          .widget<AuroraV3NavigationRail>(find.byType(AuroraV3NavigationRail))
          .extended,
      isFalse,
    );
    await tester.tap(find.text('Practice'));
    await tester.pumpAndSettle();
    expect(find.text('No practice sets yet'), findsOneWidget);

    await pumpApp(tester, size: const Size(1280, 800));
    expect(
      tester
          .widget<AuroraV3NavigationRail>(find.byType(AuroraV3NavigationRail))
          .extended,
      isTrue,
    );
  });

  testWidgets('Bangla locale renders all five Bangla tabs and copy', (
    tester,
  ) async {
    await pumpApp(tester, prefs: {'settings.locale': 'bn'});
    for (final label in ['হোম', 'শেখা', 'এআই শিক্ষক', 'অনুশীলন', 'প্রোফাইল']) {
      expect(
        find.descendant(
          of: find.byType(AuroraV3NavigationBar),
          matching: find.text(label),
        ),
        findsOneWidget,
      );
    }
    expect(find.byTooltip('প্রোফাইল ও সেটিংস'), findsOneWidget);
    expect(find.text('অনুমান নয়, বইয়ের পাতা থেকে শেখো।'), findsOneWidget);
  });

  for (final size in [smallPhone, tablet]) {
    testWidgets(
      'all five tabs survive 200% text on ${size.width.toInt()}dp without overflow',
      (tester) async {
        await pumpApp(tester, size: size, textScale: 2);
        final nav = find.byType(
          size == tablet ? AuroraV3NavigationRail : AuroraV3NavigationBar,
        );
        for (final tab in [
          'Learn',
          'AI Teacher',
          'Practice',
          'Profile',
          'Home',
        ]) {
          await tester.tap(find.descendant(of: nav, matching: find.text(tab)));
          await tester.pumpAndSettle();
          await tester.drag(
            find.byType(CustomScrollView).hitTestable().first,
            const Offset(0, -3000),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: tab);
        }
      },
    );
  }

  testWidgets('touch targets in the five-tab shell are at least 48dp', (
    tester,
  ) async {
    await pumpApp(tester);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  });

  testWidgets('reduced motion and lightweight appearance disable tab tickers', (
    tester,
  ) async {
    // First confirm normal motion actively animates tab selection.
    await pumpApp(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(AuroraV3NavigationBar),
        matching: find.text('AI Teacher'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpAndSettle();

    // Under reduced motion + lightweight appearance, switching tabs settles in 0ms
    // with zero ongoing tickers.
    await pumpApp(
      tester,
      prefs: {'settings.reduce_motion': true, 'settings.lightweight': true},
    );
    await tester.tap(
      find.descendant(
        of: find.byType(AuroraV3NavigationBar),
        matching: find.text('AI Teacher'),
      ),
    );
    // Two zero-duration pumps flush GoRouter's route change without advancing clock.
    await tester.pump();
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('motion collapses to zero when the OS requests reduced motion', (
    tester,
  ) async {
    late Duration normal, reduced;
    await tester.pumpWidget(
      Builder(
        builder: (context) {
          normal = motion(context);
          return MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Builder(
              builder: (context) {
                reduced = motion(context);
                return const SizedBox();
              },
            ),
          );
        },
      ),
    );
    expect(normal, const Duration(milliseconds: 200));
    expect(reduced, Duration.zero);
  });
}
