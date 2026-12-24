// Aurora 3.0 (U-02D) Practice Arena, Examinations & Learning Intelligence screenshots.
// Rendered by Flutter with the real bundled Inter + Hind Siliguri + Noto Sans Bengali +
// TiroBangla fonts. All captures here are fixture-driven demonstrations (no private
// learner records or live production backend mutations).
//
//   flutter test -j 1 --update-goldens test/visual/aurora_v3_u02d_goldens_test.dart
//   flutter test -j 1 test/visual/aurora_v3_u02d_goldens_test.dart
@Tags(['golden'])
library;

import 'package:adhyay/app/app.dart';
import 'package:adhyay/app/theme/theme.dart';
import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/content/models.dart';
import 'package:adhyay/core/progress/practice_repository.dart';
import 'package:adhyay/core/study/learning_repository.dart';
import 'package:adhyay/features/practice/presentation/attempt_screen.dart';
import 'package:adhyay/features/practice/presentation/result_screen.dart';
import 'package:adhyay/features/practice/presentation/study_screens.dart';
import 'package:adhyay/l10n/generated/app_localizations.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../core/api_client_test.dart' show FakeAdapter;
import '../core/backend_contract_test.dart' show data, json, raw;
import '../features/backend_mode_test.dart' show selection;
import '../features/practice_test.dart' show PracticeServer, tapNav;
import '../helpers.dart';
import 'journey_goldens_test.dart' show loadFonts;

const _out = '../../../../docs/v2/u02d/screenshots';

const _phone = Size(393, 852);
const _tablet = Size(1366, 1024);

String _isoDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

final _demoBook = const Book(
  id: 'demo-water',
  title: 'Science — Class 7 (Demo)',
  editionId: 'demo-original-2026',
  editionYear: 2026,
  grades: [7],
  provenanceStatus: 'mock',
  rightsStatus: 'open',
  revisionId: 'demo-water-r1',
);

final _analyticsFixture = Analytics.fromJson({
  'practice_minutes': 42,
  'review_minutes': 18,
  'chapters_completed': 4,
  'answered': 34,
  'correct': 26,
  'by_kind': {
    'mcq': [14, 12],
    'true_false': [8, 7],
    'numeric': [6, 4],
    'fill_blank': [4, 2],
    'short_answer': [2, 1],
  },
  'attempts': [
    {
      'id': 'att-10',
      'created_at': '2026-12-10T10:15:00+00:00',
      'correct_count': 8,
      'total_count': 10,
      'use': 'timed_exam',
    },
    {
      'id': 'att-9',
      'created_at': '2026-12-09T16:40:00+00:00',
      'correct_count': 5,
      'total_count': 6,
      'use': 'formative',
    },
    {
      'id': 'att-8',
      'created_at': '2026-12-08T14:20:00+00:00',
      'correct_count': 4,
      'total_count': 6,
      'use': 'formative',
    },
  ],
  'mastery': [
    {
      'concept_id': 'bank-water-cycle',
      'revision_id': 'demo-water-r1',
      'chapter_id': 'demo-r1-changes',
      'estimate': 0.91,
      'observed_answers': 12,
      'correct_answers': 11,
      'label': 'secure',
      'last_practised_at': '2026-12-10T10:15:00+00:00',
      'policy_version': 'bkt-uncalibrated-v1',
    },
    {
      'concept_id': 'bank-evaporation',
      'revision_id': 'demo-water-r1',
      'chapter_id': 'demo-r1-changes',
      'estimate': 0.68,
      'observed_answers': 8,
      'correct_answers': 5,
      'label': 'developing',
      'last_practised_at': '2026-12-09T16:40:00+00:00',
      'policy_version': 'bkt-uncalibrated-v1',
    },
    {
      'concept_id': 'bank-condensation',
      'revision_id': 'demo-water-r1',
      'chapter_id': 'demo-r1-changes',
      'estimate': 0.34,
      'observed_answers': 6,
      'correct_answers': 2,
      'label': 'needs_practice',
      'last_practised_at': '2026-12-08T14:20:00+00:00',
      'policy_version': 'bkt-uncalibrated-v1',
    },
    {
      'concept_id': 'bank-heat-transfer',
      'revision_id': 'demo-water-r1',
      'chapter_id': 'demo-r1-changes',
      'estimate': 0.50,
      'observed_answers': 2,
      'correct_answers': 1,
      'label': 'insufficient_data',
      'last_practised_at': null,
      'policy_version': 'bkt-uncalibrated-v1',
    },
    {
      'concept_id': 'bank-atmospheric-pressure',
      'revision_id': 'demo-water-r1',
      'chapter_id': 'demo-r1-changes',
      'estimate': 0.45,
      'observed_answers': 1,
      'correct_answers': 0,
      'label': 'insufficient_data',
      'last_practised_at': null,
      'policy_version': 'bkt-uncalibrated-v1',
    },
  ],
  'weekly': [
    {'week_start': '2026-11-16', 'answered': 6, 'correct': 3},
    {'week_start': '2026-11-23', 'answered': 8, 'correct': 5},
    {'week_start': '2026-11-30', 'answered': 10, 'correct': 8},
    {'week_start': '2026-12-07', 'answered': 10, 'correct': 9},
  ],
  'next_activity': null,
  'reading_time_measured': false,
});

