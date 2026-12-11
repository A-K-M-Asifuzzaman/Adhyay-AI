import 'package:adhyay/app/theme/theme.dart';
import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/content/models.dart';
import 'package:adhyay/core/progress/practice_repository.dart';
import 'package:adhyay/core/study/learning_repository.dart';
import 'package:adhyay/design/aurora/aurora_v3_components.dart';
import 'package:adhyay/features/practice/presentation/attempt_screen.dart';
import 'package:adhyay/features/practice/presentation/practice_screen.dart';
import 'package:adhyay/features/practice/presentation/study_screens.dart';
import 'package:adhyay/l10n/generated/app_localizations.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../core/api_client_test.dart' show FakeAdapter;
import '../core/backend_contract_test.dart' show json, raw;

Widget _wrap(
  Widget child, {
  List<Object> overrides = const [],
  Brightness brightness = Brightness.light,
  Locale locale = const Locale('en'),
  bool disableAnimations = false,
  double textScale = 1,
}) {
  return ProviderScope(
    overrides: overrides.cast(),
    child: MaterialApp(
      theme: buildTheme(brightness),
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, widget) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: disableAnimations,
          textScaler: TextScaler.linear(textScale),
        ),
        child: widget!,
      ),
      home: child,
    ),
  );
}

class _StudyApi {
  final reviewed = <Map<String, Object?>>[];
  final updatedActivities = <Map<String, Object?>>[];
  final deletedNotes = <String>[];
  String lastNotesQuery = '';

  List<Map<String, Object?>> activities = [
    {
      'id': 'act-1',
      'day': _isoDay(DateTime.now()),
      'kind': 'practice',
      'chapter_id': 'ch-1',
      'concept_id': 'bank-water-cycle',
      'minutes': 20,
      'status': 'planned',
      'reason_code': 'weak_concept',
    },
    {
      'id': 'act-2',
      'day': _isoDay(DateTime.now().add(const Duration(days: 1))),
      'kind': 'revise',
      'chapter_id': 'ch-1',
      'concept_id': 'bank-condensation',
      'minutes': 15,
      'status': 'planned',
      'reason_code': 'recent_mistakes',
    },
  ];

  List<Map<String, Object?>> notes = [
    {
      'id': 'n-1',
      'chapter_title': 'Changes of state',
      'printed_page_label': 'D-7',
      'quote': 'Evaporation changes liquid water into water vapour.',
      'body': 'Remember surface area increases evaporation rate.',
      'updated_at': '2026-12-10T09:00:00+00:00',
    },
  ];

