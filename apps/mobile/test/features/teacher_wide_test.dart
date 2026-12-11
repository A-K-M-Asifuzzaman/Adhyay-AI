// AI Teacher wide layout: sources beside the answer on tablets (also at 200% text),
// below it on phones; the source plates still open the original page.
import 'package:adhyay/app/app.dart';
import 'package:adhyay/features/reader/presentation/source_page_screen.dart';
import 'package:adhyay/features/tutor/presentation/teacher_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import '../visual/journey_goldens_test.dart' show ask, loadFonts;

void main() {
  setUpAll(loadFonts);

  Rect rectOf(WidgetTester t, Finder f) => t.getRect(f.first);

  Future<void> answered(
    WidgetTester tester,
    Size size, {
    double scale = 1,
  }) async {
    await pumpApp(
      tester,
      size: size,
      dpr: 1,
      textScale: scale,
      prefs: {'settings.locale': 'bn'},
    );
    await ask(tester);
    expect(find.byType(EvidencePlate), findsWidgets);
  }

  testWidgets('landscape tablet: sources sit beside the answer', (
    tester,
  ) async {
    await answered(tester, const Size(1366, 1024));
    final question = rectOf(
      tester,
      find.text('আলো না থাকলে কি উদ্ভিদ খাদ্য তৈরি করতে পারে?'),
    );
    final plate = rectOf(tester, find.byType(EvidencePlate));
    expect(plate.left, greaterThan(question.right - 1), reason: 'to the right');
    expect(
      plate.top,
      lessThan(question.bottom),
      reason: 'level with the answer',
    );
  });

  testWidgets('phone: sources follow the answer in one column', (tester) async {
    await answered(tester, phone);
    final question = rectOf(
      tester,
      find.text('আলো না থাকলে কি উদ্ভিদ খাদ্য তৈরি করতে পারে?'),
    );
    await tester.scrollUntilVisible(
      find.byType(EvidencePlate).first,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    final plate = rectOf(tester, find.byType(EvidencePlate));
    expect(
      (plate.left - question.left).abs(),
      lessThan(1),
      reason: 'same column',
    );
  });

  testWidgets('tablet at 200% text: fits, labelled, reachable', (tester) async {
    await answered(tester, const Size(1366, 1024), scale: 2);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    // Overflow anywhere fails the test before this point.
  });

  testWidgets('a source plate opens its original page from the wide layout', (
    tester,
  ) async {
    await answered(tester, const Size(1366, 1024));
    final open = find.descendant(
      of: find.byType(EvidencePlate).first,
      matching: find.byType(OutlinedButton),
    );
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.byType(SourcePageScreen), findsOneWidget);
    expect(
      ProviderScope.containerOf(tester.element(find.byType(AdhyayApp))),
      isNotNull,
    );
  });
}
