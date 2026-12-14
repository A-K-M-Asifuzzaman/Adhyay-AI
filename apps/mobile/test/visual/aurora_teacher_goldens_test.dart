@Tags(['golden'])
library;

import 'package:adhyay/app/app.dart';
import 'package:adhyay/app/router.dart';
import 'package:adhyay/app/theme/theme.dart' show Breakpoints;
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/features/tutor/presentation/teacher_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/backend_mode_test.dart' as api;
import '../features/open_session_test.dart' show RevocableBackend;
import '../features/reader_journey_test.dart'
    show FlakyTutor, askQuestion, grounded, tapVisible;
import '../helpers.dart';
import 'journey_goldens_test.dart' show ask, loadFonts, routerOf;

const folder = '../../../../docs/ui-04/screenshots/widget';

Future<void> match(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('$folder/$name.png'),
  );
}

void main() {
  setUpAll(loadFonts);
  for (final (name, size, locale, mode, scale, answer) in [
    ('landing-light', const Size(390, 844), 'en', 'light', 1.0, false),
    ('landing-lightweight', const Size(360, 640), 'en', 'dark', 1.0, false),
    ('bangla-answer', const Size(430, 932), 'bn', 'dark', 1.0, true),
    ('bangla-200', const Size(360, 640), 'bn', 'light', 2.0, true),
    ('tablet-portrait', const Size(768, 1024), 'en', 'dark', 1.0, true),
    ('tablet-landscape', const Size(1366, 1024), 'bn', 'light', 1.0, true),
  ]) {
    testWidgets('production Teacher $name', (tester) async {
      await pumpApp(
        tester,
        size: size,
        dpr: 1,
        textScale: scale,
        prefs: {
          'settings.locale': locale,
          'settings.theme_mode': mode,
          'settings.reduce_motion': true,
          if (name == 'landing-lightweight') 'settings.lightweight': true,
        },
      );
      routerOf(tester).go(Routes.teacher);
      await tester.pumpAndSettle();
      if (answer) {
        if (locale == 'bn') {
          await ask(tester);
        } else {
          await askQuestion(tester, grounded);
        }
        // Evidence sits beside the answer from the wide breakpoint (840) and below it on a
        // portrait tablet (U-02B layout, accepted in CI-01).
        final plate = tester.getRect(find.byType(EvidencePlate).first);
        final answerText = tester.getRect(find.text(grounded));
        if (size.width >= Breakpoints.wide) {
          expect(plate.left, greaterThanOrEqualTo(answerText.right));
        } else if (size.width >= 600) {
          expect(plate.top, greaterThanOrEqualTo(answerText.bottom));
        }
        if (scale == 2) {
          await tester.ensureVisible(
            find.textContaining('সবুজ উদ্ভিদ', findRichText: true).first,
          );
        }
      }
      await match(tester, name);
    });
  }

  testWidgets('expanded excerpt and localized source numbering', (
    tester,
  ) async {
    await pumpApp(tester, dpr: 1, prefs: {'settings.theme_mode': 'dark'});
    routerOf(tester).go(Routes.teacher);
    await tester.pumpAndSettle();
    await askQuestion(tester, grounded);
    await tapVisible(tester, find.text('Read the excerpt').first);
    await tester.ensureVisible(find.text('Sources'));
    await match(tester, 'numbered-expanded-evidence');
  });

  testWidgets('offline failure with a retained question and retry', (
    tester,
  ) async {
    await pumpApp(tester, dpr: 1, tutor: FlakyTutor());
    routerOf(tester).go(Routes.teacher);
    await tester.pumpAndSettle();
    await askQuestion(tester, grounded);
    expect(find.text('You seem to be offline'), findsOneWidget);
    await match(tester, 'offline');
  });

  testWidgets('a denied citation renders the unavailable source route', (
    tester,
  ) async {
    final backend = api.WidgetBackend();
    await api.pumpBackend(tester, backend);
    routerOf(tester).go(Routes.teacher);
    await tester.pumpAndSettle();
    await api.ask(tester, api.question);
    backend.citationStatus = 404;
    await tapVisible(
      tester,
      find.descendant(
        of: find.byType(EvidencePlate).first,
        matching: find.byType(OutlinedButton),
      ),
    );
    expect(find.text('This source is no longer available'), findsOneWidget);
    await match(tester, 'permission-denied');
  });

  testWidgets('permission withdrawal removes an answer and its open evidence', (
    tester,
  ) async {
    final backend = RevocableBackend()..external = true;
    await api.pumpBackend(tester, backend);
    routerOf(tester).go(Routes.teacher);
    await tester.pumpAndSettle();
    await api.ask(tester, api.question);
    await tapVisible(tester, find.text('Read the excerpt').first);
    backend.answerRefused = true;
    ProviderScope.containerOf(
      tester.element(find.byType(AdhyayApp)),
    ).read(catalogueEpochProvider.notifier).bump();
    await tester.pumpAndSettle();
    expect(find.byType(EvidencePlate), findsNothing);
    expect(find.text("This source can't be shown"), findsOneWidget);
    await match(tester, 'withdrawn-answer');
  });

  testWidgets('bundled source renders the original chemical equation', (
    tester,
  ) async {
    await pumpApp(tester, dpr: 1, pdf: PageImageRenderer());
    routerOf(tester).push(Routes.citation('demo-cit-demo-sec-1-2-b2'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      for (final element in find.byType(Image).evaluate()) {
        await precacheImage((element.widget as Image).image, element);
      }
    });
    await tester.pumpAndSettle();
    final formula = find.textContaining('6CO₂ + 6H₂O', findRichText: true);
    expect(formula, findsWidgets);
    await tester.ensureVisible(formula.first);
    await match(tester, 'mathematical-source');
  });
}