  static String _isoDay(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  ResponseBody _ok(Object? data, [int status = 200]) =>
      json({...raw('books'), 'data': data}, status);

  Future<ResponseBody> handle(RequestOptions o) async {
    final path = o.uri.path;
    if (path == '/v1/learning/study-plan' && o.method == 'GET') {
      return _ok({
        'id': 'plan-1',
        'revision_id': 'demo-water-r1',
        'chapter_ids': ['ch-1'],
        'exam_date': _isoDay(DateTime.now().add(const Duration(days: 12))),
        'daily_minutes': 45,
        'weekday_minutes': null,
        'unscheduled_minutes': 20,
        'generated_at': '2026-12-10T08:00:00+00:00',
        'policy_version': 'greedy-constrained-v1',
        'activities': activities,
      });
    }
    if (path.startsWith('/v1/learning/study-plan/activities/') &&
        o.method == 'PATCH') {
      final id = path.split('/').last;
      final body = (o.data as Map).cast<String, Object?>();
      updatedActivities.add({'id': id, ...body});
      for (final a in activities) {
        if (a['id'] == id) {
          if (body['status'] != null) a['status'] = body['status'];
          if (body['day'] != null) a['day'] = body['day'];
        }
      }
      return _ok({
        'id': 'plan-1',
        'revision_id': 'demo-water-r1',
        'chapter_ids': ['ch-1'],
        'exam_date': _isoDay(DateTime.now().add(const Duration(days: 12))),
        'daily_minutes': 45,
        'weekday_minutes': null,
        'unscheduled_minutes': 20,
        'generated_at': '2026-12-10T08:00:00+00:00',
        'policy_version': 'greedy-constrained-v1',
        'activities': activities,
      });
    }
    if (path == '/v1/flashcards/decks' && o.method == 'GET') {
      return _ok({
        'items': [
          {
            'id': 'mistakes-r1',
            'title': 'Mistakes to revisit',
            'card_count': 4,
            'due_count': 2,
          },
          {
            'id': 'deck-sci',
            'title': 'Science — Water Cycle',
            'card_count': 8,
            'due_count': 1,
          },
        ],
      });
    }
    if (path == '/v1/flashcards/queue' && o.method == 'GET') {
      return _ok({
        'due_count': 1,
        'reviewed_today': 2,
        'cards': [
          {
            'id': 'card-1',
            'front': 'What process changes water vapour back to liquid?',
            'back': 'Condensation changes water vapour into liquid water.',
            'state': 'review',
            'weak_concept': true,
          },
        ],
      });
    }
    if (path.endsWith('/reviews') && o.method == 'POST') {
      reviewed.add((o.data as Map).cast<String, Object?>());
      return _ok({'ok': true});
    }
    if (path == '/v1/notes' && o.method == 'GET') {
      final q = o.uri.queryParameters['q'] ?? '';
      lastNotesQuery = q;
      final filtered = q.isEmpty
          ? notes
          : notes
                .where(
                  (n) => (n['body']! as String).toLowerCase().contains(
                    q.toLowerCase(),
                  ),
                )
                .toList();
      return _ok({'items': filtered});
    }
    if (path.startsWith('/v1/notes/') && o.method == 'DELETE') {
      final id = path.split('/').last;
      deletedNotes.add(id);
      notes.removeWhere((n) => n['id'] == id);
      return _ok({'deleted': true});
    }
    return _ok({'items': const <Object?>[]});
  }
}

void main() {
  testWidgets(
    'AuroraFlashcardSurface swaps immediately under reduced motion and animates normally otherwise',
    (tester) async {
      var revealed = false;
      Widget build(bool reduced) => _wrap(
        StatefulBuilder(
          builder: (context, setState) => Scaffold(
            body: AuroraFlashcardSurface(
              front: const Text('Front prompt'),
              back: const Text('Back answer'),
              revealed: revealed,
              frontBadge: 'Front',
              backBadge: 'Back',
              weakBadge: 'Needs review',
              onTapReveal: () => setState(() => revealed = true),
            ),
          ),
        ),
        disableAnimations: reduced,
      );

      // Reduced motion: no AnimatedSwitcher flip, instant face swap.
      await tester.pumpWidget(build(true));
      expect(find.text('Front prompt'), findsOneWidget);
      expect(find.byType(AnimatedSwitcher), findsNothing);
      await tester.tap(find.text('Front prompt'));
      await tester.pump();
      expect(find.text('Back answer'), findsOneWidget);
      expect(tester.binding.hasScheduledFrame, isFalse);

      // Standard motion: AnimatedSwitcher flip transition active.
      revealed = false;
      await tester.pumpWidget(build(false));
      expect(find.byType(AnimatedSwitcher), findsOneWidget);
      await tester.tap(find.text('Front prompt'));
      await tester.pumpAndSettle();
      expect(find.text('Back answer'), findsOneWidget);
    },
  );

  testWidgets(
    'ExamClock shifts to urgent live-region badge and invokes onExpired when time elapses',
    (tester) async {
      var expired = false;
      final deadline = DateTime.now().add(const Duration(seconds: 40));
      await tester.pumpWidget(
        _wrap(
          Scaffold(
            body: ExamClock(
              deadline: deadline,
              onExpired: () => expired = true,
            ),
          ),
        ),
      );
      expect(find.byType(AuroraExamTimerBadge), findsOneWidget);
      final badge = tester.widget<AuroraExamTimerBadge>(
        find.byType(AuroraExamTimerBadge),
      );
      expect(badge.urgent, isTrue);
      expect(expired, isFalse);

      // Already-elapsed deadline triggers onExpired on the next 1s tick.
      await tester.pumpWidget(
        _wrap(
          Scaffold(
            body: ExamClock(
              deadline: DateTime.now().subtract(const Duration(seconds: 2)),
              onExpired: () => expired = true,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(expired, isTrue);
    },
  );

  testWidgets(
    'AttemptScreen supports all 5 question types including numeric unit and Bangla digits',
    (tester) async {
      final set = PracticeSet.fromJson({
        'id': 'set-5',
        'scope': {
          'book_id': 'demo-water',
          'revision_id': 'demo-water-r1',
          'chapter_ids': ['ch-1'],
        },
        'use': 'formative',
        'questions': [
          {
            'id': 'q-mcq',
            'kind': 'mcq',
            'prompt': 'Which state has fixed volume but no fixed shape?',
            'options': [
              {'id': 'a', 'text': 'Liquid'},
              {'id': 'b', 'text': 'Solid'},
            ],
          },
          {
            'id': 'q-tf',
            'kind': 'true_false',
            'prompt': 'Water boils at 100°C at standard atmospheric pressure.',
            'options': [
              {'id': 'true', 'text': 'True'},
              {'id': 'false', 'text': 'False'},
            ],
          },
          {
            'id': 'q-num',
            'kind': 'numeric',
            'prompt': 'How many chambers does a human heart have?',
            'options': <Object?>[],
            'unit': 'chambers',
          },
          {
            'id': 'q-fill',
            'kind': 'fill_blank',
            'prompt': 'Liquid water changes to vapour during ____.',
            'options': <Object?>[],
          },
          {
            'id': 'q-short',
            'kind': 'short_answer',
            'prompt': 'Explain why wet clothes dry faster on a windy day.',
            'options': <Object?>[],
          },
        ],
      });

      await tester.pumpWidget(
        _wrap(
          const AttemptScreen(assessmentId: 'set-5', attemptId: 'att-5'),
          overrides: [
            practiceSetProvider('set-5').overrideWith((ref) async => set),
            practiceAttemptProvider('att-5').overrideWith(
              (ref) async => (assessmentId: 'set-5', submitted: false),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Multiple choice'), findsOneWidget);
      await tester.tap(find.text('Liquid'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('True or false'), findsOneWidget);
      await tester.tap(find.text('True'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Number answers'), findsOneWidget);
      expect(find.text('chambers'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '৪');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Fill in the blank'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'evaporation');

      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Short answer'), findsOneWidget);
      await tester.enterText(
        find.byType(TextField),
        'Moving air carries water vapour away.',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'PlanScreen displays Today, overflow warning, and executes Done action',
    (tester) async {
      final api = _StudyApi();
      final dio = Dio(BaseOptions(baseUrl: 'http://test.local'))
        ..httpClientAdapter = FakeAdapter(api.handle);
      final repo = LearningRepository(ApiClient(dio));
      await tester.pumpWidget(
        _wrap(
          const PlanScreen(),
          overrides: [
            learningRepositoryProvider.overrideWithValue(repo),
            currentOutlineProvider.overrideWithValue(
              const AsyncData((
                book: Book(
                  id: 'demo-water',
                  title: 'Science — Class 7',
                  editionId: 'demo',
                  editionYear: 2026,
                  grades: [7],
                  provenanceStatus: 'mock',
                  rightsStatus: 'open',
                  revisionId: 'demo-water-r1',
                ),
                chapters: <(Chapter, List<Section>)>[],
              )),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Today'), findsOneWidget);
      expect(find.textContaining('20 min'), findsWidgets);
      await tester.ensureVisible(find.text('Mark as done').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark as done').first);
      await tester.pumpAndSettle();
      expect(api.updatedActivities, isNotEmpty);
      expect(api.updatedActivities.first['status'], 'done');
    },
  );

  testWidgets(
    'CardsScreen renders decks, reveals card, and posts exact FSRS rating',
    (tester) async {
      final api = _StudyApi();
      final dio = Dio(BaseOptions(baseUrl: 'http://test.local'))
        ..httpClientAdapter = FakeAdapter(api.handle);
      final repo = LearningRepository(ApiClient(dio));
      await tester.pumpWidget(
        _wrap(
          const CardsScreen(),
          overrides: [learningRepositoryProvider.overrideWithValue(repo)],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('My mistakes'), findsOneWidget);
      expect(find.text('Science — Water Cycle'), findsOneWidget);

      await tester.tap(find.text('Review due cards'));
      await tester.pumpAndSettle();
      expect(find.text('From a topic that needs practice'), findsOneWidget);
      await tester.tap(find.text('Show answer'));
      await tester.pumpAndSettle();
      expect(
        find.text('Condensation changes water vapour into liquid water.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Good'));
      await tester.pumpAndSettle();
      expect(api.reviewed, hasLength(1));
      expect(api.reviewed.single['rating'], 3);
    },
  );

  testWidgets(
    'NotesScreen renders quote callout, searches notes, and deletes a note',
    (tester) async {
      final api = _StudyApi();
      final dio = Dio(BaseOptions(baseUrl: 'http://test.local'))
        ..httpClientAdapter = FakeAdapter(api.handle);
      final repo = LearningRepository(ApiClient(dio));
      await tester.pumpWidget(
        _wrap(
          const NotesScreen(),
          overrides: [learningRepositoryProvider.overrideWithValue(repo)],
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('“Evaporation changes liquid water into water vapour.”'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField), 'surface');
      await tester.pumpAndSettle();
      expect(api.lastNotesQuery, 'surface');

      await tester.tap(find.byIcon(Icons.delete_outline_rounded));
      await tester.pumpAndSettle();
      expect(api.deletedNotes, ['n-1']);
    },
  );

  testWidgets(
    'PracticePage and StudyHub fit at 320dp 200% text scale and 1366x1024 tablet without overflow',
    (tester) async {
      for (final (size, scale) in [
        (const Size(320, 640), 2.0),
        (const Size(360, 800), 1.0),
        (const Size(1366, 1024), 1.0),
      ]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          _wrap(
            const PracticePage(
              title: 'Practice',
              children: [
                ArenaIntro(
                  title: 'Practice Arena',
                  description: 'Curriculum-grounded practice and exams.',
                  icon: Icons.quiz_rounded,
                ),
                SizedBox(height: 16),
                StudyHub(),
              ],
            ),
            textScale: scale,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    },
  );
}
