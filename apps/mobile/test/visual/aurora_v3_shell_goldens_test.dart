// Aurora 3.0 (U-02A) premium application shell and five-tab navigation screenshots.
// Rendered by Flutter with the real bundled Inter + Hind Siliguri + Noto Sans Bengali
// fonts across EN/BN, Light/Dark, phone, compact phone, tablet rail, extended rail,
// and keyboard-open composer states.
//
//   flutter test -j 1 --update-goldens test/visual/aurora_v3_shell_goldens_test.dart
//   flutter test -j 1 test/visual/aurora_v3_shell_goldens_test.dart
@Tags(['golden'])
library;

import 'package:adhyay/app/app.dart';
import 'package:adhyay/app/router.dart';
import 'package:adhyay/design/aurora/aurora_v3_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import 'journey_goldens_test.dart' show loadFonts;

const _out = '../../../../docs/v2/u02a/screenshots';

Future<void> _tapTab(WidgetTester tester, String label) async {
  await tester.tap(
    find
        .descendant(
          of: find.byWidgetPredicate(
            (w) => w is AuroraV3NavigationBar || w is AuroraV3NavigationRail,
          ),
          matching: find.text(label),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadFonts);

  // 1. Core 4-matrix on Home (393x852): EN/BN × Light/Dark with 5-tab Aurora 3.0 shell.
  for (final locale in ['en', 'bn']) {
    for (final dark in [false, true]) {
      final mode = dark ? 'dark' : 'light';
      testWidgets('u02a shell home $locale $mode 393x852', (tester) async {
        await pumpApp(
          tester,
          size: const Size(393, 852),
          dpr: 2,
          prefs: {'settings.locale': locale, 'settings.theme_mode': mode},
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('$_out/shell_home_${locale}_${mode}_393x852.png'),
        );
      });
    }
  }

  // 2. Central featured AI Teacher tab (EN Light + BN Dark) showing prominent Violet pill
  // and unobstructed composer above the floating bar.
  for (final (locale, mode, label) in [
    ('en', 'light', 'AI Teacher'),
    ('bn', 'dark', 'এআই শিক্ষক'),
  ]) {
    testWidgets('u02a shell teacher $locale $mode 393x852', (tester) async {
      await pumpApp(
        tester,
        size: const Size(393, 852),
        dpr: 2,
        prefs: {'settings.locale': locale, 'settings.theme_mode': mode},
      );
      await _tapTab(tester, label);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('$_out/shell_teacher_${locale}_${mode}_393x852.png'),
      );
    });
  }

  // 3. Keyboard-open AI Teacher state: bottom bar hides cleanly so composer stays clear.
  testWidgets('u02a shell teacher keyboard open 393x852', (tester) async {
    tester.view.viewInsets = const FakeViewPadding(bottom: 560);
    addTearDown(tester.view.resetViewInsets);
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      prefs: {'settings.locale': 'en', 'settings.theme_mode': 'light'},
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AdhyayApp)),
    );
    container.read(routerProvider).go(Routes.teacher);
    await tester.pumpAndSettle();
    expect(find.byType(AuroraV3NavigationBar), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/shell_teacher_keyboard_en_light_393x852.png'),
    );
  });

  // 4. Profile as 5th tab root (inside shell, no stray back button).
  testWidgets('u02a shell profile en light 393x852', (tester) async {
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      prefs: {'settings.locale': 'en', 'settings.theme_mode': 'light'},
    );
    await _tapTab(tester, 'Profile');
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/shell_profile_en_light_393x852.png'),
    );
  });

  // 5. Responsive layout matrix: compact phone 360x800 (BN), tablet compact rail 1024x1366 (BN),
  // and wide desktop/tablet extended rail 1280x800 (EN).
  for (final (name, locale, size, dpr) in [
    ('shell_compact_bn_light_360x800', 'bn', const Size(360, 800), 2.0),
    ('shell_tablet_rail_bn_light_1024x1366', 'bn', const Size(1024, 1366), 1.0),
    (
      'shell_wide_extended_rail_en_light_1280x800',
      'en',
      const Size(1280, 800),
      1.0,
    ),
  ]) {
    testWidgets('u02a $name', (tester) async {
      await pumpApp(
        tester,
        size: size,
        dpr: dpr,
        prefs: {'settings.locale': locale, 'settings.theme_mode': 'light'},
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('$_out/$name.png'),
      );
    });
  }
}
