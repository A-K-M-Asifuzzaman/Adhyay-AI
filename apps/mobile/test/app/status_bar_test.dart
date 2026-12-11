// QA-01-R1 (finding L08): the status bar follows the app's appearance on screens without an
// app bar of their own. Reproduced natively first (docs/qa-01-r1/NATIVE-STATUS-BAR-
// VERIFICATION.md): after the reader's light "Warm paper" app bar, the dark Teacher and Home
// screens kept dark status icons, because nothing else requested a style.
import 'package:adhyay/core/navigation/routes.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers.dart';

Brightness? icons() => SystemChrome.latestStyle?.statusBarIconBrightness;

void main() {
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      '$platform: warm-paper reader then dark tabs keep light icons',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        await pumpApp(tester, prefs: {'settings.theme_mode': 'dark'});
        expect(icons(), Brightness.light, reason: 'dark Home');

        GoRouter.of(
          tester.element(find.byType(Scaffold).first),
        ).go(Routes.section('demo-ch-1', 'demo-sec-1-1'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Reading appearance'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Warm paper'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
        expect(
          icons(),
          Brightness.dark,
          reason: 'the reader on light paper keeps its own dark icons',
        );

        for (final tab in ['AI Teacher', 'Home', 'Practice']) {
          await tester.tap(find.text(tab).last);
          await tester.pumpAndSettle();
          expect(icons(), Brightness.light, reason: '$tab after Warm paper');
        }
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }

  testWidgets('the light theme gets dark icons on screens without an app bar', (
    tester,
  ) async {
    await pumpApp(tester, prefs: {'settings.theme_mode': 'light'});
    for (final tab in ['Home', 'AI Teacher']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      expect(icons(), Brightness.dark, reason: tab);
    }
  });
}
