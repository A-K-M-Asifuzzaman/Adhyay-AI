// Phase B2.2/B2.3: Practice Arena and progress screens over an in-process server that
// grades like the real one (the real endpoints are tested in services/api/tests).
import 'dart:convert';

import 'package:adhyay/app/app.dart';
import 'package:adhyay/app/router.dart';
import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/features/account/presentation/sign_in_screen.dart';
import 'package:adhyay/features/practice/data/practice_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../core/api_client_test.dart' show FakeAdapter;
import '../core/backend_contract_test.dart' show data, json, raw;
import '../helpers.dart';
import 'backend_mode_test.dart' show WidgetBackend, routerOf, selection;
import 'reader_journey_test.dart' show tapVisible;
import 'package:adhyay/core/navigation/routes.dart';
import 'package:adhyay/design/aurora/aurora_v3_components.dart';

const bank = {
  'q-1': ('What does evaporation change liquid water into?', 'vapour'),
  'q-2': ('What does condensation change water vapour into?', 'liquid'),
  'q-3': ('What holds the water in this demonstration?', 'tray'),
};
const options = {
  'q-1': [
    ('ice', 'Ice'),
    ('vapour', 'Water vapour'),
    ('salt', 'Salt'),
    ('steel', 'Steel'),
  ],
  'q-2': [
    ('liquid', 'Liquid water'),
    ('air', 'Dry air'),
    ('sand', 'Sand'),
    ('light', 'Light'),
  ],
  'q-3': [
    ('bottle', 'A bottle'),
    ('cloud', 'A cloud'),
    ('tray', 'A shallow tray'),
    ('pipe', 'A pipe'),
  ],
};

class PracticeServer {
  final catalogue = WidgetBackend();
  final requests = <RequestOptions>[];
  final submitted = <String, ({String key, Map<String, Object?> result})>{};
  int attempts = 0;

  /// Save the next submission but drop its response, like a lost connection.
  int dropSubmit = 0;
  bool resultsAllowed = true;
  bool assessmentAllowed = true;
  bool hasQuestions = true;
  bool historyTitlesAllowed = true;
  bool progressAllowed = true;
  Future<void>? submitGate;
  Future<void>? resultGate;
  Future<void>? progressGate;
  Map<String, Object?> progress = {
    'continue_reading': null,
    'completed_chapters': [],
    'recent_scores': [],
    'weak_chapters': [],
    'suggestions': [],
    'history': [],
    'policy_version': 'latest-attempt-below-60pct-v1',
  };

  List<RequestOptions> posts(String suffix) => [
    for (final o in requests)
      if (o.method == 'POST' && o.uri.path.endsWith(suffix)) o,
  ];

  Map<String, Object?> get set => {
    'id': 'set-1',
    'scope': {
      'grade': 6,
      'medium': 'english',
      'track': 'general_secondary',
      'edition_id': 'demo-original-2026',
      'book_id': 'demo-water',
      'revision_id': 'demo-water-r1',
      'chapter_ids': ['demo-r1-changes'],
    },
    'questions': [
      for (final MapEntry(:key, :value) in bank.entries)
        {
          'id': key,
          'concept_id': 'demo',
          'prompt': value.$1,
          'options': [
            for (final (id, text) in options[key]!) {'id': id, 'text': text},
          ],
          'time_limit_seconds': 120,
          'provenance_status': 'mock',
        },
    ],
    'use': 'formative',
  };

  ResponseBody ok(Object? value, [int status = 200]) =>
      json({...raw('books'), 'data': value}, status);

  ResponseBody conflict() => json({
    'status': 'mock',
    'request_id': 'r',
    'error': {'code': 'conflict', 'retryable': false},
  }, 409);

  ResponseBody unavailable() => json({
    'status': 'error',
    'request_id': 'r',
    'error': {'code': 'not_found', 'retryable': false},
  }, 404);

