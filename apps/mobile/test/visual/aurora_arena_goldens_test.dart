@Tags(['golden'])
library;

import 'dart:async';

import 'package:adhyay/app/router.dart';
import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/design/aurora/aurora_v3_components.dart'
    show AuroraHorizontalBarMetric;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../core/api_client_test.dart' show FakeAdapter;
import '../features/backend_mode_test.dart' show routerOf, selection;
import '../features/practice_test.dart'
    show PracticeServer, confirm, pick, start, tapNav;
import '../features/reader_journey_test.dart' show tapVisible;
import '../helpers.dart';
import 'b2_goldens_test.dart' show progressReport;
import 'journey_goldens_test.dart' show loadFonts;

const folder = '../../../../docs/ui-05/screenshots/widget';

Map<String, Object?> _recordedProgress() {
  final report = progressReport();
  final opened = (report['continue_reading']! as Map).cast<String, Object?>();
  final complete = {
    ...opened,
    'kind': 'chapter_completed',
    'recorded_at': '2026-11-07T10:06:00+00:00',
  };
  return {
    ...report,
    'completed_chapters': [complete],
    'history': [complete, opened],
    'recent_scores': [
      {
        'id': 'attempt-1',
        'assessment_id': 'set-1',
        'state': 'submitted',
        'chapter_titles': [opened['chapter_title']],
        'correct_count': 1,
        'total_count': 6,
        'created_at': '2026-11-07T10:04:00+00:00',
        'submitted_at': '2026-11-07T10:05:00+00:00',
      },
    ],
  };
}

class OfflineArena extends PracticeServer {
  @override
  Future<ResponseBody> handle(RequestOptions options) async {
    if (options.uri.path == '/v1/learning/progress') {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    }
    return super.handle(options);
  }
}

Future<void> openArena(
  WidgetTester tester,
  PracticeServer server, {
  Size size = phone,
  double scale = 1,
  String locale = 'en',
  bool dark = true,
  bool lightweight = false,
}) async {
  await pumpApp(
    tester,
    apiMode: true,
    dpr: 1,
    size: size,
    textScale: scale,
    prefs: {
      'settings.locale': locale,
      'settings.theme_mode': dark ? 'dark' : 'light',
      'settings.reduce_motion': true,
      if (lightweight) 'settings.lightweight': true,
      'private.uid-a@example.test.catalogue': selection,
    },
    overrides: [
      authGatewayProvider.overrideWithValue(
        FakeAuthGateway(signedInAs: 'a@example.test'),
      ),
      catalogueEditionProvider.overrideWithValue('demo-original-2026'),
      httpAdapterProvider.overrideWithValue(FakeAdapter(server.handle)),
    ],
  );
  routerOf(tester).go(Routes.practice);
  await tester.pumpAndSettle();
}

Future<void> shot(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('$folder/$name.png'),
  );
}

Future<void> grade(WidgetTester tester) async {
  await start(tester);
  await pick(tester, 'Water vapour');
  if (find.text('Review answers').evaluate().isNotEmpty) {
    await tapVisible(tester, find.text('Review answers').first);
  }
  await tapVisible(tester, find.text('Submit answers'));
  await confirm(tester);
}