final _recWeakFixture = [
  Recommendation.fromJson({
    'kind': 'practice',
    'reason_code': 'weak_concept',
    'concept_id': 'bank-condensation',
    'chapter_id': 'demo-r1-changes',
    'evidence': {'correct': 2, 'answers': 6},
    'policy_version': 'rec-v1',
  }),
];

// Fixed, or the planner golden shows a different date every day.
final _today = DateTime(2026, 12, 11);

final _planFixture = StudyPlan.fromJson({
  'id': 'plan-demo',
  'revision_id': 'demo-water-r1',
  'chapter_ids': ['demo-r1-changes'],
  'exam_date': _isoDay(_today.add(const Duration(days: 10))),
  'daily_minutes': 45,
  'weekday_minutes': null,
  'unscheduled_minutes': 15,
  'generated_at': '2026-12-10T08:00:00+00:00',
  'policy_version': 'greedy-constrained-v1',
  'activities': [
    {
      'id': 'a1',
      'day': _isoDay(_today),
      'kind': 'revise',
      'chapter_id': 'demo-r1-changes',
      'concept_id': 'bank-condensation',
      'minutes': 15,
      'status': 'done',
      'reason_code': 'weak_concept',
    },
    {
      'id': 'a2',
      'day': _isoDay(_today),
      'kind': 'practice',
      'chapter_id': 'demo-r1-changes',
      'concept_id': 'bank-evaporation',
      'minutes': 20,
      'status': 'planned',
      'reason_code': 'recent_mistakes',
    },
    {
      'id': 'a3',
      'day': _isoDay(_today.add(const Duration(days: 1))),
      'kind': 'learn',
      'chapter_id': 'demo-r1-changes',
      'concept_id': 'bank-heat-transfer',
      'minutes': 15,
      'status': 'planned',
      'reason_code': 'insufficient_data',
    },
    {
      'id': 'a4',
      'day': _isoDay(_today.add(const Duration(days: 2))),
      'kind': 'mock_exam',
      'chapter_id': 'demo-r1-changes',
      'concept_id': null,
      'minutes': 25,
      'status': 'planned',
      'reason_code': 'exam_soon',
    },
  ],
});

final _decksFixture = [
  const Deck('mistakes-r1', 'Mistakes — Changes of state', 5, 3),
  const Deck('deck-sci-7', 'Science — Water Cycle Definitions', 14, 4),
  const Deck('deck-math-7', 'Mathematics — Linear Equations', 10, 0),
];

