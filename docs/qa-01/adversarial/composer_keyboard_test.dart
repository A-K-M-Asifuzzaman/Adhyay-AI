// QA-01 audit probe: with the keyboard up, is the AI Teacher question field above it?
import 'package:adhyay/core/navigation/routes.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

void main() {
  for (final (name, size) in [('phone 390x844', const Size(390, 844)), ('small 360x640', const Size(360, 640))]) {
    testWidgets('QA-01: teacher composer stays above the keyboard on $name', (tester) async {
      const keyboard = 300.0;
      // pumpApp reads MediaQuery from the view once, so the inset is set before pumping.
      tester.view.viewInsets = const FakeViewPadding(bottom: keyboard * 3); // pumpApp dpr = 3
      addTearDown(tester.view.resetViewInsets);
      await pumpApp(tester, size: size);
      // The shell hides its bar while the keyboard is up, so navigate as a deep link does.
      GoRouter.of(tester.element(find.byType(Scaffold).first)).go(Routes.teacher);
      await tester.pumpAndSettle();
      final field = find.byType(TextField).last;
      final rect = tester.getRect(field);
      final visibleBottom = size.height - keyboard;
      // ignore: avoid_print
      print('QA01 $name field=${rect.top.toStringAsFixed(0)}..${rect.bottom.toStringAsFixed(0)} keyboardTop=$visibleBottom hitTestable=${field.hitTestable().evaluate().isNotEmpty}');
      expect(rect.bottom, lessThanOrEqualTo(visibleBottom + 0.5));
      expect(rect.top, greaterThanOrEqualTo(0));
    });
  }
}
