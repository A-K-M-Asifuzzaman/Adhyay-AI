// Goldens for the Phase B2 screens (practice, result, progress, photo), in API mode over
// the same in-process grading server the practice widget tests use.
@Tags(['golden'])
library;

import 'dart:io';

import 'package:adhyay/app/app.dart';
import 'package:adhyay/app/router.dart';
import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/photo/photo_questions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../core/api_client_test.dart' show FakeAdapter;
import '../features/backend_mode_test.dart' show selection;
import '../features/practice_test.dart'
    show PracticeServer, confirm, pick, start, tapNav;
import '../features/reader_journey_test.dart' show tapVisible;
import '../helpers.dart';
import 'journey_goldens_test.dart' show Config, loadFonts;

/// No platform picker in a golden: nothing to recover, nothing taken.
class _NoPhotos implements PhotoSource {
  @override
  Future<File?> take({required bool camera}) async => null;

  @override
  Future<File?> recover() async => null;
}

const configs = <Config>[
  (name: '390-light', size: Size(390, 844), scale: 1, dark: false, dpr: 2),
  (name: '390-dark', size: Size(390, 844), scale: 1, dark: true, dpr: 2),
  (name: '320-200pct', size: Size(320, 693), scale: 2, dark: false, dpr: 2),
  (name: 'tablet', size: Size(1024, 1366), scale: 1, dark: false, dpr: 1),
];

GoRouter routerOf(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(find.byType(AdhyayApp)),
).read(routerProvider);

Map<String, Object?> progressReport() => {
  'continue_reading': {
    'id': 'e1',
    'kind': 'chapter_opened',
    'book_id': 'demo-water',
    'revision_id': 'demo-water-r1',
    'chapter_id': 'demo-r1-changes',
    'chapter_title': 'DEMONSTRATION CONTENT - Changes of state',
    'recorded_at': '2026-11-07T10:00:00+00:00',
  },
  'completed_chapters': [],
  'recent_scores': [],
  'weak_chapters': [
    {
      'book_id': 'demo-water',
      'revision_id': 'demo-water-r1',
      'chapter_id': 'demo-r1-changes',
      'chapter_title': 'DEMONSTRATION CONTENT - Changes of state',
      'correct_count': 1,
      'total_count': 6,
      'attempt_id': 'attempt-1',
      'submitted_at': '2026-11-07T10:05:00+00:00',
    },
  ],
  'suggestions': [
    {
      'chapter_id': 'demo-r1-changes',
      'section_id': 'demo-r1-section-0',
      'section_title': 'Evaporation',
      'missed_count': 4,
      'evidence_attempt_id': 'attempt-1',
    },
  ],
  'history': [],
  'policy_version': 'latest-attempt-below-60pct-v1',
};

final screens = <String, Future<void> Function(WidgetTester, PracticeServer)>{
  'practice': (t, s) => tapNav(t, 'Practice'),
  'practice-question': (t, s) async {
    await tapNav(t, 'Practice');
    await start(t);
    await pick(t, 'Water vapour');
  },
  'practice-result': (t, s) async {
    await tapNav(t, 'Practice');
    await start(t);
    await pick(t, 'Water vapour');
    // Wide layouts show the review beside the question: no separate step.
    if (find.text('Review answers').evaluate().isNotEmpty) {
      await tapVisible(t, find.text('Review answers').first);
    }
    await tapVisible(t, find.text('Submit answers'));
    await confirm(t);
  },
  'progress': (t, s) async {
    s.progress = progressReport();
    routerOf(t).go(Routes.progress);
  },
  'sign-in': (t, s) async {},
  'choose': (t, s) async => routerOf(t).go(Routes.choose),
  'profile': (t, s) async {
    routerOf(t).push(Routes.profile);
  },
  // Not awaited: a pushed route's future completes only when it is popped.
  'photo': (t, s) async {
    routerOf(t).push(Routes.photo);
  },
};

void main() {
  setUpAll(loadFonts);
  late Directory tmp;
  setUp(() async => tmp = await Directory.systemTemp.createTemp('b2-golden-'));
  tearDown(() async => tmp.delete(recursive: true));

  for (final MapEntry(key: name, value: open) in screens.entries) {
    for (final c in configs) {
      testWidgets('$name ${c.name}', (tester) async {
        final server = PracticeServer();
        await pumpApp(
          tester,
          apiMode: true,
          size: c.size,
          dpr: c.dpr,
          textScale: c.scale,
          prefs: {
            'settings.locale': 'en',
            if (c.dark) 'settings.theme_mode': 'dark',
            'private.uid-a@example.test.catalogue': selection,
          },
          overrides: [
            authGatewayProvider.overrideWithValue(
              FakeAuthGateway(
                signedInAs: name == 'sign-in' ? null : 'a@example.test',
              ),
            ),
            catalogueEditionProvider.overrideWithValue('demo-original-2026'),
            httpAdapterProvider.overrideWithValue(FakeAdapter(server.handle)),
            photoStorageProvider.overrideWithValue(tmp),
            // The saved list is read from disk; real I/O never settles in a widget test.
            photoQuestionsProvider.overrideWith((ref) async => const []),
            photoSourceProvider.overrideWithValue(_NoPhotos()),
          ],
        );
        await open(tester, server);
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            name == 'choose'
                ? 'goldens/f01_choose_${c.name}.png'
                : 'goldens/b2_${name}_${c.name}.png',
          ),
        );
      });
    }
  }
}
