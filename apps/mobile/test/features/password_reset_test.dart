// Journey A: password reset from the sign-in screen (CSE 464 §2.3).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import 'backend_mode_test.dart';

Future<FakeAuthGateway> openReset(
  WidgetTester tester, {
  Size size = phone,
}) async {
  final auth = await pumpBackend(
    tester,
    WidgetBackend(),
    signedInAs: null,
    size: size,
  );
  await tester.tap(find.text('Forgot password?'));
  await tester.pumpAndSettle();
  expect(find.text('Reset your password'), findsOneWidget);
  return auth;
}

void main() {
  testWidgets('a reset link is requested for the typed email', (tester) async {
    final auth = await openReset(tester);
    expect(
      find.byType(TextFormField),
      findsOneWidget,
      reason: 'email only, no password field',
    );
    await tester.enterText(find.byType(TextFormField), 'learner@example.test');
    await tester.tap(find.text('Send reset link'));
    await tester.pumpAndSettle();
    expect(auth.resets, ['learner@example.test']);
    expect(
      find.textContaining('If an account exists for learner@example.test'),
      findsOneWidget,
    );
  });

  testWidgets('an empty or malformed email is refused with a message', (
    tester,
  ) async {
    final auth = await openReset(tester);
    await tester.tap(find.text('Send reset link'));
    await tester.pumpAndSettle();
    expect(
      find.text("That doesn't look like an email address."),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextFormField), 'not-an-email');
    await tester.tap(find.text('Send reset link'));
    await tester.pumpAndSettle();
    expect(
      find.text("That doesn't look like an email address."),
      findsOneWidget,
    );
    expect(auth.resets, isEmpty);
  });

  testWidgets('Back to sign in restores the sign-in form', (tester) async {
    await openReset(tester);
    await tester.tap(find.text('Back to sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsWidgets);
    expect(find.byType(TextFormField), findsNWidgets(2));
  });

  testWidgets('reset controls are reachable and labelled at 320dp, 200%', (
    tester,
  ) async {
    await pumpBackend(
      tester,
      WidgetBackend(),
      signedInAs: null,
      size: smallPhone,
    );
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Forgot password?'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  });
}
