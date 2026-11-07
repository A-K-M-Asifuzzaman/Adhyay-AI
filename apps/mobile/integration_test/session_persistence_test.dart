import 'dart:math';

import 'package:adhyay/features/account/presentation/sign_in_screen.dart';
import 'package:adhyay/features/curriculum/presentation/choose_book_screen.dart';
import 'package:adhyay/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Session persistence across a real app restart (CSE 464 §2.3), in two runs with
/// `flutter test --no-uninstall`, the app process ended in between:
///
///   --dart-define=ADHYAY_SESSION_STEP=1   sign up, choose a class
///   --dart-define=ADHYAY_SESSION_STEP=2   fresh process: still signed in, class kept
///
/// plus the usual ADHYAY_DATA_SOURCE / ADHYAY_AUTH_EMULATOR / ADHYAY_EDITION_ID defines.
const step = int.fromEnvironment('ADHYAY_SESSION_STEP');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> waitFor(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 80 && finder.evaluate().isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      await tester.pump();
    }
    if (finder.evaluate().isEmpty) {
      // Diagnostics: what is on screen instead.
      for (final e in find.byType(Text).hitTestable().evaluate().take(12)) {
        final w = e.widget as Text;
        debugPrint('ADHYAY_SCREEN:${w.data ?? w.textSpan?.toPlainText()}');
      }
    }
    expect(finder, findsWidgets);
  }

  Future<void> openLearn(WidgetTester tester) async {
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Learn'),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('step 1: sign up and choose a class', (tester) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs.setString('settings.locale', 'en');
    await app.main();
    await tester.pumpAndSettle();
    if (find.byType(SignInScreen).evaluate().isEmpty) {
      await tester.tap(find.byTooltip('Profile and settings').first);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Sign out'),
        200,
        scrollable: find.byType(Scrollable).hitTestable().first,
      );
      await tester.tap(find.text('Sign out'));
    }
    await waitFor(tester, find.byType(SignInScreen));
    final id = Random.secure().nextInt(1 << 32).toRadixString(16);
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'learner-session-$id@example.test',
    );
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'pw-${Random.secure().nextInt(1 << 32)}',
    );
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create account'));
    await waitFor(tester, find.byType(NavigationBar));
    await openLearn(tester);
    await waitFor(tester, find.text('Choose class and subject'));
    await tester.tap(find.text('Choose class and subject'));
    await waitFor(tester, find.text('Class 6'));
    await tester.tap(find.text('Class 6'));
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    final subject = find.descendant(
      of: find.byType(ChooseBookScreen),
      matching: find.byType(ListTile),
    );
    await waitFor(tester, subject);
    await tester.tap(subject.first);
    await tester.pumpAndSettle();
    await waitFor(tester, find.textContaining('Water changes'));
    debugPrint('ADHYAY_SESSION:signed-up learner-session-$id');
  }, skip: step != 1);

  testWidgets('step 2: a fresh process is still signed in', (tester) async {
    await app.main();
    await tester.pumpAndSettle();
    // No sign-in screen: Firebase restored the session from platform storage, and the
    // learner's class choice (saved under their UID) restored the book.
    await waitFor(tester, find.byType(NavigationBar));
    expect(find.byType(SignInScreen), findsNothing);
    await openLearn(tester);
    await waitFor(tester, find.textContaining('Water changes'));
    await tester.tap(find.byTooltip('Profile and settings').first);
    await tester.pumpAndSettle();
    await waitFor(tester, find.textContaining('learner-session-'));
    debugPrint('ADHYAY_SESSION:restored');
  }, skip: step != 2);
}
