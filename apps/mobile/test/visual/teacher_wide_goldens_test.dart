// The AI Teacher on a landscape tablet: conversation beside its sources, and the
// original page it opens. Phone and portrait-tablet variants are in journey_goldens_test.
@Tags(['golden'])
library;

import 'package:adhyay/app/router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import 'journey_goldens_test.dart' show ask, loadFonts, routerOf;

void main() {
  setUpAll(loadFonts);

  for (final (name, dark) in [('light', false), ('dark', true)]) {
    for (final (screen, open)
        in <(String, Future<void> Function(WidgetTester))>[
          ('teacher-answer', ask),
          (
            'source-citation',
            (t) async {
              await ask(t);
              routerOf(t).push(Routes.citation('demo-cit-q2-2'));
            },
          ),
        ]) {
      testWidgets('$screen landscape-tablet $name', (tester) async {
        await pumpApp(
          tester,
          size: const Size(1366, 1024),
          dpr: 1,
          pdf: PageImageRenderer(),
          prefs: {
            'settings.locale': 'bn',
            if (dark) 'settings.theme_mode': 'dark',
          },
        );
        await open(tester);
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          for (final e in find.byType(Image).evaluate()) {
            await precacheImage((e.widget as Image).image, e);
          }
        });
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/${screen}_landscape-tablet-$name.png'),
        );
      });
    }
  }
}
