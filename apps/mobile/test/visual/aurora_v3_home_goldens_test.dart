// Aurora 3.0 (U-01) reference Home screen verification screenshots.
// Rendered by Flutter with the real bundled Inter + Hind Siliguri + Noto Sans Bengali
// fonts across English/Bangla, Light/Dark, and representative device sizes.
//
//   flutter test -j 1 --update-goldens test/visual/aurora_v3_home_goldens_test.dart
//   flutter test -j 1 test/visual/aurora_v3_home_goldens_test.dart
@Tags(['golden'])
library;

import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/progress/practice_repository.dart';
import 'package:adhyay/core/study/learning_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import 'journey_goldens_test.dart' show loadFonts;

const _out = '../../../../docs/v2/u01/screenshots/after';

void main() {
  setUpAll(loadFonts);

  // Core 4-matrix: English & Bangla × Light & Dark at 393×852 (matches before captures).
  for (final locale in ['en', 'bn']) {
    for (final dark in [false, true]) {
      final mode = dark ? 'dark' : 'light';
      testWidgets('after home $locale $mode 393x852', (tester) async {
        await pumpApp(
          tester,
          size: const Size(393, 852),
          dpr: 2,
          prefs: {'settings.locale': locale, 'settings.theme_mode': mode},
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('$_out/home_${locale}_${mode}_393x852.png'),
        );
      });
    }
  }

  // Representative responsive matrix: 360×800, 430×932, and 1024×1366 tablet.
  for (final (name, locale, size, dpr) in [
    ('home_bn_light_360x800', 'bn', const Size(360, 800), 2.0),
    ('home_en_light_430x932', 'en', const Size(430, 932), 2.0),
    ('home_bn_light_tablet_1024x1366', 'bn', const Size(1024, 1366), 1.0),
  ]) {
    testWidgets('after $name', (tester) async {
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

  // Online API-connected state (plan, flashcards, mastery, recent progress).
  testWidgets('after home en light online 393x852', (tester) async {
    final outline = (
      book: demoBundle.book,
      chapters: [
        for (final ch in demoBundle.chapters)
          (ch, demoBundle.sections.where((s) => s.chapterId == ch.id).toList()),
      ],
    );
    final today = DateTime.utc(2026, 12, 10);
    await pumpApp(
      tester,
      apiMode: true,
      size: const Size(393, 852),
      dpr: 2,
      prefs: {'settings.locale': 'en', 'settings.theme_mode': 'light'},
      overrides: [
        authGatewayProvider.overrideWithValue(
          FakeAuthGateway(signedInAs: 'student@adhyay.test'),
        ),
        activeBookProvider.overrideWith((_) async => outline.book),
        bookOutlineProvider.overrideWith((_) async => outline),
        recommendationsProvider.overrideWith(
          (_) async => const [
            Recommendation('flashcards', 'cards_due', null, null, null, {
              'due': 5,
            }),
          ],
        ),
        studyPlanProvider.overrideWith(
          (_) async => StudyPlan(
            'plan-1',
            outline.book.revisionId ?? 'rev-1',
            DateTime.utc(2026, 12, 25),
            45,
            [
              PlanActivity(
                'act-1',
                today,
                'practice',
                outline.chapters.first.$1.id,
                'bank-photosynthesis',
                20,
                'pending',
                'low_mastery',
              ),
            ],
            0,
          ),
        ),
        decksProvider.overrideWith(
          (_) async => const [Deck('deck-1', 'Science', 14, 5)],
        ),
        progressProvider.overrideWith(
          (_) async => ProgressReport(
            continueReading: null,
            completed: [
              ReadingEvent(
                ReadingEvent.completed,
                outline.chapters.first.$1.id,
                outline.chapters.first.$1.title,
                today,
                bookId: outline.book.id,
                revisionId: outline.book.revisionId,
              ),
            ],
            recent: [
              AttemptSummary(
                id: 'att-1',
                assessmentId: 'asm-1',
                submitted: true,
                chapterTitles: [outline.chapters.first.$1.title],
                correct: 4,
                total: 5,
                createdAt: today,
                submittedAt: today,
              ),
            ],
            weak: [
              (
                bookId: outline.book.id,
                revisionId: outline.book.revisionId,
                chapterId: outline.chapters.first.$1.id,
                title: outline.chapters.first.$1.title,
                correct: 2,
                total: 5,
                at: today,
              ),
            ],
            suggestions: const [],
            history: [
              ReadingEvent(
                ReadingEvent.opened,
                outline.chapters.first.$1.id,
                outline.chapters.first.$1.title,
                today,
                bookId: outline.book.id,
                revisionId: outline.book.revisionId,
              ),
            ],
          ),
        ),
      ],
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/home_en_light_online_393x852.png'),
    );
  });
}
