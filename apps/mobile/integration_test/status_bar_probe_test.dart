// QA-01-R1 (finding L08) native status-bar probe. Run only on an isolated simulator or
// emulator against a disposable backend (never the instructor session):
//   flutter test integration_test/status_bar_probe_test.dart -d <device> \
//     --dart-define=ADHYAY_DATA_SOURCE=api --dart-define=ADHYAY_API_BASE_URL=http://127.0.0.1:8036 \
//     --dart-define=ADHYAY_AUTH_EMULATOR=127.0.0.1:9219 \
//     --dart-define=ADHYAY_FIREBASE_PROJECT_ID=demo-adhyay-r1test \
//     --dart-define=ADHYAY_EDITION_ID=demo-original-2026
// Each step prints `QA01R1_SHOT:<name> <style Flutter last requested>` and holds the screen
// still so a host script can take a native screenshot (status bar included).
import 'dart:math';

import 'package:adhyay/app/app.dart';
import 'package:adhyay/core/settings/settings.dart';
import 'package:adhyay/features/curriculum/presentation/choose_book_screen.dart';
import 'package:adhyay/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('status bar over the AI Teacher (native capture)', (
    tester,
  ) async {
    expect(
      const String.fromEnvironment('ADHYAY_API_BASE_URL'),
      isNot(contains(':8016')),
      reason: 'never the instructor API',
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs.setString('settings.locale', 'en');
    await prefs.setString('settings.theme_mode', 'dark');

    Future<void> waitFor(Finder target) async {
      for (var i = 0; target.evaluate().isEmpty && i < 200; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(target, findsWidgets);
    }

    Future<void> tap(Finder target) async {
      await waitFor(target);
      await tester.ensureVisible(target.first);
      await tester.pump();
      await waitFor(target.hitTestable());
      await tester.tap(target.hitTestable().first);
      await tester.pumpAndSettle(const Duration(milliseconds: 16));
    }

    Future<void> shot(String name) async {
      await tester.pumpAndSettle();
      await Future<void>.delayed(const Duration(milliseconds: 600));
      final s = SystemChrome.latestStyle;
      debugPrint(
        'QA01R1_SHOT:$name statusBarBrightness=${s?.statusBarBrightness} '
        'statusBarIconBrightness=${s?.statusBarIconBrightness}',
      );
      await Future<void>.delayed(const Duration(milliseconds: 2400));
    }

    Future<void> nav(String label) => tap(
      find.descendant(
        of: find.byWidgetPredicate(
          (w) => w is NavigationBar || w is NavigationRail,
        ),
        matching: find.text(label),
      ),
    );

    await app.main();
    final fields = find.byType(TextFormField);
    final choose = find.text('Choose class and subject');
    final ready = find.text('Open chapter');
    bool started() => [
      fields,
      choose,
      ready,
    ].any((f) => f.hitTestable().evaluate().isNotEmpty);
    for (var i = 0; i < 200 && !started(); i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    await shot('00-start');
    if (fields.hitTestable().evaluate().isNotEmpty) {
      final learner = Random.secure().nextInt(1 << 32).toRadixString(16);
      await tester.enterText(fields.first, 'probe-$learner@example.test');
      await tester.enterText(fields.at(1), 'probe-pass-$learner');
      FocusManager.instance.primaryFocus?.unfocus();
      await tap(find.text('Create account'));
      await waitFor(choose);
    }
    if (ready.hitTestable().evaluate().isEmpty) {
      await tap(choose);
      await tap(find.text('Class 6'));
      await tap(find.text('English'));
      await tap(
        find.descendant(
          of: find.byType(ChooseBookScreen),
          matching: find.byType(ListTile),
        ),
      );
      await waitFor(ready);
    }

    await tap(ready);
    await shot('00-reader');
    if (const bool.fromEnvironment('QA01R1_WARM_PAPER')) {
      // UI-07's journey switched the reader to its light "Warm paper" appearance first.
      await tap(find.byTooltip('Show menu'));
      await tap(find.text('Reading appearance'));
      await tap(find.text('Warm paper'));
      await tap(find.text('Close'));
      await shot('00-reader-warm-paper');
    }
    await tap(find.byTooltip('Ask about this section'));
    await shot('01-teacher');
    await tap(find.byType(TextField));
    await shot('02-focused-keyboard');
    await tester.enterText(
      find.byType(TextField),
      'Describe the two changes of state.',
    );
    await shot('03-typed');
    await tap(find.byTooltip('Send question'));
    await waitFor(find.text('Read the excerpt'));
    FocusManager.instance.primaryFocus?.unfocus();
    await shot('04-answer-keyboard-closed');
    await tap(find.text('Read the excerpt'));
    await shot('05-evidence');
    await nav('Home');
    await shot('06-home');
    await nav('AI Teacher');
    await shot('07-teacher-again');
    if (const bool.fromEnvironment('QA01R1_RESEND')) {
      // Root-cause experiment: resend a style; if the bar recovers, the stale request was
      // Flutter's last-sent style, not a native divergence.
      SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.dark);
      await tester.pump();
      SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
      await shot('08-after-explicit-resend');
    }
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AdhyayApp)),
    );
    await container
        .read(settingsProvider.notifier)
        .setThemeMode(ThemeMode.light);
    await shot('09-theme-light');
    await container
        .read(settingsProvider.notifier)
        .setThemeMode(ThemeMode.dark);
    await shot('10-theme-dark');
    // The host backgrounds the app and brings it back on this marker.
    debugPrint('QA01R1_BACKGROUND');
    for (var i = 0; i < 160; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    await shot('11-resumed');
  });
}
