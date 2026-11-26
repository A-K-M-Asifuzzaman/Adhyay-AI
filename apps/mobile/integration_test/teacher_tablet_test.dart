import 'dart:math';

import 'package:adhyay/features/account/presentation/sign_in_screen.dart';
import 'package:adhyay/features/curriculum/presentation/choose_book_screen.dart';
import 'package:adhyay/features/reader/presentation/source_page_screen.dart';
import 'package:adhyay/features/tutor/presentation/teacher_screen.dart';
import 'package:adhyay/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The AI Teacher on a tablet against the real local stack (FastAPI + PostgreSQL +
/// Auth Emulator): a real answer with sources beside it, then an original page. Run on a
/// wide simulator (e.g. iPad Pro 13-inch, 1032pt portrait) with the usual
/// ADHYAY_DATA_SOURCE / ADHYAY_AUTH_EMULATOR / ADHYAY_EDITION_ID defines.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> settle(WidgetTester tester, [int ms = 800]) async {
    await tester.pumpAndSettle();
    await Future<void>.delayed(Duration(milliseconds: ms));
    await tester.pumpAndSettle();
  }

  Future<void> waitFor(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 120 && finder.evaluate().isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      await tester.pump();
    }
    if (finder.evaluate().isEmpty) {
      debugPrint('ADHYAY_SHOT:zz-tablet-timed-out');
    }
    expect(finder, findsWidgets);
  }

  Future<void> shot(String name) async {
    debugPrint('ADHYAY_SHOT:$name');
    await Future<void>.delayed(const Duration(milliseconds: 2200));
  }

  /// Primary destinations sit in a rail on tablets.
  Future<void> tapNav(WidgetTester tester, String label) async {
    await tester.tap(
      find
          .descendant(
            of: find.byWidgetPredicate(
              (w) => w is NavigationRail || w is NavigationBar,
            ),
            matching: find.text(label),
          )
          .first,
    );
    await settle(tester);
  }

  testWidgets('tablet: answer beside its sources, then the original page', (
    tester,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs.setString('settings.locale', 'en');
    await app.main();
    await settle(tester);
    if (find.byType(SignInScreen).evaluate().isEmpty) {
      await tester.tap(find.byTooltip('Profile and settings').first);
      await settle(tester);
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
      'learner-tablet-$id@example.test',
    );
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'pw-${Random.secure().nextInt(1 << 32)}',
    );
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester);
    await tester.tap(find.text('Create account'));
    await waitFor(tester, find.byType(NavigationRail));
    debugPrint(
      'ADHYAY_TABLET:window ${tester.view.physicalSize / tester.view.devicePixelRatio}',
    );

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

    await tapNav(tester, 'AI Teacher');
    await waitFor(tester, find.byType(TeacherScreen));
    await shot('tablet-01-teacher-ready');
    const question = 'What does evaporation do?';
    await tester.tap(find.byType(TextField));
    await settle(tester, 600);
    await tester.enterText(find.byType(TextField), question);
    await tester.pump();
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester, 400);
    await tester.tap(find.byTooltip('Send question'));
    await waitFor(tester, find.byType(EvidencePlate));
    await settle(tester);

    // On the device: the sources sit beside the answer, not under it.
    final asked = tester.getRect(find.text(question).first);
    final plate = tester.getRect(find.byType(EvidencePlate).first);
    debugPrint('ADHYAY_TABLET:question $asked plate $plate');
    expect(plate.left, greaterThan(asked.right - 1));
    expect(plate.top, lessThan(asked.bottom + 200));
    await shot('tablet-02-answer-beside-sources');

    await tester.tap(
      find
          .descendant(
            of: find.byType(EvidencePlate).first,
            matching: find.byType(OutlinedButton),
          )
          .first,
    );
    await waitFor(tester, find.byType(SourcePageScreen));
    await waitFor(
      tester,
      find.byWidgetPredicate(
        (w) =>
            w is Image && (w.semanticLabel?.contains('original page') ?? false),
      ),
    );
    await settle(tester, 1500);
    await shot('tablet-03-original-page');
    debugPrint('ADHYAY_TABLET:done');
  });
}
