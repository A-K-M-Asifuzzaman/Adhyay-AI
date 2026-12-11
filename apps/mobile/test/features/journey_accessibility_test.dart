// Accessibility and layout acceptance for the reader → teacher → evidence journey.
// Each case reproduces a Phase 0B finding against the integrated app.
import 'dart:convert';
import 'dart:io';

import 'package:adhyay/app/app.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/app/router.dart';
import 'package:adhyay/features/curriculum/presentation/learn_screen.dart';
import 'package:adhyay/features/home/presentation/home_screen.dart';
import 'package:adhyay/features/reader/presentation/reader_screen.dart';
import 'package:adhyay/features/reader/presentation/source_page_screen.dart';
import 'package:adhyay/features/tutor/application/teacher_controller.dart';
import 'package:adhyay/features/tutor/data/tutor_repository.dart';
import 'package:adhyay/features/tutor/presentation/teacher_screen.dart';
import 'package:adhyay/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers.dart';

const grounded = 'আলো না থাকলে কি উদ্ভিদ খাদ্য তৈরি করতে পারে?';

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(AdhyayApp)));

GoRouter routerOf(WidgetTester tester) =>
    containerOf(tester).read(routerProvider);

/// Puts a grounded answer on the teacher screen without going through the UI.
Future<void> answered(WidgetTester tester) async {
  routerOf(tester).go(Routes.teacher);
  await tester.pumpAndSettle();
  final teacher = containerOf(tester).read(teacherProvider.notifier);
  teacher.setDraft(grounded);
  await tester.pumpAndSettle();
  final l10n = AppLocalizations.of(tester.element(find.byType(TeacherScreen)));
  await tester.tap(find.byTooltip(l10n.teacherSend));
  await tester.pumpAndSettle();
}

