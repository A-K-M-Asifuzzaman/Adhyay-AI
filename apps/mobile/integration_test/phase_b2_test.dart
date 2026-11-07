import 'dart:io';
import 'dart:math';

import 'package:adhyay/features/account/presentation/sign_in_screen.dart';
import 'package:adhyay/features/curriculum/presentation/choose_book_screen.dart';
import 'package:adhyay/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Phase B2 on a device against the real local stack (FastAPI + PostgreSQL + Auth
/// Emulator), in two runs with `flutter test --no-uninstall`:
///
///   --dart-define=ADHYAY_B2_STEP=1   backend up: sign up, download the book, practise
///                                    (graded by the server), see progress, photo screen
///   --dart-define=ADHYAY_B2_STEP=2   backend STOPPED before launch: a fresh process
///                                    reads the downloaded book and its original PDF page
///   --dart-define=ADHYAY_B2_STEP=3   iOS only, after `xcrun simctl privacy <device> revoke
///                                    camera bd.adhyay.adhyay`: the denied camera is explained
///
/// Order: 1, (3), then stop the backend and run 2.
///
/// plus the ADHYAY_DATA_SOURCE / ADHYAY_AUTH_EMULATOR / ADHYAY_EDITION_ID defines.
/// Prints ADHYAY_SHOT lines for tool/capture_screenshots.sh.
const step = int.fromEnvironment('ADHYAY_B2_STEP');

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
    int seconds = 30,
  }) async {
    for (var i = 0; i < seconds * 4; i++) {
      if (finder.evaluate().isNotEmpty) return;
      await Future<void>.delayed(const Duration(milliseconds: 250));
      await tester.pump();
    }
    for (final e in find.byType(Text).hitTestable().evaluate().take(15)) {
      final w = e.widget as Text;
      debugPrint('ADHYAY_SCREEN:${w.data ?? w.textSpan?.toPlainText()}');
    }
    debugPrint('ADHYAY_SHOT:zz-b2-timed-out');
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

  testWidgets('step 1: download, practise, progress, photo', (tester) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs.setString('settings.locale', 'en');
    await app.main();
    await settle(tester);
    if (find.byType(SignInScreen).evaluate().isEmpty) {
      await tester.tap(find.byTooltip('Profile and settings').first);
      await settle(tester);
      await tapVisible(tester, find.text('Sign out'));
    }
    await waitFor(tester, find.byType(SignInScreen));
    final id = Random.secure().nextInt(1 << 32).toRadixString(16);
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'learner-b2-$id@example.test',
    );
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'pw-${Random.secure().nextInt(1 << 32)}',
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
    await tester.tap(subject.first);
    await settle(tester);

    // B2.1: download for offline reading.
    await waitFor(tester, find.text('Download for offline reading'));
    await shot('b2-01-learn-download');
    await tapVisible(tester, find.text('Download for offline reading'));
    await waitFor(tester, find.textContaining('Downloaded on'));
    await shot('b2-02-downloaded');

    // B2.2: a practice attempt graded by the server.
    await tapNav(tester, 'Practice');
    await waitFor(tester, find.text('Start practice'));
    await shot('b2-03-practice');
    await tapVisible(tester, find.text('Start practice'));
    await waitFor(tester, find.textContaining('Question 1 of'));
    await tester.tap(find.byType(RadioListTile<String>).first);
    await settle(tester);
    await shot('b2-04-question');
    await tapVisible(tester, find.text('Next'));
    await tester.tap(find.byType(RadioListTile<String>).at(1));
    await settle(tester);
    await tapVisible(tester, find.text('Review answers'));
    await waitFor(tester, find.textContaining('Answered 2 of'));
    await shot('b2-05-review');
    await tapVisible(tester, find.text('Submit answers'));
    await waitFor(tester, find.byType(AlertDialog));
    await shot('b2-06-confirm');
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Submit answers'),
      ),
    );
    await waitFor(tester, find.textContaining(RegExp(r'^\d+ of \d+ correct$')));
    debugPrint(
      'ADHYAY_B2:score ${(find.textContaining(RegExp(r'^\d+ of \d+ correct$')).evaluate().first.widget as Text).data}',
    );
    await shot('b2-07-result');
    await tapVisible(tester, find.text('Back to practice'));

    // B2.3: what the server recorded.
    await tapVisible(tester, find.text('Your progress'));
    await waitFor(tester, find.text('Recent practice'));
    await shot('b2-08-progress');
    await tester.pageBack();
    await settle(tester);

    // B2.4: the photo screen (the camera itself is checked in step 3).
    await tapNav(tester, 'AI Teacher');
    await tester.tap(find.byTooltip('Photo question'));
    await waitFor(tester, find.text('Take photo'));
    await shot('b2-09-photo');
    debugPrint('ADHYAY_B2:step1-done learner-b2-$id');
  }, skip: step != 1);

  // The system camera and its permission alert are other processes a Flutter test cannot
  // tap. On the iOS simulator the permission is set beforehand with
  // `xcrun simctl privacy <device> revoke|grant camera <bundle id>`: revoked exercises the
  // denied path; granted reaches the simulator's missing camera.
  testWidgets(
    'step 3: camera denied or unavailable is explained',
    (tester) async {
      await app.main();
      await settle(tester);
      await waitFor(tester, find.byType(NavigationBar));
      await tapNav(tester, 'AI Teacher');
      await tester.tap(find.byTooltip('Photo question'));
      await waitFor(tester, find.text('Take photo'));
      await tester.tap(find.text('Take photo'));
      final denied = find.textContaining('Camera access is off');
      final missing = find.textContaining('No camera is available');
      await waitFor(
        tester,
        find.byWidgetPredicate(
          (w) =>
              w is Text &&
              ((w.data ?? '').contains('Camera access is off') ||
                  (w.data ?? '').contains('No camera is available')),
        ),
      );
      final which = denied.evaluate().isNotEmpty ? 'denied' : 'unavailable';
      expect(find.text('Choose from library'), findsOneWidget);
      debugPrint('ADHYAY_B2:camera $which (${missing.evaluate().length})');
      await shot('b2-10-camera-$which');
    },
    skip: step != 3 || !Platform.isIOS,
  );

  testWidgets('step 2: no backend, a fresh process reads the download', (
    tester,
  ) async {
    await app.main();
    await settle(tester);
    await waitFor(tester, find.byType(NavigationBar));
    await tapNav(tester, 'Learn');
    await waitFor(tester, find.textContaining("You're offline"), seconds: 45);
    await shot('b2-11-offline-learn');
    await tapVisible(tester, find.text('Evaporation'));
    await waitFor(
      tester,
      find.text('Evaporation changes liquid water into water vapour.'),
    );
    await shot('b2-12-offline-reader');
    await tester.tap(find.byTooltip('Open original page'));
    await waitFor(
      tester,
      find.byWidgetPredicate(
        (w) =>
            w is Image &&
            (w.semanticLabel?.contains('original page D-7') ?? false),
      ),
    );
    await settle(tester, 1500); // paint the decoded page before the screenshot
    await shot('b2-13-offline-pdf');
    debugPrint('ADHYAY_B2:step2-done');
  }, skip: step != 2);
}
