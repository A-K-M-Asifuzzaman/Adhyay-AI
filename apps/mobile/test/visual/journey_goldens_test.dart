// Renders the reader → teacher → evidence journey with the real fonts and the real demo
// PDF pages, across the required size, theme and text-scale matrix.
//
//   flutter test --update-goldens test/visual   # only after inspecting the images
//   flutter test test/visual                    # compare
@Tags(['golden'])
library;

import 'dart:convert';

import 'package:adhyay/app/app.dart';
import 'package:adhyay/app/router.dart';
import 'package:adhyay/features/tutor/application/teacher_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers.dart';

Future<void> loadFonts() async {
  final manifest =
      json.decode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final family in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(family['family'] as String);
    for (final font in (family['fonts'] as List).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
}

const question = 'আলো না থাকলে কি উদ্ভিদ খাদ্য তৈরি করতে পারে?';

typedef Config = ({
  String name,
  Size size,
  double scale,
  bool dark,
  double dpr,
});

const configs = <Config>[
  (name: '390-light', size: Size(390, 844), scale: 1, dark: false, dpr: 2),
  (name: '390-dark', size: Size(390, 844), scale: 1, dark: true, dpr: 2),
  (name: '320-200pct', size: Size(320, 693), scale: 2, dark: false, dpr: 2),
  (name: '700x450-200pct', size: Size(700, 450), scale: 2, dark: false, dpr: 2),
  (name: 'tablet', size: Size(1024, 1366), scale: 1, dark: false, dpr: 1),
];

GoRouter routerOf(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(find.byType(AdhyayApp)),
).read(routerProvider);

Future<void> ask(WidgetTester tester) async {
  routerOf(tester).go(Routes.teacher);
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(
    tester.element(find.byType(AdhyayApp)),
  );
  container.read(teacherProvider.notifier).setDraft(question);
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('প্রশ্ন পাঠাও'));
  await tester.pumpAndSettle();
}

final screens = <String, Future<void> Function(WidgetTester)>{
  'home': (t) async {},
  'learn': (t) async => routerOf(t).go(Routes.learn),
  'reader': (t) async =>
      routerOf(t).go(Routes.section('demo-ch-1', 'demo-sec-1-2')),
  'reader-pdf-only': (t) async =>
      routerOf(t).go(Routes.section('demo-ch-2', 'demo-sec-2-1')),
  'teacher-answer': ask,
  'source-citation': (t) async {
    await ask(t);
    routerOf(t).push(Routes.citation('demo-cit-q2-2'));
  },
};

void main() {
  setUpAll(loadFonts);

  for (final MapEntry(key: name, value: open) in screens.entries) {
    for (final c in configs) {
      testWidgets('$name ${c.name}', (tester) async {
        await pumpApp(
          tester,
          size: c.size,
          dpr: c.dpr,
          textScale: c.scale,
          pdf: PageImageRenderer(),
          prefs: {
            'settings.locale': 'bn',
            if (name == 'source-citation') 'settings.reduce_motion': true,
            if (c.dark) 'settings.theme_mode': 'dark',
          },
        );
        await open(tester);
        await tester.pumpAndSettle();
        // Image decoding is real async work; let it finish outside the fake clock.
        await tester.runAsync(() async {
          for (final e in find.byType(Image).evaluate()) {
            await precacheImage((e.widget as Image).image, e);
          }
        });
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/${name}_${c.name}.png'),
        );
      });
    }
  }
}