/// Scrolls every visible scrollable to its end, failing on any layout exception.
Future<void> scrollThrough(WidgetTester tester, String where) async {
  final scrollables = find.byType(Scrollable).hitTestable();
  for (var i = 0; i < scrollables.evaluate().length; i++) {
    for (var step = 0; step < 6; step++) {
      await tester.drag(
        scrollables.at(i),
        const Offset(0, -600),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
    }
  }
  expect(tester.takeException(), isNull, reason: where);
}

final journey = <(String, Future<void> Function(WidgetTester))>[
  ('home', (t) async => routerOf(t).go(Routes.home)),
  ('learn', (t) async => routerOf(t).go(Routes.learn)),
  (
    'reader',
    (t) async => routerOf(t).go(Routes.section('demo-ch-1', 'demo-sec-1-2')),
  ),
  (
    'pdf-only reader',
    (t) async => routerOf(t).go(Routes.section('demo-ch-2', 'demo-sec-2-1')),
  ),
  ('teacher answer', answered),
  (
    'source page',
    (t) async {
      await answered(t);
      routerOf(t).push(Routes.citation('demo-cit-q2-2'));
    },
  ),
];

void main() {
  group('F1: every control exposes a real screen-reader tap action', () {
    testWidgets('activating through semantics drives the whole journey', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpApp(tester);

      /// Exactly one node carries this label *and* a tap action; activate it through the
      /// semantics tree, as VoiceOver or TalkBack would.
      Future<void> activate(Pattern label) async {
        final node = find.semantics.byPredicate(
          // Icon buttons announce their tooltip; other controls their label.
          (n) =>
              (n.label.startsWith(label) || n.tooltip.startsWith(label)) &&
              n.getSemanticsData().hasAction(SemanticsAction.tap),
          describeMatch: (_) => 'actionable "$label"',
        );
        expect(node, findsOne, reason: '$label');
        tester.semantics.tap(node);
        await tester.pumpAndSettle();
      }

      await activate('Learn');
      expect(find.text('Your library'), findsOneWidget);

      await activate('১.২ সালোকসংশ্লেষণ');
      expect(find.byType(ReaderScreen), findsOneWidget);

      await activate('Ask about this section');
      expect(find.byType(TeacherScreen), findsOneWidget);

      await tester.ensureVisible(find.text(grounded));
      await tester.pumpAndSettle();
      await activate(grounded);
      await activate('Send question');
      expect(find.text('Sources'), findsOneWidget);

      await tester.ensureVisible(find.text('Open page 2'));
      await tester.pumpAndSettle();
      await activate('Source 1: open page 2 of the original book');
      expect(find.text('Page 2, PDF page 3'), findsOneWidget);

      await activate('Back');
      expect(find.text('Sources'), findsOneWidget);

      // Profile lives in the screen header: scroll back to the top first, as a
      // screen-reader user would.
      await tester.drag(
        find.byType(Scrollable).hitTestable().first,
        const Offset(0, 3000),
      );
      await tester.pumpAndSettle();
      await activate('Profile and settings');
      expect(find.text('Appearance'), findsOneWidget);
      handle.dispose();
    });
  });

  group('F2: operating-system text scaling is honoured', () {
    testWidgets('reading text takes the full 200%; headings stop at 1.5×', (
      tester,
    ) async {
      // Tall enough that the measured paragraphs are built, not lazily skipped.
      await pumpApp(tester, size: const Size(834, 1600), textScale: 2);
      routerOf(tester).go(Routes.section('demo-ch-1', 'demo-sec-1-2'));
      await tester.pumpAndSettle();

      final body = tester.renderObject<RenderParagraph>(
        find.textContaining('সবুজ উদ্ভিদ আলোর শক্তি', findRichText: true),
      );
      final sizes = <double>{};
      void walk(InlineSpan span) {
        if (span.style?.fontSize case final size?) sizes.add(size);
        if (span is TextSpan) span.children?.forEach(walk);
      }

      walk(body.text);
      expect(sizes, contains(19), reason: 'reading style is 19px');
      expect(
        body.textScaler.scale(19),
        38,
        reason: '19px reading text doubles',
      );

      final heading = tester.renderObject<RenderParagraph>(
        find.text('১.২ সালোকসংশ্লেষণ').first,
      );
      expect(heading.textScaler.scale(30), 45);

      final label = tester.renderObject<RenderParagraph>(
        find.text('Original page 2'),
      );
      expect(label.textScaler.scale(15), 30, reason: 'controls scale fully');
    });
  });

  group('F3: no overflow across sizes, orientations and text scale', () {
    for (final (name, size, scale) in [
      ('320dp portrait 200%', smallPhone, 2.0),
      ('700×450 landscape 200%', const Size(700, 450), 2.0),
      ('844×390 landscape 200%', const Size(844, 390), 2.0),
      ('tablet landscape 200%', const Size(1366, 1024), 2.0),
      ('tablet portrait', const Size(834, 1194), 1.0),
    ]) {
      testWidgets(name, (tester) async {
        for (final (where, open) in journey) {
          await pumpApp(tester, size: size, textScale: scale);
          await open(tester);
          await tester.pumpAndSettle();
          await scrollThrough(tester, '$where at $name');
        }
      });
    }

    for (final size in [
      const Size(360, 640),
      const Size(390, 844),
      const Size(430, 932),
      const Size(768, 1024),
      const Size(1366, 1024),
    ]) {
      for (final locale in ['en', 'bn']) {
        testWidgets(
          '${size.width.toInt()} × ${size.height.toInt()} $locale at 200%',
          (tester) async {
            for (final (where, open) in journey) {
              await pumpApp(
                tester,
                size: size,
                textScale: 2,
                prefs: {'settings.locale': locale},
              );
              await open(tester);
              await tester.pumpAndSettle();
              await scrollThrough(tester, '$where at $size ($locale)');
            }
          },
        );
      }
    }
  });

  testWidgets(
    'long Bengali book, chapter and section titles reflow at 320dp 200%',
    (tester) async {
      const long =
          'বাংলাদেশ ও বিশ্বপরিচয়: পরিবেশ, জলবায়ু পরিবর্তন ও টেকসই উন্নয়নের পরিচিতি';
      final raw =
          jsonDecode(File(DemoBundle.jsonAsset).readAsStringSync())
              as Map<String, Object?>;
      (raw['book']! as Map)['title'] = long;
      for (final c in raw['chapters']! as List) {
        (c as Map)['title'] = '$long (${c['order']})';
      }
      for (final sec in raw['sections']! as List) {
        (sec as Map)['title'] = '${sec['title']}: $long';
      }
      for (final (where, open) in journey.take(3)) {
        await pumpApp(
          tester,
          size: smallPhone,
          textScale: 2,
          bundle: DemoBundle(raw),
        );
        await open(tester);
        await tester.pumpAndSettle();
        await scrollThrough(tester, 'long titles on $where');
      }
    },
  );

  group('F5: reduced motion, checked on separately mounted screens', () {
    for (final (where, open, screen) in [
      ('home', journey[0].$2, HomeScreen),
      ('learn', journey[1].$2, LearnScreen),
      ('reader', journey[2].$2, ReaderScreen),
      ('teacher answer', journey[4].$2, TeacherScreen),
      ('source page', journey[5].$2, SourcePageScreen),
    ]) {
      testWidgets('no animation runs on $where', (tester) async {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        await pumpApp(
          tester,
          prefs: {
            // A saved position puts the map's ripple in play.
            'private.demo.reader':
                '{"chapter":"demo-ch-1","section":"demo-sec-1-2","offset":0}',
          },
        );
        await open(tester);
        await tester.pumpAndSettle();
        expect(find.byType(screen), findsOneWidget, reason: 'mounted $where');
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.hasRunningAnimations, isFalse, reason: where);
      });
    }

    testWidgets(
      'the home map ripple never starts under reduced motion (first frames)',
      (tester) async {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        // Measured before anything settles: a settle would let a short animation finish
        // and hide it.
        await pumpApp(
          tester,
          settle: false,
          prefs: {
            'private.demo.reader':
                '{"chapter":"demo-ch-1","section":"demo-sec-1-2","offset":0}',
          },
        );
        await tester.pump();
        await tester.pump();
        expect(find.byType(HomeScreen), findsOneWidget);
        expect(
          find.text('Continue reading'),
          findsOneWidget,
          reason: 'map has a current stop',
        );
        expect(tester.hasRunningAnimations, isFalse);
      },
    );

    testWidgets('teacher progress is static while a turn runs', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await pumpApp(
        tester,
        tutor: DemoTutorRepository(
          () async => demoBundle,
          step: const Duration(seconds: 10),
        ),
      );
      routerOf(tester).go(Routes.teacher);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), grounded);
      await tester.pump();
      await tester.tap(find.byTooltip('Send question'));
      // The focused field's caret blink is Flutter's own ticker; measure Adhyay's widgets.
      FocusManager.instance.primaryFocus?.unfocus();
      // Let the tap's ink splash (Material touch feedback) finish; the turn is still running.
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Searching the book'), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
      // Let the turn finish so no timer outlives the test.
      await tester.pump(const Duration(seconds: 25));
      await tester.pumpAndSettle();
    });

    testWidgets(
      'control: without reduced motion the map ripple runs, then stops',
      (tester) async {
        await pumpApp(
          tester,
          settle: false,
          prefs: {
            'private.demo.reader':
                '{"chapter":"demo-ch-1","section":"demo-sec-1-2","offset":0}',
          },
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          tester.hasRunningAnimations,
          isTrue,
          reason: 'proves the check can fail',
        );
        await tester.pump(const Duration(seconds: 6));
        expect(
          tester.hasRunningAnimations,
          isFalse,
          reason: 'the waypoint settles',
        );
      },
    );
  });

  group('targets', () {
    for (final (where, open) in [journey[2], journey[4], journey[5]]) {
      testWidgets('$where meets 48dp and labelled-target guidelines', (
        tester,
      ) async {
        await pumpApp(tester);
        await open(tester);
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      });
    }
  });
}
