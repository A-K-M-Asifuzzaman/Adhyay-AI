// Flagship workstream A: any class and version can be browsed and added from the chooser,
// the AI Teacher can be asked about a whole book, and the contract 4.2 answer additions
// (verification, maths, clarification, visualization) are read and shown. All text here is
// synthetic.
import 'dart:io';

import 'package:adhyay/app/theme/theme.dart';
import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/content/models.dart';
import 'package:adhyay/core/content/offline_library.dart';
import 'package:adhyay/core/content/official_books.dart';
import 'package:adhyay/core/content/scope.dart';
import 'package:adhyay/core/settings/settings.dart';
import 'package:adhyay/features/account/presentation/onboarding_screen.dart';
import 'package:adhyay/features/curriculum/presentation/choose_book_screen.dart';
import 'package:adhyay/features/curriculum/presentation/personal_pdf.dart';
import 'package:adhyay/features/tutor/data/answer_extras.dart';
import 'package:adhyay/features/tutor/data/tutor_repository.dart';
import 'package:adhyay/features/tutor/presentation/answer_extras_view.dart';
import 'package:adhyay/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/backend_contract_test.dart'
    show Backend, book, chapter, dio, firstItem, json;
import '../helpers.dart' show pumpApp;
import 'aurora_teacher_test.dart' show ControlledTutor;
import 'reader_journey_test.dart' show tapNav, tapVisible;

const _sha = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

OfficialBook _official(String token, String title, int grade, String state) =>
    OfficialBook.fromJson({
      'title': title,
      'grade': grade >= 9 ? '9-10' : '$grade',
      'subject_family': 'mathematics',
      'official_page': 'https://nctb.gov.bd/pages/static-pages/example',
      'availability': state,
      'book_id': 'nctb-2026-$token',
      'pdf_url': 'https://drive.egovcloud.gov.bd/index.php/s/$token/download',
      'source_sha256': _sha,
    });

Map<String, Object?> _answer(Map<String, Object?> extra) => {
  'answer_status': 'grounded',
  'text': 'Synthetic answer.',
  'claims': <Object?>[],
  'citations': <Object?>[],
  'limitations': <Object?>[],
  ...extra,
};

