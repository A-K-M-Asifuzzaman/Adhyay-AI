import 'package:adhyay/app/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

void main() {
  testWidgets('phone shell has five tabs and switches between them', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byType(NavigationDestination), findsNWidgets(5));
    expect(find.text('Learn from the page, not from guesses.'), findsOneWidget);

    for (final (tab, title) in [
      ('Learn', 'Your library'),
      ('AI Teacher', 'Ask about a page you are reading'),
      ('Practice', 'No practice sets yet'),
      ('Profile', 'Appearance'),
      ('Home', 'How a lesson works'),
    ]) {
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(tab),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget, reason: tab);
    }
  });

  testWidgets('tablet and landscape layouts use a navigation rail', (
    tester,
  ) async {
    await pumpApp(tester, size: tablet);
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    await tester.tap(find.text('Practice'));
    await tester.pumpAndSettle();
    expect(find.text('No practice sets yet'), findsOneWidget);
  });

  testWidgets('Bangla locale renders Bangla navigation and copy', (
    tester,
  ) async {
    await pumpApp(tester, prefs: {'settings.locale': 'bn'});
    for (final label in ['হোম', 'শেখা', 'এআই শিক্ষক', 'অনুশীলন', 'প্রোফাইল']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('অনুমান নয়, বইয়ের পাতা থেকে শেখো।'), findsOneWidget);
  });

  for (final size in [smallPhone, tablet]) {
    testWidgets(
      'every tab survives 200% text on ${size.width.toInt()}dp without overflow',
      (tester) async {
        await pumpApp(tester, size: size, textScale: 2);
        final nav = find.byType(
          size == tablet ? NavigationRail : NavigationBar,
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
            find.byType(CustomScrollView).last,
            const Offset(0, -3000),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: tab);
        }
      },
    );
  }

  testWidgets('touch targets in the shell are at least 48dp', (tester) async {
    await pumpApp(tester);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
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
