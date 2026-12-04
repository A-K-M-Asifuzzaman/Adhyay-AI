import 'package:adhyay/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// On-device journey through the shell: every tab in Daylight, Profile from the profile
/// button, a theme switch, then every tab in the Dark theme.
///
/// At each screen it prints `ADHYAY_SHOT:<name>` and holds briefly so a host script can
/// capture a real simulator frame (`xcrun simctl io booted screenshot`), see
/// apps/mobile/README.md. In-process screenshots are blank on the iOS simulator.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('four-tab shell and profile in both themes', (tester) async {
    // Start from a clean install state; the theme choice persists between runs.
    (await SharedPreferences.getInstance()).clear();
    await app.main();
    await tester.pumpAndSettle();

    final nav = find.byType(NavigationBar);
    Future<void> visit(String tab, String expected, String shot) async {
      await tester.tap(find.descendant(of: nav, matching: find.text(tab)));
      // The Profile tab polls the live API; allow the request to finish.
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      await Future<void>.delayed(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(find.text(expected), findsWidgets, reason: tab);
      debugPrint('ADHYAY_SHOT:$shot');
      await Future<void>.delayed(const Duration(milliseconds: 2500));
    }

    const tabs = [
      ('Home', 'How a lesson works', 'home'),
      ('Learn', 'Your library', 'learn'),
      ('AI Teacher', "What are you curious about?", 'teacher'),
      ('Practice', 'No practice sets yet', 'practice'),
    ];

    for (final (tab, expected, name) in tabs) {
      await visit(tab, expected, 'light-$name');
    }

    await tester.tap(
      find.byTooltip('Profile and settings').hitTestable().first,
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await Future<void>.delayed(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.text('Appearance'), findsOneWidget);
    debugPrint('ADHYAY_SHOT:light-profile');
    await Future<void>.delayed(const Duration(milliseconds: 2500));

    // Aurora's Appearance setting: System / Light / Dark (the old Night Sky theme was removed).
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(Theme.of(tester.element(nav)).brightness, Brightness.dark);

    for (final (tab, expected, name) in tabs.reversed) {
      await visit(tab, expected, 'dark-$name');
    }
  });
}