final _notesFixture = [
  Note(
    'note-1',
    'Changes of state',
    'D-7',
    'Evaporation changes liquid water into water vapour at temperatures below boiling point.',
    'Key distinction: evaporation happens at the surface at any temperature, while boiling happens throughout the liquid at 100°C.',
    DateTime.parse('2026-12-10T09:15:00+00:00'),
  ),
  Note(
    'note-2',
    'Changes of state',
    'D-8',
    'Condensation occurs when water vapour cools on a cold surface and forms droplets.',
    'Example from class: water droplets outside a cold glass of water on a humid Dhaka afternoon.',
    DateTime.parse('2026-12-09T17:30:00+00:00'),
  ),
];

PracticeSet _multiKindSet({bool exam = false}) => PracticeSet.fromJson({
  'id': exam ? 'exam-set-1' : 'multi-set-1',
  'scope': {
    'book_id': 'demo-water',
    'revision_id': 'demo-water-r1',
    'chapter_ids': ['demo-r1-changes'],
  },
  'use': exam ? 'timed_exam' : 'formative',
  if (exam) 'time_limit_seconds': 600,
  'questions': [
    {
      'id': 'q-mcq',
      'kind': 'mcq',
      'prompt': 'What does evaporation change liquid water into?',
      'options': [
        {'id': 'ice', 'text': 'Ice crystals'},
        {'id': 'vapour', 'text': 'Water vapour'},
        {'id': 'salt', 'text': 'Dissolved salt'},
        {'id': 'steam-rock', 'text': 'Solid frost'},
      ],
    },
    {
      'id': 'q-tf',
      'kind': 'true_false',
      'prompt':
          'Evaporation only occurs after water reaches its boiling point of 100°C.',
      'options': [
        {'id': 'true', 'text': 'True'},
        {'id': 'false', 'text': 'False'},
      ],
    },
    {
      'id': 'q-num',
      'kind': 'numeric',
      'prompt':
          'At standard sea-level pressure, at what temperature does pure liquid water boil?',
      'options': <Object?>[],
      'unit': '°C',
    },
  ],
});

PracticeResult _gradedResult(String attemptId) => PracticeResult.fromJson({
  'attempt_id': attemptId,
  'correct_count': 2,
  'total_count': 3,
  'items': [
    {
      'question_id': 'q-mcq',
      'kind': 'mcq',
      'selected_option_id': 'vapour',
      'correct_option_id': 'vapour',
      'correct': true,
      'rationale':
          'Warm liquid molecules escape from the open water surface into the air as invisible water vapour.',
      'citations': [data('citation')],
    },
    {
      'question_id': 'q-tf',
      'kind': 'true_false',
      'selected_option_id': 'true',
      'correct_option_id': 'false',
      'correct': false,
      'rationale':
          'Evaporation takes place slowly at any temperature below boiling point; 100°C is specifically the boiling point.',
      'citations': [data('citation')],
    },
    {
      'question_id': 'q-num',
      'kind': 'numeric',
      'selected_option_id': null,
      'correct_option_id': null,
      'given': '100',
      'expected': '100 °C',
      'correct': true,
      'rationale':
          'Pure water boils at 100 °C under normal atmospheric pressure.',
      'citations': [data('citation')],
    },
  ],
});

Future<void> _pumpScreen(
  WidgetTester tester,
  Widget child, {
  Size size = _phone,
  double dpr = 2,
  Brightness brightness = Brightness.light,
  Locale locale = const Locale('en'),
  List<Object> overrides = const [],
}) async {
  tester.view
    ..physicalSize = size * dpr
    ..devicePixelRatio = dpr;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides.cast(),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(brightness),
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 200));
}