  Future<ResponseBody> handle(RequestOptions o) async {
    requests.add(o);
    final path = o.uri.path;
    if (o.headers['Authorization'] is! String) return catalogue.handle(o);
    if (path == '/v1/assessments') {
      return hasQuestions ? ok(set, 201) : unavailable();
    }
    if (path == '/v1/assessments/set-1') {
      return assessmentAllowed ? ok(set) : unavailable();
    }
    if (path == '/v1/attempts' && o.method == 'POST') {
      return ok({
        'id': 'attempt-${++attempts}',
        'assessment_id': 'set-1',
        'state': 'in_progress',
      }, 201);
    }
    if (path == '/v1/attempts') {
      return ok({
        'items': [
          for (final MapEntry(:key, :value) in submitted.entries)
            {
              'id': key,
              'assessment_id': 'set-1',
              'state': 'submitted',
              'scope': set['scope'],
              'chapter_titles': [
                if (historyTitlesAllowed)
                  'DEMONSTRATION CONTENT - Changes of state',
              ],
              'correct_count': value.result['correct_count'],
              'total_count': 3,
              'created_at': '2026-11-07T10:00:00+00:00',
              'submitted_at': '2026-11-07T10:05:00+00:00',
            },
        ],
        'next_cursor': null,
      });
    }
    final attempt = path.split('/').elementAtOrNull(3);
    if (path.startsWith('/v1/attempts/') && path == '/v1/attempts/$attempt') {
      return ok({
        'id': attempt,
        'assessment_id': 'set-1',
        'state': submitted.containsKey(attempt) ? 'submitted' : 'in_progress',
      });
    }
    if (path.endsWith('/submit')) {
      await submitGate;
      final key = o.headers['Idempotency-Key'] as String;
      if (submitted[attempt] case final saved?) {
        return saved.key == key ? ok(saved.result) : conflict();
      }
      final chosen = {
        for (final a in (o.data as Map)['answers'] as List)
          (a as Map)['question_id']: a['option_id'],
      };
      final items = [
        for (final MapEntry(:key, :value) in bank.entries)
          {
            'question_id': key,
            'selected_option_id': chosen[key],
            'correct_option_id': value.$2,
            'correct': chosen[key] == value.$2,
            'rationale': 'The page says so (demonstration).',
            'citations': [data('citation')],
          },
      ];
      final result = {
        'attempt_id': attempt,
        'correct_count': items.where((i) => i['correct'] == true).length,
        'total_count': 3,
        'items': items,
        'policy_version': 'formative-v1',
      };
      submitted[attempt!] = (key: key, result: result);
      if (dropSubmit-- > 0) {
        throw DioException(
          requestOptions: o,
          type: DioExceptionType.connectionError,
        );
      }
      return ok(result);
    }
    if (path.endsWith('/result')) {
      await resultGate;
      if (!resultsAllowed) return unavailable();
      final saved = submitted[attempt];
      return saved == null ? conflict() : ok(saved.result);
    }
    if (path == '/v1/learning/progress') {
      await progressGate;
      return progressAllowed ? ok(progress) : unavailable();
    }
    if (path == '/v1/learning/events') {
      return ok({
        ...(o.data as Map).cast<String, Object?>(),
        'chapter_title': 'x',
        'recorded_at': '2026-11-07T10:00:00+00:00',
      }, 201);
    }
    return catalogue.handle(o);
  }
}

Future<FakeAuthGateway> pumpPractice(
  WidgetTester tester,
  PracticeServer server, {
  Size size = phone,
  double textScale = 1,
  List<Override> overrides = const [],
}) async {
  final auth = FakeAuthGateway(signedInAs: 'a@example.test');
  await pumpApp(
    tester,
    apiMode: true,
    size: size,
    textScale: textScale,
    prefs: {'private.uid-a@example.test.catalogue': selection},
    overrides: [
      authGatewayProvider.overrideWithValue(auth),
      catalogueEditionProvider.overrideWithValue('demo-original-2026'),
      httpAdapterProvider.overrideWithValue(FakeAdapter(server.handle)),
      ...overrides,
    ],
  );
  await tapNav(tester, 'Practice');
  return auth;
}

