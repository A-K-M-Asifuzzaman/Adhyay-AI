import 'dart:math';

import 'package:adhyay/design/aurora/aurora_v3_components.dart';
import 'package:adhyay/features/account/presentation/sign_in_screen.dart';
import 'package:adhyay/features/curriculum/presentation/choose_book_screen.dart';
import 'package:adhyay/features/reader/presentation/source_page_screen.dart';
import 'package:adhyay/features/tutor/presentation/teacher_screen.dart';
import 'package:adhyay/main.dart' as app;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// On-device journey against the real local backend (Phase 0E) with identities from
/// the real Firebase Auth Emulator. Run with:
///
///   --dart-define=ADHYAY_DATA_SOURCE=api
///   --dart-define=ADHYAY_AUTH_EMULATOR=127.0.0.1:9099
///   --dart-define=ADHYAY_EDITION_ID=demo-original-2026
///
/// Two throwaway accounts are created at run time (no stored credentials). Learner A signs
/// in, chooses class/medium/subject, reads, asks, opens the cited original PDF page and
/// returns, survives a backend restart through Try again, then signs out; learner B must
/// see nothing of A's. Prints ADHYAY_SHOT / ADHYAY_BACKEND lines for
/// tool/capture_screenshots.sh.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final run = Random.secure().nextInt(1 << 32).toRadixString(16);
  String password() => List.generate(
    16,
    (_) => Random.secure().nextInt(36).toRadixString(36),
  ).join();

  Future<void> settle(WidgetTester tester, [int ms = 800]) async {
    await tester.pumpAndSettle();
    await Future<void>.delayed(Duration(milliseconds: ms));
    await tester.pumpAndSettle();
  }

  /// Network and native rendering finish outside the frame loop: pump until [finder] shows.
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
    // Keep evidence of what was on screen instead.
    debugPrint('ADHYAY_SHOT:zz-timed-out');
    await Future<void>.delayed(const Duration(milliseconds: 2200));
    expect(finder, findsWidgets, reason: 'timed out waiting');
  }

  Future<void> shot(String name) async {
    debugPrint('ADHYAY_SHOT:$name');
    await Future<void>.delayed(const Duration(milliseconds: 2200));
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    // Aurora's bottom bar hides while the keyboard is open and returns after it closes,
    // which moves the composer: lay out first, or the tap lands on a stale position.
    await tester.pumpAndSettle();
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
        of: find.byType(AuroraV3NavigationBar),
        matching: find.text(label),
      ),
    );
    await settle(tester);
  }

  String email(String who) => 'learner-$who-$run@example.test';

  /// Aurora 3.0 sign-in: the mode is a segmented control whose labels repeat on the submit
  /// button, so the submit is found as the filled button carrying [label].
  Finder submit(String label) => find.descendant(
    of: find.byWidgetPredicate((w) => w is FilledButton),
    matching: find.text(label),
  );

  Future<void> createAccount(WidgetTester tester, String who) async {
    await waitFor(tester, find.byType(SignInScreen));
    // Switch the segmented control to Create account (only the tab carries the label yet).
    await tester.tap(find.text('Create account'));
    await settle(tester);
    expect(submit('Create account'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(0), email(who));
    await tester.enterText(find.byType(TextFormField).at(1), password());
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester);
    await tapVisible(tester, submit('Create account'));
    await waitFor(tester, find.byType(AuroraV3NavigationBar));
    await settle(tester);
  }

  Finder renderedPage(String label) => find.byWidgetPredicate(
    (w) =>
        w is Image &&
        (w.semanticLabel?.contains('original page $label') ?? false),
  );

  Future<void> ask(WidgetTester tester, String question) async {
    // On the Android emulator a keyboard dismissed by the previous send can close the
    // new input connection and unfocus the field; tap it and let the IME settle first.
    // Re-entries are reported, never hidden.
    for (var attempt = 0; attempt < 3; attempt++) {
      await tester.tap(find.byType(TextField));
      await settle(tester, 1000);
      await tester.enterText(find.byType(TextField), question);
      await settle(tester, 300);
      final field = tester.widget<TextField>(find.byType(TextField));
      if (field.controller!.text == question) break;
      debugPrint('ADHYAY_NOTE:text-input-reentered');
    }
    await tester.tap(find.byTooltip('Send question'));
    await tester.pump();
    // The question heading proves it was sent (the composer is a TextField, not Text).
    await waitFor(tester, find.text(question), seconds: 5);
  }

  testWidgets('authenticated backend journey on device', (tester) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs.setString('settings.locale', 'en');
    await app.main();
    await settle(tester);
    // A session left by an earlier run: sign it out first.
    if (find.byType(SignInScreen).evaluate().isEmpty) {
      await tester.tap(find.byTooltip('Profile and settings').first);
      await settle(tester);
      await tapVisible(tester, find.text('Sign out'));
    }
    await waitFor(tester, find.byType(SignInScreen));
    await shot('01-sign-in');

    // Learner A.
    await createAccount(tester, 'a');
    await waitFor(tester, find.text('Choose your class'));
    await tapVisible(tester, find.text('Choose class and subject'));
    await waitFor(tester, find.text('Class 6'));
    await tester.tap(find.text('Class 6'));
    await tester.tap(find.text('English'));
    await settle(tester);
    final firstBook = find
        .descendant(
          of: find.byType(ChooseBookScreen),
          matching: find.byType(ListTile),
        )
        .first;
    await waitFor(tester, firstBook);
    // Aurora 3.0's taller class/medium/year card puts the book list below the fold.
    await tester.ensureVisible(firstBook);
    await settle(tester);
    await shot('02-choose-class');
    await tester.tap(firstBook);
    await settle(tester);

    await tapNav(tester, 'Learn');
    await waitFor(tester, find.textContaining('Water changes'));
    await shot('03-catalogue');

    await tapVisible(tester, find.text('Condensation').first);
    await waitFor(tester, renderedPage('D-8'));
    await tester.tap(find.byTooltip('Show details'));
    await settle(tester);
    expect(find.textContaining('revision demo-water-r1'), findsOneWidget);
    await shot('04-reader');

    await tester.tap(find.byTooltip('Ask about this section'));
    await settle(tester);
    await ask(tester, 'Describe the two changes of state.');
    await waitFor(tester, find.text('From 2 pages of the book'));
    await shot('05-answer');
    expect(
      find.text('Prepared demonstration answer, not generated live'),
      findsOneWidget,
    );

    await tapVisible(tester, find.text('Open page D-8'));
    await waitFor(tester, renderedPage('D-8'));
    expect(
      find.text("The quote matches this page's text exactly."),
      findsOneWidget,
    );
    expect(
      find.text("Couldn't show the page image. Its text is below."),
      findsNothing,
    );
    await shot('06-verified-source-pdf');

    await tester.pageBack();
    await settle(tester);
    expect(find.byType(TeacherScreen), findsOneWidget);
    expect(find.text('From 2 pages of the book'), findsOneWidget);
    await shot('07-back-to-answer');

    await ask(tester, 'Why is the sky blue?');
    await waitFor(tester, find.text("Your book doesn't answer this"));
    expect(find.text('Sources'), findsNothing);
    await shot('08-unsupported');

    // Server restart in the middle of a tutor session.
    debugPrint('ADHYAY_BACKEND:stop');
    await Future<void>.delayed(const Duration(seconds: 4));
    await ask(tester, 'What is condensation?');
    // iOS sees a refused connection ("offline"). Behind `adb reverse` Android's
    // connection is accepted and then dropped or stalls, so it may report a timeout
    // instead. Either way the question is kept and Try again recovers it.
    await waitFor(tester, find.text('Try again'), seconds: 30);
    expect(find.text('What is condensation?'), findsOneWidget);
    debugPrint(
      'ADHYAY_STATE:${find.text('You seem to be offline').evaluate().isNotEmpty ? 'offline' : 'failed'}',
    );
    await settle(tester);
    await shot('09-offline');
    debugPrint('ADHYAY_BACKEND:start');
    await Future<void>.delayed(const Duration(seconds: 10));
    await tapVisible(tester, find.text('Try again'));
    await waitFor(tester, find.text('Sources'));
    expect(find.text('What is condensation?'), findsOneWidget);
    await shot('10-retried-after-restart');

    // A leaves a draft, then signs out.
    await tester.enterText(find.byType(TextField), 'A private follow-up');
    await tester.pump();
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester);
    await tester.ensureVisible(find.byTooltip('Profile and settings').first);
    await settle(tester);
    await tester.tap(find.byTooltip('Profile and settings').first);
    await settle(tester);
    await tapVisible(tester, find.text('Sign out'));
    await waitFor(tester, find.byType(SignInScreen));

    // Password reset (Journey A): requested in the app, completed with the link the Auth
    // Emulator recorded, then A signs in with the new password.
    await tapVisible(tester, find.text('Forgot password?'));
    await tester.enterText(find.byType(TextFormField), email('a'));
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester);
    await tester.tap(find.text('Send reset link'));
    // The reset form's own instructions also start "If an account exists", so wait for
    // the confirmation that names the address instead.
    await waitFor(tester, find.textContaining('a reset link is on its way'));
    await shot('12-password-reset-sent');
    final emulator = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:9099'));
    final codes =
        (await emulator.get<Map<String, dynamic>>(
              '/emulator/v1/projects/demo-adhyay-local/oobCodes',
            )).data!['oobCodes']
            as List;
    final code = codes.lastWhere(
      (c) => c['email'] == email('a') && c['requestType'] == 'PASSWORD_RESET',
    );
    final newPassword = password();
    await emulator.post<Object?>(
      '/identitytoolkit.googleapis.com/v1/accounts:resetPassword?key=emulator-only',
      data: {'oobCode': code['oobCode'], 'newPassword': newPassword},
    );
    await tapVisible(tester, find.text('Back to sign in'));
    await waitFor(tester, find.text('Forgot password?'));
    await tester.enterText(find.byType(TextFormField).at(0), email('a'));
    await tester.enterText(find.byType(TextFormField).at(1), newPassword);
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester);
    await tapVisible(tester, submit('Sign in'));
    await waitFor(tester, find.byType(AuroraV3NavigationBar));
    await settle(tester);
    // Sign-out removed A's saved class choice; the account itself is back.
    await waitFor(tester, find.text('Choose your class'));
    await tester.tap(find.byTooltip('Profile and settings').first);
    await settle(tester);
    expect(find.text(email('a')), findsOneWidget);
    await tapVisible(tester, find.text('Sign out'));
    await waitFor(tester, find.byType(SignInScreen));

    // Learner B sees nothing of A's.
    await createAccount(tester, 'b');
    await waitFor(tester, find.text('Choose your class'));
    await tapNav(tester, 'AI Teacher');
    expect(find.text('A private follow-up'), findsNothing);
    expect(find.text('What is condensation?'), findsNothing);
    expect(find.text('Sources'), findsNothing);
    await shot('11-second-learner');
    expect(find.byType(SourcePageScreen), findsNothing);
  });
}
