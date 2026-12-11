// Adhyay Aurora (UI-01): tokens, components and the showcase, without golden images, so
// these run on every platform. Contrast is computed from the tokens; semantics, focus,
// reduced motion, the lightweight appearance, adaptive navigation and large text are
// exercised on real widgets.
import 'dart:io';
import 'dart:ui' show Tristate;

import 'package:adhyay/design/aurora/aurora.dart';
import 'package:adhyay/showcase/fixtures.dart';
import 'package:adhyay/showcase/showcase_app.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../visual/journey_goldens_test.dart' show loadFonts;

Widget themed(
  Widget child, {
  AuroraConcept concept = AuroraConcept.forest,
  Brightness brightness = Brightness.dark,
  bool lightweight = false,
  bool reduceMotion = false,
}) {
  final t = auroraTokens(concept, brightness, lightweight: lightweight);
  return MaterialApp(
    theme: auroraTheme(t),
    builder: (context, c) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: c!,
    ),
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  // Real fonts: layout checks measure the type the app ships, not the test font's boxes.
  setUpAll(loadFonts);

  group('contrast (WCAG 2.2 AA, 4.5:1 for text)', () {
    for (final concept in AuroraConcept.values) {
      for (final b in Brightness.values) {
        test('${concept.title} ${b.name}', () {
          for (final lightweight in [false, true]) {
            final t = auroraTokens(concept, b, lightweight: lightweight);
            // Glass over each backdrop colour it can sit on, opaque surfaces as they are.
            final grounds = lightweight
                ? [t.glassSolid]
                : [
                    for (final under in t.backdrop.take(4)) ...[
                      composite(t.glassFill, under),
                      composite(t.glassFillStrong, under),
                    ],
                  ];
            for (final ground in grounds) {
              final opaque = Color.alphaBlend(ground, t.canvas);
              for (final (name, ink) in [
                ('ink', t.ink),
                ('muted', t.inkMuted),
                ('accent', t.accent),
                ('highlight', t.highlight),
              ]) {
                final ratio = contrastRatio(ink, opaque);
                expect(
                  ratio,
                  greaterThanOrEqualTo(AuroraTokens.minTextContrast),
                  reason:
                      '$name on $opaque (lightweight: $lightweight): '
                      '${ratio.toStringAsFixed(2)}',
                );
              }
            }
            expect(
              contrastRatio(t.onAccent, t.accent),
              greaterThanOrEqualTo(AuroraTokens.minTextContrast),
              reason: 'button text on the accent',
            );
          }
        });
      }
    }
  });

  group('components', () {
    testWidgets('a button is a named button; Enter activates it', (
      tester,
    ) async {
      var pressed = 0;
      await tester.pumpWidget(
        themed(AuroraGlassButton(label: 'Resume', onPressed: () => pressed++)),
      );
      final semantics = tester.getSemantics(find.byType(AuroraGlassButton));
      expect(semantics.label, 'Resume');
      expect(semantics.flagsCollection.isButton, isTrue);
      await tester.tap(find.byType(AuroraGlassButton));
      expect(pressed, 1);
      // Keyboard: Tab to it, then Enter.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(pressed, 2);
    });

    testWidgets('disabled and loading buttons do nothing and say why', (
      tester,
    ) async {
      var pressed = 0;
      await tester.pumpWidget(
        themed(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AuroraGlassButton(label: 'Disabled', onPressed: null),
              AuroraGlassButton(
                label: 'Saving',
                onPressed: () => pressed++,
                loading: true,
              ),
            ],
          ),
        ),
      );
      await tester.tap(find.text('Disabled'));
      await tester.tap(find.text('Saving'));
      expect(pressed, 0);
      expect(
        tester
            .getSemantics(find.text('Disabled').first)
            .flagsCollection
            .isEnabled,
        Tristate.isFalse,
      );
      expect(find.bySemanticsLabel('Saving, in progress'), findsOneWidget);
    });

    testWidgets('controls are at least 48 points', (tester) async {
      await tester.pumpWidget(
        themed(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AuroraIconButton(
                icon: Icons.search,
                tooltip: 'Search',
                onPressed: () {},
              ),
              AuroraGlassButton(label: 'Go', onPressed: () {}),
            ],
          ),
        ),
      );
      for (final f in [
        find.byType(AuroraIconButton),
        find.byType(AuroraGlassButton),
      ]) {
        final size = tester.getSize(f);
        expect(size.height, greaterThanOrEqualTo(AuroraTokens.minTouch));
      }
      expect(find.bySemanticsLabel('Search'), findsOneWidget);
    });

    testWidgets('navigation announces labels and selection, and selects', (
      tester,
    ) async {
      var selected = 0;
      await tester.pumpWidget(
        themed(
          AuroraNavigationBar(
            destinations: showcaseDestinations,
            index: 0,
            onSelect: (i) => selected = i,
          ),
          concept: AuroraConcept
              .celestial, // labels hidden visually: still announced
        ),
      );
      expect(find.bySemanticsLabel('Library'), findsOneWidget);
      expect(
        tester
            .getSemantics(find.bySemanticsLabel('Home'))
            .flagsCollection
            .isSelected,
        Tristate.isTrue,
      );
      await tester.tap(find.bySemanticsLabel('Practice'));
      expect(selected, ShowcaseScreen.practice.index);
    });

    testWidgets('a progress ring and a chart say what they show', (
      tester,
    ) async {
      await tester.pumpWidget(
        themed(
          const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AuroraProgressRing(value: 0.3, label: 'Chapter progress'),
              SizedBox(
                width: 320,
                child: AuroraChartCard(
                  title: 'Minutes',
                  summary: 'Highest on Friday',
                  values: [1, 2, 3],
                  labels: ['a', 'b', 'c'],
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      final ring = tester.getSemantics(find.byType(AuroraProgressRing));
      expect((ring.label, ring.value), ('Chapter progress', '30%'));
      expect(
        find.bySemanticsLabel('Minutes. Highest on Friday'),
        findsOneWidget,
      );
    });

    testWidgets('states: loading is a live region; error offers a retry', (
      tester,
    ) async {
      var retried = 0;
      await tester.pumpWidget(
        themed(
          SingleChildScrollView(
            child: Column(
              children: [
                const AuroraLoadingState(label: 'Preparing'),
                AuroraErrorState(
                  title: 'Offline',
                  message: 'm',
                  onRetry: () => retried++,
                ),
                const AuroraEmptyState(title: 'Nothing yet', message: 'm'),
                const AuroraPermissionState(
                  title: 'Not shown here',
                  message: 'm',
                ),
              ],
            ),
          ),
          reduceMotion: true,
        ),
      );
      final live = find.byWidgetPredicate(
        (w) => w is Semantics && (w.properties.liveRegion ?? false),
      );
      expect(
        live,
        findsNWidgets(2),
        reason: 'loading and error announce themselves',
      );
      await tester.tap(find.text('Try again'));
      expect(retried, 1);
      expect(find.text('Not shown here'), findsOneWidget);
    });
  });

  group('motion and the lightweight appearance', () {
    testWidgets('reduced motion: nothing animates or loops', (tester) async {
      await tester.pumpWidget(
        themed(
          const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AuroraReveal(child: Text('revealed')),
              AuroraAssistantOrb(),
              AuroraProgressRing(value: 0.5, label: 'p'),
            ],
          ),
          reduceMotion: true,
        ),
      );
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
      expect(
        find.byType(TweenAnimationBuilder<double>),
        findsOneWidget,
        reason: 'ring only',
      );
      expect(find.text('revealed'), findsOneWidget);
    });

    testWidgets('reduced motion: navigation changes selection at once', (
      tester,
    ) async {
      for (final concept in AuroraConcept.values) {
        var index = 0;
        await tester.pumpWidget(
          themed(
            StatefulBuilder(
              builder: (context, setState) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AuroraNavigationBar(
                    destinations: showcaseDestinations,
                    index: index,
                    onSelect: (i) => setState(() => index = i),
                  ),
                  SizedBox(
                    height: 420,
                    child: AuroraNavigationRail(
                      destinations: showcaseDestinations,
                      index: index,
                      onSelect: (i) => setState(() => index = i),
                    ),
                  ),
                ],
              ),
            ),
            concept: concept,
            reduceMotion: true,
          ),
        );
        await tester.pumpAndSettle(); // the theme's own change of concept
        await tester.tap(find.bySemanticsLabel('Library').first);
        await tester.pump();
        expect(index, 1);
        expect(tester.hasRunningAnimations, isFalse, reason: concept.name);
      }
    });

    testWidgets('full motion: the orb breathes and content reveals', (
      tester,
    ) async {
      await tester.pumpWidget(
        themed(
          const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AuroraReveal(child: Text('revealed')),
              AuroraAssistantOrb(),
            ],
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.hasRunningAnimations, isTrue);
    });

    testWidgets('lightweight: no backdrop blur and no looping orb', (
      tester,
    ) async {
      Future<int> blurs({required bool lightweight}) async {
        await tester.pumpWidget(
          themed(
            const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AuroraGlassPanel(child: Text('glass')),
                AuroraAssistantOrb(),
              ],
            ),
            lightweight: lightweight,
          ),
        );
        // The theme change animates (200 ms); the orb may loop, so no settling.
        await tester.pump(const Duration(seconds: 1));
        return find.byType(BackdropFilter).evaluate().length;
      }

      expect(await blurs(lightweight: false), 1);
      expect(await blurs(lightweight: true), 0);
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('the showcase', () {
    Future<void> show(
      WidgetTester tester,
      Size size, {
      AuroraConcept concept = AuroraConcept.forest,
      ShowcaseScreen screen = ShowcaseScreen.home,
      double textScale = 1,
    }) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: true,
              textScaler: TextScaler.linear(textScale),
            ),
            child: child!,
          ),
          home: ConceptView(
            concept: concept,
            brightness: Brightness.dark,
            screen: screen,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'phones use a bottom bar; tablets a rail; wide landscape an extended rail',
      (tester) async {
        await show(tester, const Size(390, 844));
        expect(find.byType(AuroraNavigationBar), findsOneWidget);
        expect(find.byType(AuroraNavigationRail), findsNothing);
        await show(tester, const Size(768, 1024));
        expect(find.byType(AuroraNavigationRail), findsOneWidget);
        expect(
          tester
              .widget<AuroraNavigationRail>(find.byType(AuroraNavigationRail))
              .extended,
          isFalse,
        );
        await show(tester, const Size(1366, 1024));
        expect(
          tester
              .widget<AuroraNavigationRail>(find.byType(AuroraNavigationRail))
              .extended,
          isTrue,
        );
      },
    );

    for (final concept in AuroraConcept.values) {
      testWidgets('${concept.title}: every screen fits 360 px at 200% text', (
        tester,
      ) async {
        for (final screen in ShowcaseScreen.values) {
          await show(
            tester,
            const Size(360, 640),
            concept: concept,
            screen: screen,
            textScale: 2,
          );
          expect(
            tester.takeException(),
            isNull,
            reason: '${screen.name} overflowed',
          );
        }
      });
    }

    testWidgets('every screen labels its data as design preview data', (
      tester,
    ) async {
      for (final screen in ShowcaseScreen.values) {
        await show(tester, const Size(768, 1024), screen: screen);
        await tester.scrollUntilVisible(
          find.text(DesignFixtures.notice),
          400,
          scrollable: find.byType(Scrollable).first,
        );
        expect(
          find.text(DesignFixtures.notice),
          findsOneWidget,
          reason: screen.name,
        );
      }
    });
  });

  group('typography', () {
    test('every concept can draw Bangla in every style', () {
      for (final concept in AuroraConcept.values) {
        final t = auroraTokens(concept, Brightness.dark);
        for (final style in [
          t.display,
          t.headline,
          t.title,
          t.body,
          t.label,
          t.caption,
        ]) {
          final families = [style.fontFamily, ...?style.fontFamilyFallback];
          expect(
            families.any(
              (f) => const [
                'NotoSansBengali',
                'AnekBangla',
                'TiroBangla',
              ].contains(f),
            ),
            isTrue,
            reason: '${concept.title}: $families',
          );
        }
      }
    });

    test(
      'non-linear scaling: body text reaches the full factor, headings less',
      () {
        const s = AuroraTextScaler(TextScaler.linear(2));
        expect(s.scale(15), 30);
        expect(s.scale(16), 32);
        expect(s.scale(34), closeTo(50, 0.01));
        expect(const AuroraTextScaler(TextScaler.noScaling).scale(34), 34);
      },
    );

    test(
      'the bundled fonts are OFL-licensed and their licences ship with them',
      () {
        for (final f in [
          'Inter',
          'NotoSansBengali',
          'AnekBangla',
          'TiroBangla',
        ]) {
          final licence = File('assets/fonts/$f-OFL.txt');
          expect(licence.existsSync(), isTrue, reason: f);
          expect(licence.readAsStringSync(), contains('SIL OPEN FONT LICENSE'));
        }
      },
    );
  });

  test('production never imports the developer showcase', () {
    // UI-02 brings the Aurora design system into production; the showcase (other
    // concepts, design fixture data) stays a separate entry point that no production file
    // reaches.
    final production = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where((f) => !f.path.startsWith('lib/showcase/'));
    expect(production, isNotEmpty);
    for (final file in production) {
      expect(
        file.readAsStringSync(),
        isNot(contains('showcase/')),
        reason: file.path,
      );
    }
  });
}
