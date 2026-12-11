import 'dart:math';

import 'package:adhyay/features/account/presentation/sign_in_screen.dart';
import 'package:adhyay/features/curriculum/presentation/choose_book_screen.dart';
import 'package:adhyay/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// V2 learning loop on a device (F-03 to F-06) against a disposable local backend and the
/// Firebase Auth Emulator (never the instructor stack). Run with:
///
///   --dart-define=ADHYAY_DATA_SOURCE=api
///   --dart-define=ADHYAY_AUTH_EMULATOR=127.0.0.1:9099
///   --dart-define=ADHYAY_EDITION_ID=demo-original-2026
///
/// A new learner practises (all answers wrong on purpose), then sees the evidence-based
/// insights, makes a study plan and changes it, turns mistakes into flashcards and reviews
/// one, writes a note and opens the voice sheet (the native plugin asks the system for
/// speech permission; no speech is assumed in a simulator). Prints ADHYAY_SHOT lines for tool/capture_screenshots.sh.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> settle(WidgetTester tester, [int ms = 800]) async {
    await tester.pumpAndSettle();
    await Future<void>.delayed(Duration(milliseconds: ms));
    await tester.pumpAndSettle();
  }

  Future<void> waitFor(
    WidgetTester tester,
    Finder finder, {
    int seconds = 20,
  }) async {
    for (var i = 0; i < seconds * 4; i++) {
      if (finder.evaluate().isNotEmpty) return;
      await Future<void>.delayed(const Duration(milliseconds: 250));
      await tester.pump();
    }
    debugPrint('ADHYAY_SHOT:zz-timed-out');
    await Future<void>.delayed(const Duration(milliseconds: 2200));
    expect(finder, findsWidgets, reason: 'timed out waiting');
  }

  Future<void> shot(String name) async {
    debugPrint('ADHYAY_SHOT:$name');
    await Future<void>.delayed(const Duration(milliseconds: 2200));
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      250,
      scrollable: find.byType(Scrollable).hitTestable().first,
    );
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> tapNav(WidgetTester tester, String label) async {
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(label),
      ),
    );
    await settle(tester);
  }

  testWidgets('learning loop: practise, insights, plan, flashcards, notes, voice', (
    tester,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs.setString('settings.locale', 'en');
    await app.main();
    await settle(tester);
    // A session left by an earlier run: sign it out first.
    if (find.byType(SignInScreen).evaluate().isEmpty) {
      await waitFor(tester, find.byTooltip('Profile and settings'));
      await tester.tap(find.byTooltip('Profile and settings').first);
      await settle(tester);
      await tapVisible(tester, find.text('Sign out'));
    }
    await waitFor(tester, find.byType(SignInScreen));
    final id = Random.secure().nextInt(1 << 32).toRadixString(16);
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'learner-loop-$id@example.test',
    );
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'pw-$id-${Random.secure().nextInt(1 << 30)}',
    );
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester);
    await tester.tap(find.text('Create account'));
    await waitFor(tester, find.byType(NavigationBar));
    await tapNav(tester, 'Learn');
    await waitFor(tester, find.text('Choose class and subject'));
    await tester.tap(find.text('Choose class and subject'));
    await waitFor(tester, find.text('Class 6'));
    await tester.tap(find.text('Class 6'));
    await tester.tap(find.text('English'));
    await settle(tester);
    final subject = find.descendant(
      of: find.byType(ChooseBookScreen),
      matching: find.byType(ListTile),
    );
    await waitFor(tester, subject);
    await tester.ensureVisible(subject.first);
    await tester.pumpAndSettle();
    await tester.tap(subject.first);
    await settle(tester);
    await waitFor(tester, find.text('Open chapter'));

    // Practise twice, choosing the last option each time (mostly wrong, on purpose).
    for (var round = 0; round < 2; round++) {
      await tapNav(tester, 'Practice');
      await waitFor(tester, find.text('My learning'));
      await tapVisible(tester, find.text('Start practice').first);
      await waitFor(tester, find.textContaining('Question 1 of'));
      for (var q = 0; q < 4; q++) {
        final options = find.byType(RadioListTile<String>);
        if (options.evaluate().isNotEmpty) {
          await tester.tap(options.last);
          await settle(tester, 200);
        }
        if (find.text('Next').evaluate().isEmpty) break;
        await tapVisible(tester, find.text('Next'));
      }
      await tapVisible(tester, find.text('Review answers'));
      await tapVisible(tester, find.text('Submit answers'));
      await waitFor(tester, find.byType(AlertDialog));
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Submit answers'),
        ),
      );
      await waitFor(
        tester,
        find.textContaining(RegExp(r'^\d+ of \d+ correct$')),
      );
      if (round == 0) await shot('loop-01-result');
      await tapVisible(tester, find.text('Back to practice'));
    }

    // The practice hub and the evidence-based next step.
    await tester.scrollUntilVisible(
      find.text('My learning'),
      -250,
      scrollable: find.byType(Scrollable).hitTestable().first,
    );
    await settle(tester);
    await shot('loop-02-practice-hub');
    await tapVisible(tester, find.text('My learning'));
    await waitFor(tester, find.text('Mastery by topic'));
    await shot('loop-03-insights');
    await tester.pageBack();
    await settle(tester);

    // Study plan: create, then mark one activity done.
    await tapVisible(tester, find.text('Study plan'));
    await waitFor(tester, find.text('Make my plan'));
    await tapVisible(tester, find.text('Choose a date'));
    await tester.tap(find.text('OK'));
    await settle(tester);
    await tapVisible(tester, find.byType(CheckboxListTile).first);
    await tapVisible(tester, find.text('Make my plan'));
    await waitFor(tester, find.textContaining('days left'));
    await shot('loop-04-plan');
    await tester.tap(find.byTooltip('Change').first);
    await settle(tester);
    await tester.tap(find.text('Mark as done').last);
    await waitFor(tester, find.byIcon(Icons.check_circle));
    await shot('loop-05-plan-done');
    await tester.pageBack();
    await settle(tester);

    // Flashcards from mistakes, then one review.
    await tapVisible(tester, find.text('Flashcards'));
    await waitFor(tester, find.text('Make cards from my mistakes'));
    await tapVisible(tester, find.text('Make cards from my mistakes'));
    await waitFor(tester, find.textContaining('new cards from your mistakes'));
    await tapVisible(tester, find.text('Review due cards'));
    await waitFor(tester, find.text('Show answer'));
    await shot('loop-06-card-front');
    await tester.tap(find.text('Show answer'));
    await settle(tester);
    await shot('loop-07-card-back');
    await tester.tap(find.text('Good'));
    await settle(tester);
    await tester.pageBack();
    await settle(tester);

    // A note for the chapter.
    await tapVisible(tester, find.text('My notes'));
    await tester.tap(find.text('New note'));
    await settle(tester);
    await tester.enterText(
      find.byType(TextField).last,
      'Condensation: vapour cools into drops.',
    );
    await tester.tap(find.text('Save'));
    await waitFor(tester, find.text('Condensation: vapour cools into drops.'));
    await shot('loop-08-notes');
    await tester.pageBack();
    await settle(tester);

    // Voice: the native plugins load and the sheet can always be cancelled.
    await tapNav(tester, 'AI Teacher');
    await waitFor(tester, find.byTooltip('Ask by voice'));
    await tester.tap(find.byTooltip('Ask by voice'));
    await settle(tester, 2500);
    await shot('loop-09-voice');
    // iOS asks for Speech Recognition permission with Adhyay's usage text; a simulator
    // cannot grant it (simctl has no such service) and a test cannot tap a system dialog.
    // Speech itself is verified by a person on a phone (docs/v2/device/V2-DEVICE-TEST-PACKAGE.md).
    debugPrint(
      'ADHYAY_NOTE:voice sheet opened; the system speech permission prompt needs a person',
    );
  });
}