/// A primary destination: the bottom bar on phones, the rail on tablets.
Future<void> tapNav(WidgetTester tester, String label) async {
  await tester.tap(
    find
        .descendant(
          of: find.byWidgetPredicate(
            (w) => w is AuroraV3NavigationBar || w is AuroraV3NavigationRail,
          ),
          matching: find.text(label),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

Future<void> start(WidgetTester tester) async {
  await tapVisible(tester, find.text('Start practice'));
  expect(find.text('Question 1 of 3'), findsOneWidget);
}

/// The confirmation dialog's Submit.
Future<void> confirm(WidgetTester tester) => tapVisible(
  tester,
  find.descendant(
    of: find.byType(AlertDialog),
    matching: find.text('Submit answers'),
  ),
);

Future<void> pick(WidgetTester tester, String option) =>
    tapVisible(tester, find.text(option));

void main() {
  testWidgets('a whole attempt: counter, navigation, review, confirm, result', (
    tester,
  ) async {
    final server = PracticeServer();
    await pumpPractice(tester, server);
    expect(find.textContaining("Adhyay's demonstration book"), findsOneWidget);
    await start(tester);
    await pick(tester, 'Water vapour');
    await tapVisible(tester, find.text('Next'));
    expect(find.text('Question 2 of 3'), findsOneWidget);
    await tapVisible(tester, find.text('Previous'));
    expect(find.text('Question 1 of 3'), findsOneWidget);
    final radio = tester.widget<RadioGroup<String>>(
      find.byType(RadioGroup<String>),
    );
    expect(radio.groupValue, 'vapour', reason: 'a choice survives navigation');
    await tapVisible(tester, find.text('Next'));
    await tapVisible(tester, find.text('Next'));
    expect(find.text('Question 3 of 3'), findsOneWidget);
    expect(find.text('Next'), findsNothing);
    await tapVisible(tester, find.text('Review answers').first);
    expect(find.text('Answered 1 of 3'), findsOneWidget);
    expect(find.textContaining('Not answered'), findsNWidgets(2));
    // Jump back from the review to an unanswered question.
    await tapVisible(tester, find.text('Question 3'));
    await pick(tester, 'A bottle');
    await tapVisible(tester, find.text('Review answers').first);

    // Nothing graded so far: no answer key has been received.
    final before = jsonEncode([for (final o in server.requests) o.uri.path]);
    expect(before, isNot(contains('submit')));
    await tapVisible(tester, find.text('Submit answers'));
    expect(
      find.textContaining('Unanswered questions count as incorrect'),
      findsOneWidget,
    );
    await tapVisible(tester, find.text('Keep answering'));
    expect(server.posts('/submit'), isEmpty, reason: 'cancel sends nothing');
    await tapVisible(tester, find.text('Submit answers'));
    await confirm(tester);

    expect(find.text('1 of 3 correct'), findsOneWidget);
    expect(find.textContaining('not an exam grade'), findsOneWidget);
    expect(find.text('Your answer: Water vapour'), findsOneWidget);
    expect(find.text('Your answer: A bottle'), findsOneWidget);
    expect(find.text('Correct answer: A shallow tray'), findsOneWidget);
    expect(find.text("You didn't answer this question."), findsOneWidget);
    expect(find.text('Explanation'), findsNWidgets(3));
    expect(find.text('Source: page D-7'), findsNWidgets(3));
    final body = server.posts('/submit').single.data as Map;
    expect(
      body['answers'],
      hasLength(2),
      reason: 'only chosen answers are sent',
    );

    // Retry: a new attempt on the same questions, starting blank.
    await tapVisible(tester, find.text('Practise again'));
    expect(find.text('Question 1 of 3'), findsOneWidget);
    expect(
      tester
          .widget<RadioGroup<String>>(find.byType(RadioGroup<String>))
          .groupValue,
      isNull,
    );
    expect(server.posts('/v1/attempts'), hasLength(2));

    // Back on the Practice tab, a chapter can be started again (not left spinning).
    routerOf(tester).go(Routes.practice);
    await tester.pumpAndSettle();
    final startButton = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Start practice'),
        matching: find.byWidgetPredicate((w) => w is FilledButton),
      ),
    );
    expect(startButton.onPressed, isNotNull);
  });

  testWidgets('history lists graded attempts with their server score', (
    tester,
  ) async {
    final server = PracticeServer()
      ..submitted['attempt-9'] = (key: 'k', result: {'correct_count': 2});
    await pumpPractice(tester, server);
    await tester.scrollUntilVisible(
      find.text('Your practice'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('2 of 3 correct'), findsOneWidget);
  });

  testWidgets(
    'a lost submit response is retried with the same key, graded once',
    (tester) async {
      final server = PracticeServer()..dropSubmit = 1;
      await pumpPractice(tester, server);
      await start(tester);
      await pick(tester, 'Water vapour');
      await tapVisible(tester, find.text('Review answers').first);
      await tapVisible(tester, find.text('Submit answers'));
      await confirm(tester);
      expect(find.textContaining('Can’t reach Adhyay'), findsOneWidget);
      expect(
        find.text('Answered 1 of 3'),
        findsOneWidget,
        reason: 'answers kept',
      );
      await tapVisible(tester, find.text('Try again'));
      await confirm(tester);
      expect(find.text('1 of 3 correct'), findsOneWidget);
      final keys = {
        for (final o in server.posts('/submit')) o.headers['Idempotency-Key'],
      };
      expect(server.posts('/submit'), hasLength(2));
      expect(keys, hasLength(1));
      expect(server.submitted, hasLength(1));
    },
  );

  testWidgets('an attempt already submitted elsewhere shows its saved result', (
    tester,
  ) async {
    final server = PracticeServer();
    await pumpPractice(tester, server);
    await start(tester);
    server.submitted['attempt-1'] = (
      key: 'another-device',
      result: {
        'attempt_id': 'attempt-1',
        'correct_count': 3,
        'total_count': 3,
        'items': [
          for (final MapEntry(:key, :value) in bank.entries)
            {
              'question_id': key,
              'selected_option_id': value.$2,
              'correct_option_id': value.$2,
              'correct': true,
              'rationale': 'Saved.',
              'citations': [data('citation')],
            },
        ],
        'policy_version': 'formative-v1',
      },
    );
    await tapVisible(tester, find.text('Review answers').first);
    await tapVisible(tester, find.text('Submit answers'));
    await confirm(tester);
    expect(find.text('3 of 3 correct'), findsOneWidget);
  });

  for (final (name, size) in [
    ('phone', phone),
    ('320dp', smallPhone),
    ('tablet', tablet),
  ]) {
    testWidgets('$name at 200% text: question, review and result fit', (
      tester,
    ) async {
      final server = PracticeServer();
      await pumpPractice(tester, server, size: size, textScale: 2);
      await start(tester);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await pick(tester, 'Water vapour');
      await tapVisible(tester, find.text('Review answers').first);
      await tapVisible(tester, find.text('Submit answers'));
      await confirm(tester);
      expect(find.text('1 of 3 correct'), findsOneWidget);
      // Overflow in any of these layouts fails the test with a RenderFlex error.
    });
  }

  testWidgets(
    'progress: reading, scores and what to revise, without mastery claims',
    (tester) async {
      final server = PracticeServer()
        ..progress = {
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
      await pumpPractice(tester, server);
      await tapVisible(tester, find.text('Your progress'));
      expect(find.text('Continue reading'), findsOneWidget);
      expect(find.text('Worth revising'), findsOneWidget);
      expect(
        find.text('1 of 6 correct in your latest practice of this chapter.'),
        findsOneWidget,
      );
      expect(
        find.textContaining("It isn't a measure of mastery"),
        findsOneWidget,
      );
      await tapVisible(tester, find.text('Re-read “Evaporation” (4 missed)'));
      expect(
        find.text('Evaporation'),
        findsWidgets,
        reason: 'opens the section',
      );
    },
  );

  testWidgets('a new learner on the device starts with none of the answers', (
    tester,
  ) async {
    final server = PracticeServer();
    final auth = await pumpPractice(tester, server);
    await start(tester);
    await pick(tester, 'Water vapour');
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AdhyayApp)),
    );
    expect(container.read(attemptProvider('attempt-1')).answers, isNotEmpty);
    await auth.signOut();
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);
    await auth.signIn('b@example.test', 'secret-pass');
    await tester.pumpAndSettle();
    expect(container.read(attemptProvider('attempt-1')).answers, isEmpty);
  });

  testWidgets('reading records chapter opens once and completion on request', (
    tester,
  ) async {
    final server = PracticeServer();
    await pumpPractice(tester, server);
    routerOf(tester).go(Routes.section('demo-r1-changes', 'demo-r1-section-0'));
    await tester.pumpAndSettle();
    Future<void> reach(String label) => tester.scrollUntilVisible(
      find.text(label),
      300,
      scrollable: find.byType(Scrollable).hitTestable().first,
    );
    await reach('Next section');
    await tapVisible(tester, find.text('Next section'));
    await reach('Mark chapter as read');
    List<Map> events() => [
      for (final o in server.posts('/v1/learning/events')) o.data as Map,
    ];
    expect([for (final e in events()) e['kind']], ['chapter_opened']);
    expect(events().single['revision_id'], 'demo-water-r1');
    await tapVisible(tester, find.text('Mark chapter as read'));
    expect(find.text('Chapter marked as read.'), findsOneWidget);
    expect(
      [for (final e in events()) e['kind']],
      ['chapter_opened', 'chapter_completed'],
    );
    expect({for (final e in events()) e['id']}, hasLength(2));
  });

  testWidgets('without the backend, practice says it needs the server', (
    tester,
  ) async {
    await pumpApp(tester);
    await tapNav(tester, 'Practice');
    expect(find.text('No practice sets yet'), findsOneWidget);
    expect(find.text('Start practice'), findsNothing);
  });

  testWidgets(
    'an unanswered question is labelled Not answered, not Incorrect',
    (tester) async {
      await pumpPractice(tester, PracticeServer());
      await start(tester);
      await pick(
        tester,
        'Water vapour',
      ); // question 1 answered; 2 and 3 left blank
      await tapVisible(tester, find.text('Review answers').first);
      await tapVisible(tester, find.text('Submit answers'));
      await confirm(tester);
      expect(find.text('Not answered · 2'), findsOneWidget);
      expect(find.text('Incorrect · 0'), findsOneWidget);
      // Each blank question's own badge agrees with the summary.
      expect(find.text('Not answered'), findsNWidgets(2));
      expect(find.text('Incorrect'), findsNothing);
    },
  );

  testWidgets(
    'a chapter without questions is a calm empty state, not an error',
    (tester) async {
      await pumpPractice(tester, PracticeServer()..hasQuestions = false);
      await tapVisible(tester, find.text('Start practice'));
      expect(
        find.text('No practice questions for this chapter yet.'),
        findsOneWidget,
      );
      expect(find.text('No practice sets yet'), findsWidgets);
      expect(find.text('Couldn’t load'), findsNothing);
      expect(find.text('Try again'), findsNothing);
    },
  );
}