Widget _host(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.light),
  locale: const Locale('en'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  group('whole-book tutor scope (contract 4.1)', () {
    test('no chapter: chapter_ids is left out; a chapter is still sent', () {
      final whole = TutorScope(book: book, grade: 6);
      expect(whole.toJson().containsKey('chapter_ids'), isFalse);
      expect(whole.toJson()['book_id'], book.id);
      final paged = TutorScope(book: book, grade: 6, pageId: 'p-9');
      expect(paged.toJson()['page_id'], 'p-9');
      expect(
        TutorScope(book: book, chapter: chapter, grade: 6).toJson(),
        containsPair('chapter_ids', [chapter.id]),
      );
      expect(whole == TutorScope(book: book, grade: 6), isTrue);
      expect(
        whole == TutorScope(book: book, chapter: chapter, grade: 6),
        isFalse,
      );
    });

    test('a whole-book session is created without chapter_ids', () async {
      final backend = Backend();
      await ApiTutorRepository(backend.client)
          .ask(
            TutorAttempt(
              question: 'Synthetic question?',
              scope: TutorScope(book: book, grade: 6),
            ),
          )
          .toList();
      final session = backend.requests.firstWhere(
        (o) => o.method == 'POST' && o.uri.path == '/v1/tutor/sessions',
      );
      final scope = Map<String, Object?>.from(
        (session.data as Map)['scope'] as Map,
      );
      expect(scope.containsKey('chapter_ids'), isFalse);
      expect(scope['book_id'], book.id);
      expect(scope['revision_id'], book.revisionId);
    });
  });

  group('contract 4.2 answer additions', () {
    test('parse every field; absent or malformed reads as null', () {
      final a = TutorAnswer.fromJson(
        _answer({
          'verification': {'source': 'verified', 'calculation': 'verified'},
          'reference': {
            'status': 'ambiguous',
            'candidates': [
              {'page_id': 'p-1', 'printed_page': '19', 'label': 'Ex 1.2'},
              {'page_id': 'p-2', 'printed_page': '23'},
              {'printed_page': 'no id'},
            ],
          },
          'math': {
            'problem': '2x+3=7',
            'concept': 'linear equation',
            'given': ['2x+3=7'],
            'formula': 'ax+b=c',
            'steps': ['2x = 4', 'x = 2'],
            'final_answer': 'x = 2',
            'check': {
              'method': 'substitution',
              'passed': true,
              'detail': '2·2+3 = 7',
            },
          },
          'visualization': {
            'type': 'linear_equation',
            'params': {'a': 2, 'b': 3, 'c': 7},
            'alt_text': 'Balance of 2x+3 and 7',
          },
        }),
      );
      expect(a.verification?.source, 'verified');
      expect(a.verification?.calculation, 'verified');
      expect(a.reference?.status, 'ambiguous');
      expect(a.reference?.candidates.map((c) => c.pageId), ['p-1', 'p-2']);
      expect(a.math?.steps, ['2x = 4', 'x = 2']);
      expect(a.math?.finalAnswer, 'x = 2');
      expect(a.math?.checkPassed, isTrue);
      expect(a.visualization?['type'], 'linear_equation');
      // Kept when citations are refreshed.
      expect(a.withCitations(const []).math?.finalAnswer, 'x = 2');

      final plain = TutorAnswer.fromJson(
        _answer({
          'verification': 'yes',
          'math': {'steps': 'not a list'},
        }),
      );
      expect(plain.verification, isNull);
      expect(plain.math, isNull);
      expect(plain.reference, isNull);
      expect(plain.visualization, isNull);
      expect(plain.needsClarification, isFalse);
      expect(
        TutorAnswer.fromJson(
          _answer({'answer_status': 'needs_clarification'}),
        ).needsClarification,
        isTrue,
      );
    });

    testWidgets('verification shows states, never a percentage', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const Column(
            children: [
              VerificationBadges(
                verification: AnswerVerification(
                  source: 'verified',
                  calculation: 'verified',
                ),
              ),
              VerificationBadges(
                verification: AnswerVerification(source: 'insufficient'),
              ),
              VerificationBadges(
                verification: AnswerVerification(
                  source: 'unavailable',
                  calculation: 'unavailable',
                ),
              ),
            ],
          ),
        ),
      );
      expect(find.text('Source verified'), findsOneWidget);
      expect(find.text('Calculation verified'), findsOneWidget);
      expect(find.text('Evidence insufficient'), findsOneWidget);
      expect(find.text('Verification unavailable'), findsOneWidget);
      expect(find.textContaining('%'), findsNothing);
    });

    testWidgets('the worked maths and the visualization slot render', (
      tester,
    ) async {
      const math = AnswerMath(
        concept: 'linear equation',
        given: ['2x+3=7'],
        formula: 'ax+b=c',
        steps: ['2x = 4', 'x = 2'],
        finalAnswer: 'x = 2',
        checkPassed: true,
        checkDetail: '2·2+3 = 7',
      );
      await tester.pumpWidget(
        _host(
          const Column(
            children: [
              MathWorkCard(math: math),
              VisualizationSlot(
                payload: {'type': 'number_line', 'alt_text': 'A number line'},
              ),
            ],
          ),
        ),
      );
      for (final text in [
        'Concept',
        'linear equation',
        'Formula',
        '1. 2x = 4',
        '2. x = 2',
        'Final answer',
        'x = 2',
        'Check passed',
        '2·2+3 = 7',
        'A number line',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
    });

    testWidgets('clarification: candidates are tappable, with a fallback', (
      tester,
    ) async {
      final picked = <String>[];
      var fallback = 0;
      await tester.pumpWidget(
        _host(
          ClarificationCard(
            reference: const AnswerReference(
              status: 'ambiguous',
              candidates: [
                ReferenceCandidate(pageId: 'p-1', label: 'Exercise 1.2'),
                ReferenceCandidate(pageId: 'p-2', printedPage: '23'),
              ],
            ),
            onCandidate: (c) => picked.add(c.pageId),
            onPickPage: () => fallback++,
          ),
        ),
      );
      expect(find.text('Which one do you mean?'), findsOneWidget);
      await tester.tap(find.text('Exercise 1.2'));
      await tester.tap(find.text('Page 23'));
      await tester.tap(find.text('Choose a page in the book'));
      expect(picked, ['p-1', 'p-2']);
      expect(fallback, 1);

      await tester.pumpWidget(
        _host(
          ClarificationCard(
            reference: null,
            onCandidate: null,
            onPickPage: () => fallback++,
          ),
        ),
      );
      expect(find.textContaining("couldn't tell which page"), findsOneWidget);
      await tester.tap(find.text('Choose a page in the book'));
      expect(fallback, 2);
    });
  });

  testWidgets(
    'AI Teacher: whole-book question; a clarification candidate re-asks that page',
    (tester) async {
      final tutor = ControlledTutor();
      await pumpApp(tester, tutor: tutor);
      await tapNav(tester, 'AI Teacher');
      await tapVisible(tester, find.text('Learning context'));
      await tapVisible(
        tester,
        find.byKey(const ValueKey('teacher-scope-whole-book')),
      );
      await tester.enterText(find.byType(TextField), 'Solve exercise 1.2');
      await tester.pump();
      await tester.tap(find.byTooltip('Send question'));
      await tester.pump();
      final first = tutor.attempts.single;
      expect(first.scope.chapter, isNull);
      expect(first.scope.toJson().containsKey('chapter_ids'), isFalse);

      tutor.streams.single.add(
        TutorCompleted(
          TutorAnswer.fromJson(
            _answer({
              'answer_status': 'needs_clarification',
              'reference': {
                'status': 'ambiguous',
                'candidates': [
                  {'page_id': 'demo-page-2', 'label': 'Exercise 1.2 (page 2)'},
                ],
              },
            }),
          ),
          isMock: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Which one do you mean?'), findsOneWidget);
      await tapVisible(tester, find.text('Exercise 1.2 (page 2)'));
      expect(tutor.attempts, hasLength(2));
      final again = tutor.attempts.last;
      expect(again.question, 'Solve exercise 1.2');
      expect(again.scope.pageId, 'demo-page-2');
      expect(again.scope.chapter, isNull);
      expect(again.scope.book.id, first.scope.book.id);
    },
  );

  group('chooser: any class and version', () {
    testWidgets('browses past the saved class, adds a book and makes it current', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(430 * 3, 1400 * 3)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      // The learner's guided setup chose Class 7, English version.
      SharedPreferences.setMockInitialValues({
        'settings.locale': 'en',
        'private.learner-1.catalogue':
            '{"grade":7,"medium":"english","subject":"science",'
            '"edition":"nctb-2026","book":"nctb-2026-Sci7","revision":"r-sci7"}',
      });
      final prefs = await SharedPreferences.getInstance();
      final listed = <({int grade, String medium})>[];
      final shelves = <({int grade, String medium, String edition})>[];
      final added = <String>[];
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          usesApiProvider.overrideWithValue(true),
          sessionOwnerProvider.overrideWithValue('learner-1'),
          gradesProvider.overrideWith((ref) async => const [6, 7, 8, 9, 10]),
          editionsProvider.overrideWith(
            (ref) async => const [(id: 'nctb-2026', year: 2026)],
          ),
          catalogueBooksProvider.overrideWith((ref, filter) async {
            shelves.add(filter);
            return const [];
          }),
          offlineEntriesProvider.overrideWith((ref) async => const []),
          personalPdfsProvider.overrideWith((ref) async => const <File>[]),
          officialBooksForProvider.overrideWith((ref, key) async {
            listed.add(key);
            return [
              _official(
                'Math${key.grade}',
                'Mathematics',
                key.grade,
                'add_to_library',
              ),
              _official(
                'Hist${key.grade}',
                'History',
                key.grade,
                'official_link',
              ),
            ];
          }),
          addToLibraryProvider.overrideWithValue(
            (b) async => added.add(b.bookId),
          ),
          findHeldBookProvider.overrideWithValue(
            (id, grade, medium) async => (
              book: Book(
                id: id,
                title: 'Mathematics',
                editionId: 'nctb-2026',
                editionYear: 2026,
                grades: [grade],
                provenanceStatus: 'official',
                rightsStatus: 'learner_copy',
                subjectId: 'mathematics',
                medium: medium,
                revisionId: 'r-$id',
              ),
              edition: 'nctb-2026',
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final router = GoRouter(
        initialLocation: '/learn/choose',
        routes: [
          GoRoute(
            path: '/learn',
            builder: (_, _) => const Text('LEARN'),
            routes: [
              GoRoute(
                path: 'choose',
                builder: (_, _) => const ChooseBookScreen(),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: buildTheme(Brightness.light),
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Starts on the saved class and version.
      expect(listed.last, (grade: 7, medium: 'english'));
      expect(find.text('Add from NCTB 2026'), findsOneWidget);

      // Another class and version: listed whatever the saved class is.
      await tester.tap(find.text('Class 8'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bangla'));
      await tester.pumpAndSettle();
      expect(listed.last, (grade: 8, medium: 'bangla'));
      expect(shelves.last, (grade: 8, medium: 'bangla', edition: 'nctb-2026'));

      // Class 10 stays the learner's class; the repository maps it to the 9–10 books.
      await tester.tap(find.text('Class 10'));
      await tester.pumpAndSettle();
      expect(listed.last, (grade: 10, medium: 'bangla'));
      expect(shelves.last.grade, 10);
      expect(find.text('Classes 9 and 10 use the same books.'), findsOneWidget);
      expect(find.byTooltip('Open on nctb.gov.bd'), findsOneWidget);

      // Adding makes the book current and returns.
      await tester.tap(
        find.byKey(const ValueKey('choose-add-nctb-2026-Math10')),
      );
      await tester.pumpAndSettle();
      expect(added, ['nctb-2026-Math10']);
      final chosen = container.read(catalogueSelectionProvider)!;
      expect(
        (chosen.grade, chosen.medium, chosen.bookId, chosen.revisionId),
        (10, 'bangla', 'nctb-2026-Math10', 'r-nctb-2026-Math10'),
      );
      expect(chosen.editionId, 'nctb-2026');
      expect(find.text('LEARN'), findsOneWidget);
    });
  });

  test('Class 10 reads the combined 9–10 books and keeps Class 10', () async {
    final asked = <Map<String, String>>[];
    final combined = {
      ...firstItem('books'),
      'grades': [9],
      'medium': 'bangla',
    };
    final repo = ApiContentRepository(
      ApiClient(
        dio((o) async {
          asked.add(o.uri.queryParameters);
          return json({
            'status': 'live',
            'request_id': 'r',
            'contract_version': '1.0.0-draft.1',
            'data': {
              'items': [combined],
              'next_cursor': null,
            },
          });
        }),
      ),
      selection: CatalogueSelection(
        grade: 10,
        medium: 'bangla',
        subjectId: combined['subject_id'] as String?,
        editionId: combined['edition_id'] as String?,
      ),
      editionId: combined['edition_id']! as String,
    );
    final active = await repo.activeBook();
    expect(active.id, combined['id']);
    expect(asked.single['grade'], '9');
    // The tutor scope names the book's own class, as the server checks it.
    expect(active.grades, [9]);
  });

  testWidgets('guided setup drops a book that is not in the new class', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'settings.locale': 'en',
      'private.learner-1.catalogue':
          '{"grade":7,"medium":"english","subject":"science",'
          '"edition":"nctb-2026","book":"nctb-2026-Sci7","revision":"r-sci7"}',
    });
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        sessionOwnerProvider.overrideWithValue('learner-1'),
        gradesProvider.overrideWith((ref) async => const [6, 7, 8, 9, 10]),
        editionsProvider.overrideWith(
          (ref) async => const [(id: 'nctb-2026', year: 2026)],
        ),
        catalogueEditionProvider.overrideWithValue('nctb-2026'),
        catalogueBooksProvider.overrideWith((ref, f) async => const []),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const StudentOnboardingScreen(initialStep: 2),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Class 10'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finish setup'));
    await tester.pumpAndSettle();
    final saved = container.read(catalogueSelectionProvider)!;
    expect((saved.grade, saved.medium), (10, 'english'));
    expect((saved.bookId, saved.revisionId), (null, null));
    expect(saved.subjectId, 'science');
    expect(saved.editionId, 'nctb-2026');
  });
}
