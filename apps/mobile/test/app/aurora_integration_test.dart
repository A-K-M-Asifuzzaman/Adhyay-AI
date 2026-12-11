import 'dart:async';

import 'package:adhyay/app/app.dart';
import 'package:adhyay/app/router.dart';
import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/content/models.dart';
import 'package:adhyay/core/progress/practice_repository.dart';
import 'package:adhyay/design/aurora/aurora_content.dart';
import 'package:adhyay/design/aurora/aurora_motion.dart';
import 'package:adhyay/design/aurora/aurora_v3_components.dart';
import 'package:adhyay/features/reader/presentation/reader_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

BookOutline demoOutline({Book? book}) => (
  book: book ?? demoBundle.book,
  chapters: [
    for (final chapter in demoBundle.chapters)
      (
        chapter,
        demoBundle.sections.where((s) => s.chapterId == chapter.id).toList(),
      ),
  ],
);

ProviderContainer stateOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(AdhyayApp)));

void main() {
  testWidgets(
    'indexed tab stack survives resize and re-tap returns to its root',
    (tester) async {
      await pumpApp(tester);
      final router = stateOf(tester).read(routerProvider);
      router.go(Routes.section('demo-ch-1', 'demo-sec-1-1'));
      await tester.pumpAndSettle();
      expect(find.byType(ReaderScreen), findsOneWidget);
      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      tester.view.physicalSize =
          const Size(1024, 768) * tester.view.devicePixelRatio;
      await tester.pumpAndSettle();
      expect(find.byType(AuroraV3NavigationRail), findsOneWidget);
      await tester.tap(find.text('Learn'));
      await tester.pumpAndSettle();
      expect(find.byType(ReaderScreen), findsOneWidget);
      await tester.tap(find.text('Learn'));
      await tester.pumpAndSettle();
      expect(find.byType(ReaderScreen), findsNothing);
      expect(find.text('Your library'), findsOneWidget);
    },
  );

  testWidgets('appearance persists without discarding language or theme', (
    tester,
  ) async {
    final prefs = await pumpApp(
      tester,
      prefs: {'settings.locale': 'en', 'settings.theme_mode': 'dark'},
    );
    await tester.tap(find.byTooltip('Profile and settings'));
    await tester.pumpAndSettle();
    for (final label in ['Lightweight appearance', 'Reduce motion']) {
      final control = find.widgetWithText(SwitchListTile, label);
      await tester.ensureVisible(control);
      await tester.tap(control);
      await tester.pumpAndSettle();
    }
    await pumpApp(
      tester,
      prefs: {
        for (final key in prefs.getKeys())
          if (key.startsWith('settings.')) key: prefs.get(key)!,
      },
    );
    final orb = tester.element(find.byType(AuroraAssistantOrb));
    expect(auroraReducedMotion(orb), isTrue);
    expect(Theme.of(orb).brightness, Brightness.dark);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.text('Explore subjects'), findsOneWidget);
  });

  for (final (caseName, refusal) in [
    ('withdrawal', ApiErrorCode.notFound),
    ('expired authorization', ApiErrorCode.notFound),
    ('permission narrowed', ApiErrorCode.forbidden),
    ('server refusal', ApiErrorCode.dependencyUnavailable),
  ]) {
    testWidgets(
      'Home clears the old outline during refresh and after $caseName',
      (tester) async {
        final gateway = FakeAuthGateway(signedInAs: 'audit@example.test');
        final first = demoOutline();
        final refresh = Completer<Book>();
        await pumpApp(
          tester,
          apiMode: true,
          overrides: [
            authGatewayProvider.overrideWithValue(gateway),
            progressProvider.overrideWith((_) async => null),
            activeBookProvider.overrideWith(
              (ref) async => ref.watch(catalogueEpochProvider) == 0
                  ? first.book
                  : refresh.future,
            ),
            bookOutlineProvider.overrideWith((ref) async {
              await ref.watch(activeBookProvider.future);
              return first;
            }),
          ],
        );
        final sentinel = first.chapters.first.$2.first.title;
        expect(find.text(sentinel), findsWidgets);
        stateOf(tester).read(catalogueEpochProvider.notifier).bump();
        await tester.pump();
        expect(find.text(sentinel), findsNothing);
        expect(find.text('In this book'), findsNothing);
        refresh.completeError(ApiException(refusal));
        await tester.pumpAndSettle();
        expect(find.text(sentinel), findsNothing);
        expect(find.text('In this book'), findsNothing);
      },
    );
  }

  testWidgets('old account reply cannot repopulate the new learner dashboard', (
    tester,
  ) async {
    final gateway = FakeAuthGateway(signedInAs: 'first@example.test');
    final pending = Completer<Book>();
    final first = demoOutline();
    await pumpApp(
      tester,
      apiMode: true,
      settle: false,
      overrides: [
        authGatewayProvider.overrideWithValue(gateway),
        progressProvider.overrideWith((_) async => null),
        activeBookProvider.overrideWith((ref) async {
          final owner = ref.watch(sessionOwnerProvider);
          if (owner == 'uid-first@example.test') return pending.future;
          throw const ApiException(ApiErrorCode.notFound);
        }),
        bookOutlineProvider.overrideWith((ref) async {
          await ref.watch(activeBookProvider.future);
          return first;
        }),
      ],
    );
    await tester.pump();
    await tester.pump();
    await gateway.signIn('second@example.test', '');
    await tester.pumpAndSettle();
    pending.complete(first.book);
    await tester.pumpAndSettle();
    expect(find.text(first.chapters.first.$2.first.title), findsNothing);
    expect(find.text('In this book'), findsNothing);
  });

  testWidgets(
    'Home labels trusted offline data and never loads online progress',
    (tester) async {
      final offline = demoOutline(
        book: demoBundle.book.asOfflineCopy(DateTime.utc(2026, 11, 30)),
      );
      await pumpApp(
        tester,
        apiMode: true,
        overrides: [
          authGatewayProvider.overrideWithValue(
            FakeAuthGateway(signedInAs: 'audit@example.test'),
          ),
          activeBookProvider.overrideWith((_) async => offline.book),
          bookOutlineProvider.overrideWith((_) async => offline),
          progressProvider.overrideWith(
            (_) => throw StateError('no online request'),
          ),
        ],
      );
      expect(
        find.textContaining('Showing the copy you downloaded'),
        findsOneWidget,
      );
      expect(find.text('Your progress'), findsNothing);
      expect(find.text(offline.chapters.first.$2.first.title), findsWidgets);
    },
  );

  testWidgets(
    'Home reports only current chapter titles and actual submitted scores',
    (tester) async {
      final outline = demoOutline();
      final date = DateTime.utc(2026, 11, 30);
      final visible = ReadingEvent(
        ReadingEvent.opened,
        outline.chapters.first.$1.id,
        'old title',
        date,
        bookId: outline.book.id,
        revisionId: outline.book.revisionId,
      );
      final hidden = ReadingEvent(
        ReadingEvent.opened,
        'other-book',
        'withdrawn title',
        date,
      );
      await pumpApp(
        tester,
        apiMode: true,
        overrides: [
          authGatewayProvider.overrideWithValue(
            FakeAuthGateway(signedInAs: 'audit@example.test'),
          ),
          activeBookProvider.overrideWith((_) async => outline.book),
          bookOutlineProvider.overrideWith((_) async => outline),
          progressProvider.overrideWith(
            (_) async => ProgressReport(
              continueReading: visible,
              completed: const [],
              recent: [
                AttemptSummary(
                  id: 'run',
                  assessmentId: 'fixture',
                  submitted: true,
                  chapterTitles: const ['withdrawn title'],
                  correct: 2,
                  total: 3,
                  createdAt: date,
                  submittedAt: date,
                ),
              ],
              weak: const [],
              suggestions: const [],
              history: [visible, hidden],
            ),
          ),
        ],
      );
      expect(find.text('2 of 3 correct'), findsOneWidget);
      expect(
        find.textContaining(outline.chapters.first.$1.title),
        findsWidgets,
      );
      expect(find.textContaining('old title'), findsNothing);
      expect(find.textContaining('withdrawn title'), findsNothing);
    },
  );
}