void main() {
  setUpAll(loadFonts);

  for (final (name, size, dark, light, locale, scale) in [
    ('practice-light', const Size(390, 844), false, false, 'en', 1.0),
    ('practice-lightweight', const Size(360, 640), true, true, 'en', 1.0),
    ('practice-bangla-200', const Size(360, 640), false, false, 'bn', 2.0),
  ]) {
    testWidgets(name, (tester) async {
      await openArena(
        tester,
        PracticeServer(),
        size: size,
        scale: scale,
        dark: dark,
        lightweight: light,
        locale: locale,
      );
      await shot(tester, name);
    });
  }

  // U-02D: the question map sits beside the question from the wide breakpoint (840); a
  // portrait tablet uses one column and reaches the map through review (accepted in CI-01).
  testWidgets(
    'one column on tablet portrait: no question map beside the question',
    (tester) async {
      await openArena(tester, PracticeServer(), size: const Size(768, 1024));
      await start(tester);
      await pick(tester, 'Water vapour');
      expect(find.text('Question 1 of 3'), findsOneWidget);
      expect(find.text('Question map'), findsNothing);
      await shot(tester, 'tablet-portrait-question-map');
    },
  );

  testWidgets('question and map side by side from the wide breakpoint', (
    tester,
  ) async {
    await openArena(tester, PracticeServer(), size: const Size(840, 1024));
    await start(tester);
    await pick(tester, 'Water vapour');
    expect(
      tester.getRect(find.text('Question map')).left,
      greaterThan(tester.getRect(find.text('Question 1 of 3')).left),
    );
  });

  testWidgets('landscape result with exact counts and explanation outcomes', (
    tester,
  ) async {
    await openArena(
      tester,
      PracticeServer(),
      size: const Size(1366, 1024),
      dark: false,
    );
    await grade(tester);
    // One answered correctly; the other two were never answered, and U-02D counts them as
    // not answered rather than incorrect.
    expect(find.text('33%'), findsOneWidget);
    expect(find.text('Correct · 1'), findsOneWidget);
    expect(find.text('Incorrect · 0'), findsOneWidget);
    expect(find.text('Not answered · 2'), findsOneWidget);
    await shot(tester, 'tablet-landscape-result');
  });

  testWidgets('numbered source with the actual excerpt in a practice outcome', (
    tester,
  ) async {
    await openArena(tester, PracticeServer(), size: const Size(430, 932));
    await grade(tester);
    await tapVisible(tester, find.text('Read the excerpt').first);
    await tester.ensureVisible(find.text('Question 1'));
    await shot(tester, 'numbered-result-evidence');
  });

  testWidgets(
    'authorized analytics report with exact topic bar and suggestions',
    (tester) async {
      final server = PracticeServer()..progress = _recordedProgress();
      await openArena(tester, server, size: const Size(1366, 1024));
      routerOf(tester).push(Routes.progress);
      await tester.pumpAndSettle();
      // U-02D draws the topic bar as an AuroraHorizontalBarMetric (was LinearProgressIndicator).
      final bar = tester.widget<AuroraHorizontalBarMetric>(
        find.byType(AuroraHorizontalBarMetric),
      );
      expect(bar.fraction, 1 / 6);
      expect(bar.valueLabel, '1 / 6');
      expect(find.text('Reading history'), findsOneWidget);
      expect(find.text('Re-read “Evaporation” (4 missed)'), findsOneWidget);
      await shot(tester, 'analytics-landscape');
    },
  );

  testWidgets('progress empty report', (tester) async {
    await openArena(tester, PracticeServer(), dark: false);
    routerOf(tester).push(Routes.progress);
    await tester.pumpAndSettle();
    expect(find.text('Nothing recorded yet'), findsOneWidget);
    await shot(tester, 'progress-empty');
  });

  testWidgets('progress offline failure', (tester) async {
    await openArena(tester, OfflineArena());
    routerOf(tester).push(Routes.progress);
    await tester.pumpAndSettle();
    expect(find.textContaining('Can’t reach Adhyay'), findsOneWidget);
    await shot(tester, 'progress-offline');
  });

  testWidgets('assessment access denied', (tester) async {
    await openArena(tester, PracticeServer()..assessmentAllowed = false);
    routerOf(tester).push(Routes.attempt('set-1', 'attempt-1'));
    await tester.pumpAndSettle();
    expect(find.byType(RadioListTile<String>), findsNothing);
    await shot(tester, 'assessment-denied');
  });

  testWidgets('submitted answers waiting for the server', (tester) async {
    final pending = Completer<void>();
    final server = PracticeServer()..submitGate = pending.future;
    await openArena(tester, server);
    await tapNav(tester, 'Practice');
    await start(tester);
    await pick(tester, 'Water vapour');
    await tapVisible(tester, find.text('Review answers').first);
    await tapVisible(tester, find.text('Submit answers'));
    await confirm(tester);
    await tester.ensureVisible(find.text('Submitting answers…'));
    await shot(tester, 'submission-pending');
    pending.complete();
    await tester.pumpAndSettle();
  });
}
