// Concept screenshots for UI-01, rendered by Flutter with the bundled fonts, at exact
// device sizes with a phone-like safe area. The images are written to
// docs/ui-01/screenshots/<concept>/<size>/<screen>-<appearance>.png and double as golden
// files: `flutter test --update-goldens test/design` regenerates them, a plain run checks
// them. Motion is switched off (the platform's reduced-motion setting) so every frame is
// the settled layout.
@Tags(['golden'])
library;

import 'package:adhyay/design/aurora/aurora.dart';
import 'package:adhyay/showcase/showcase_app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../visual/journey_goldens_test.dart' show loadFonts;

const _root = '../../../../docs/ui-01/screenshots';

typedef Device = ({String name, Size size, double dpr, EdgeInsets safe});

const phoneSafe = EdgeInsets.only(top: 47, bottom: 34);
const devices = <String, Device>{
  'small': (
    name: '360x640',
    size: Size(360, 640),
    dpr: 2,
    safe: EdgeInsets.only(top: 24),
  ),
  'phone': (name: '390x844', size: Size(390, 844), dpr: 2, safe: phoneSafe),
  'large': (name: '430x932', size: Size(430, 932), dpr: 2, safe: phoneSafe),
  'tablet': (
    name: '768x1024',
    size: Size(768, 1024),
    dpr: 1.5,
    safe: EdgeInsets.only(top: 24, bottom: 20),
  ),
  'landscape': (
    name: '1366x1024',
    size: Size(1366, 1024),
    dpr: 1,
    safe: EdgeInsets.only(top: 24, bottom: 20),
  ),
};

Future<void> capture(
  WidgetTester tester, {
  required AuroraConcept concept,
  required Brightness brightness,
  required ShowcaseScreen screen,
  required Device device,
  bool lightweight = false,
  double textScale = 1,
  String? name,
}) async {
  tester.view
    ..physicalSize = device.size * device.dpr
    ..devicePixelRatio = device.dpr
    ..padding = FakeViewPadding(
      top: device.safe.top * device.dpr,
      bottom: device.safe.bottom * device.dpr,
    );
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: true,
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: ConceptView(
        concept: concept,
        brightness: brightness,
        screen: screen,
        lightweight: lightweight,
      ),
    ),
  );
  await tester.pumpAndSettle();
  final mode = brightness == Brightness.dark ? 'dark' : 'light';
  await expectLater(
    find.byType(ConceptView),
    matchesGoldenFile(
      '$_root/${concept.name}/${device.name}/${name ?? '${screen.name}-$mode'}.png',
    ),
  );
}

void main() {
  setUpAll(loadFonts);

  for (final concept in AuroraConcept.values) {
    group(concept.title, () {
      // Every screen, both appearances, on the reference phone.
      for (final screen in ShowcaseScreen.values) {
        for (final b in [Brightness.dark, Brightness.light]) {
          testWidgets('${screen.name} ${b.name} 390x844', (tester) async {
            await capture(
              tester,
              concept: concept,
              brightness: b,
              screen: screen,
              device: devices['phone']!,
            );
          });
        }
      }
      // The other phones and the tablets: the screens that change most with size.
      for (final (key, screens) in [
        ('small', [ShowcaseScreen.home, ShowcaseScreen.teacher]),
        ('large', [ShowcaseScreen.home, ShowcaseScreen.practice]),
        ('tablet', [ShowcaseScreen.home, ShowcaseScreen.library]),
        ('landscape', [ShowcaseScreen.home, ShowcaseScreen.library]),
      ]) {
        for (final screen in screens) {
          for (final b in [Brightness.dark, Brightness.light]) {
            // Phones other than the reference one: dark only.
            if (key != 'tablet' &&
                key != 'landscape' &&
                b == Brightness.light) {
              continue;
            }
            testWidgets('${screen.name} ${b.name} ${devices[key]!.name}', (
              tester,
            ) async {
              await capture(
                tester,
                concept: concept,
                brightness: b,
                screen: screen,
                device: devices[key]!,
              );
            });
          }
        }
      }
      testWidgets('home at 200% text, 360x640', (tester) async {
        await capture(
          tester,
          concept: concept,
          brightness: Brightness.dark,
          screen: ShowcaseScreen.home,
          device: devices['small']!,
          textScale: 2,
          name: 'home-dark-text200',
        );
      });
      testWidgets('home lightweight appearance', (tester) async {
        await capture(
          tester,
          concept: concept,
          brightness: Brightness.dark,
          screen: ShowcaseScreen.home,
          device: devices['phone']!,
          lightweight: true,
          name: 'home-dark-lightweight',
        );
      });
    });
  }
}