Future<void> _pumpPracticeShell(
  WidgetTester tester, {
  Size size = _phone,
  double dpr = 2,
  Brightness brightness = Brightness.light,
  Locale locale = const Locale('en'),
  List<Recommendation> recommendations = const [],
  bool includeInProgress = false,
}) async {
  final server = PracticeServer();
  server.submitted['attempt-9'] = (key: 'k-9', result: {'correct_count': 2});
  final auth = FakeAuthGateway(signedInAs: 'demo@adhyay.test');
  await pumpApp(
    tester,
    apiMode: true,
    size: size,
    dpr: dpr,
    prefs: {
      'private.uid-demo@adhyay.test.catalogue': selection,
      'settings.locale': locale.languageCode,
      'settings.theme_mode': brightness == Brightness.dark ? 'dark' : 'light',
    },
    overrides: [
      authGatewayProvider.overrideWithValue(auth),
      catalogueEditionProvider.overrideWithValue('demo-original-2026'),
      httpAdapterProvider.overrideWithValue(
        FakeAdapter((o) async {
          if (o.uri.path == '/v1/attempts' && o.method == 'GET') {
            return server.ok({
              'items': [
                if (includeInProgress)
                  {
                    'id': 'attempt-live',
                    'assessment_id': 'set-1',
                    'state': 'in_progress',
                    'scope': server.set['scope'],
                    'chapter_titles': ['Changes of state — Practice'],
                    'correct_count': null,
                    'total_count': 5,
                    'created_at': '2026-12-10T10:30:00+00:00',
                    'submitted_at': null,
                  },
                {
                  'id': 'attempt-9',
                  'assessment_id': 'set-1',
                  'state': 'submitted',
                  'scope': server.set['scope'],
                  'chapter_titles': ['Changes of state'],
                  'correct_count': 2,
                  'total_count': 3,
                  'created_at': '2026-12-09T10:00:00+00:00',
                  'submitted_at': '2026-12-09T10:06:00+00:00',
                },
              ],
              'next_cursor': null,
            });
          }
          return server.handle(o);
        }),
      ),
      recommendationsProvider.overrideWith((ref) async => recommendations),
    ],
  );
  await tapNav(tester, locale.languageCode == 'bn' ? 'অনুশীলন' : 'Practice');
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadFonts);

  testWidgets('01 Practice Arena (en light)', (tester) async {
    await _pumpPracticeShell(tester);
    await expectLater(
      find.byType(AdhyayApp),
      matchesGoldenFile('$_out/01_practice_arena_en_light_393x852.png'),
    );
  });

  testWidgets('02 Recommended practice & continue spotlight (en light)', (
    tester,
  ) async {
    await _pumpPracticeShell(
      tester,
      recommendations: _recWeakFixture,
      includeInProgress: true,
    );
    await expectLater(
      find.byType(AdhyayApp),
      matchesGoldenFile('$_out/02_recommended_practice_en_light_393x852.png'),
    );
  });

  testWidgets('03 Multiple-choice question (en light)', (tester) async {
    final set = _multiKindSet();
    await _pumpScreen(
      tester,
      const AttemptScreen(assessmentId: 'multi-set-1', attemptId: 'att-mcq'),
      overrides: [
        practiceSetProvider('multi-set-1').overrideWith((ref) async => set),
        practiceAttemptProvider('att-mcq').overrideWith(
          (ref) async => (assessmentId: 'multi-set-1', submitted: false),
        ),
      ],
    );
    await tester.tap(find.text('Water vapour'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/03_mcq_question_en_light_393x852.png'),
    );
  });

  testWidgets('04 True or false question (en light)', (tester) async {
    final set = _multiKindSet();
    await _pumpScreen(
      tester,
      const AttemptScreen(assessmentId: 'multi-set-1', attemptId: 'att-tf'),
      overrides: [
        practiceSetProvider('multi-set-1').overrideWith((ref) async => set),
        practiceAttemptProvider('att-tf').overrideWith(
          (ref) async => (assessmentId: 'multi-set-1', submitted: false),
        ),
      ],
    );
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('False'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/04_true_false_question_en_light_393x852.png'),
    );
  });

  testWidgets('05 Numerical / short-answer question (en light)', (
    tester,
  ) async {
    final set = _multiKindSet();
    await _pumpScreen(
      tester,
      const AttemptScreen(assessmentId: 'multi-set-1', attemptId: 'att-num'),
      overrides: [
        practiceSetProvider('multi-set-1').overrideWith((ref) async => set),
        practiceAttemptProvider('att-num').overrideWith(
          (ref) async => (assessmentId: 'multi-set-1', submitted: false),
        ),
      ],
    );
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '100');
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/05_numeric_short_answer_en_light_393x852.png'),
    );
  });

  testWidgets('06 Correct-answer explanation & evidence (en light)', (
    tester,
  ) async {
    final set = _multiKindSet();
    final result = _gradedResult('att-res-1');
    await _pumpScreen(
      tester,
      const ResultScreen(assessmentId: 'multi-set-1', attemptId: 'att-res-1'),
      overrides: [
        practiceSetProvider('multi-set-1').overrideWith((ref) async => set),
        practiceAttemptProvider('att-res-1').overrideWith(
          (ref) async => (assessmentId: 'multi-set-1', submitted: true),
        ),
        practiceResultProvider('att-res-1').overrideWith((ref) async => result),
      ],
    );
    await tester.scrollUntilVisible(
      find.text('Question 1'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '$_out/06_correct_answer_explanation_en_light_393x852.png',
      ),
    );
  });

  testWidgets('07 Incorrect-answer mistake review (en light)', (tester) async {
    final set = _multiKindSet();
    final result = _gradedResult('att-res-2');
    await _pumpScreen(
      tester,
      const ResultScreen(assessmentId: 'multi-set-1', attemptId: 'att-res-2'),
      overrides: [
        practiceSetProvider('multi-set-1').overrideWith((ref) async => set),
        practiceAttemptProvider('att-res-2').overrideWith(
          (ref) async => (assessmentId: 'multi-set-1', submitted: true),
        ),
        practiceResultProvider('att-res-2').overrideWith((ref) async => result),
      ],
    );
    await tester.scrollUntilVisible(
      find.text('Question 2'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 160));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '$_out/07_incorrect_answer_review_en_light_393x852.png',
      ),
    );
  });

  testWidgets('08 Examination overview (en light)', (tester) async {
    await _pumpPracticeShell(tester);
    await tester.scrollUntilVisible(
      find.text('Start practice'),
      280,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.timer_outlined).first);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -180));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(AdhyayApp),
      matchesGoldenFile('$_out/08_exam_overview_en_light_393x852.png'),
    );
  });

  testWidgets('09 Active timed examination (en light)', (tester) async {
    final set = _multiKindSet(exam: true);
    await _pumpScreen(
      tester,
      const AttemptScreen(assessmentId: 'exam-set-1', attemptId: 'att-exam'),
      overrides: [
        practiceSetProvider('exam-set-1').overrideWith((ref) async => set),
        practiceAttemptProvider('att-exam').overrideWith(
          (ref) async => (assessmentId: 'exam-set-1', submitted: false),
        ),
      ],
    );
    await tester.tap(find.text('Water vapour'));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 250));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/09_active_timed_exam_en_light_393x852.png'),
    );
  });

  testWidgets('10 Examination results (en light)', (tester) async {
    final set = _multiKindSet(exam: true);
    final result = _gradedResult('att-exam-res');
    await _pumpScreen(
      tester,
      const ResultScreen(assessmentId: 'exam-set-1', attemptId: 'att-exam-res'),
      overrides: [
        practiceSetProvider('exam-set-1').overrideWith((ref) async => set),
        practiceAttemptProvider('att-exam-res').overrideWith(
          (ref) async => (assessmentId: 'exam-set-1', submitted: true),
        ),
        practiceResultProvider(
          'att-exam-res',
        ).overrideWith((ref) async => result),
      ],
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/10_exam_results_en_light_393x852.png'),
    );
  });

  testWidgets('11 Learning analytics dashboard (en light)', (tester) async {
    await _pumpScreen(
      tester,
      const InsightsScreen(),
      overrides: [
        analyticsProvider.overrideWith((ref) async => _analyticsFixture),
        recommendationsProvider.overrideWith((ref) async => _recWeakFixture),
      ],
    );
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -320));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/11_learning_analytics_en_light_393x852.png'),
    );
  });

  testWidgets('12 Subject & concept mastery with insufficient evidence', (
    tester,
  ) async {
    await _pumpScreen(
      tester,
      const InsightsScreen(),
      overrides: [
        analyticsProvider.overrideWith((ref) async => _analyticsFixture),
        recommendationsProvider.overrideWith((ref) async => const []),
      ],
    );
    await tester.scrollUntilVisible(
      find.text('Not enough answers yet'),
      320,
      maxScrolls: 20,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -140));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/12_subject_mastery_en_light_393x852.png'),
    );
  });

  testWidgets('13 Daily study planner (en light)', (tester) async {
    final dio = Dio(BaseOptions(baseUrl: 'http://test.local'))
      ..httpClientAdapter = FakeAdapter(
        (_) async => json({...raw('books'), 'data': const <String, Object?>{}}),
      );
    final repo = LearningRepository(ApiClient(dio));
    await _pumpScreen(
      tester,
      PlanScreen(now: () => _today),
      overrides: [
        learningRepositoryProvider.overrideWithValue(repo),
        studyPlanProvider.overrideWith((ref) async => _planFixture),
        currentOutlineProvider.overrideWithValue(
          AsyncData((
            book: _demoBook,
            chapters: const <(Chapter, List<Section>)>[],
          )),
        ),
      ],
    );
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -170));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/13_daily_study_planner_en_light_393x852.png'),
    );
  });

  testWidgets('14 Flashcard deck discovery (en light)', (tester) async {
    await _pumpScreen(
      tester,
      const CardsScreen(),
      overrides: [decksProvider.overrideWith((ref) async => _decksFixture)],
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/14_flashcard_deck_en_light_393x852.png'),
    );
  });

  testWidgets('15 Flashcard review session with FSRS ratings (en light)', (
    tester,
  ) async {
    final dio = Dio(BaseOptions(baseUrl: 'http://test.local'))
      ..httpClientAdapter = FakeAdapter((RequestOptions o) async {
        if (o.uri.path == '/v1/flashcards/queue') {
          return json({
            ...raw('books'),
            'data': {
              'due_count': 3,
              'reviewed_today': 2,
              'cards': [
                {
                  'id': 'c1',
                  'front':
                      'Why do water droplets form on the outside of a cold glass?',
                  'back':
                      'Warm water vapour in the air cools on the glass surface and undergoes condensation into liquid droplets.',
                  'state': 'review',
                  'weak_concept': true,
                },
                {
                  'id': 'c2',
                  'front': 'Define evaporation.',
                  'back':
                      'The change of liquid water into water vapour below boiling point.',
                  'state': 'new',
                  'weak_concept': false,
                },
              ],
            },
          });
        }
        return json({
          ...raw('books'),
          'data': {'items': const <Object?>[]},
        });
      });
    final repo = LearningRepository(ApiClient(dio));
    await _pumpScreen(
      tester,
      const CardsScreen(),
      overrides: [
        learningRepositoryProvider.overrideWithValue(repo),
        decksProvider.overrideWith((ref) async => _decksFixture),
      ],
    );
    await tester.tap(find.text('Review due cards'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show answer'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/15_flashcard_review_en_light_393x852.png'),
    );
  });

  testWidgets('16 Notes and textbook-linked highlights (en light)', (
    tester,
  ) async {
    await _pumpScreen(
      tester,
      const NotesScreen(),
      overrides: [notesProvider.overrideWith((ref) async => _notesFixture)],
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/16_notes_highlights_en_light_393x852.png'),
    );
  });

  testWidgets('17 Bangla dark mode Practice Arena (bn dark)', (tester) async {
    await _pumpPracticeShell(
      tester,
      brightness: Brightness.dark,
      locale: const Locale('bn'),
      recommendations: _recWeakFixture,
    );
    await expectLater(
      find.byType(AdhyayApp),
      matchesGoldenFile('$_out/17_bangla_dark_mode_393x852.png'),
    );
  });

  testWidgets('18 Tablet study workspace (1366x1024)', (tester) async {
    await _pumpScreen(
      tester,
      const InsightsScreen(),
      size: _tablet,
      dpr: 1,
      overrides: [
        analyticsProvider.overrideWith((ref) async => _analyticsFixture),
        recommendationsProvider.overrideWith((ref) async => _recWeakFixture),
      ],
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/18_tablet_study_workspace_1366x1024.png'),
    );
  });
}
