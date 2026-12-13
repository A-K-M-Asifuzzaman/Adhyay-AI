import 'dart:async';
import 'dart:convert' show jsonEncode, utf8;
import 'dart:typed_data';

import 'package:adhyay/app/theme/theme.dart';
import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/cited_sources.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/content/models.dart';
import 'package:adhyay/core/settings/settings.dart';
import 'package:adhyay/features/tutor/application/teacher_controller.dart';
import 'package:adhyay/features/tutor/data/tutor_repository.dart';
import 'package:adhyay/features/tutor/presentation/teacher_screen.dart';
import 'package:adhyay/l10n/generated/app_localizations.dart';
import 'package:adhyay/shared/widgets/notices.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/backend_contract_test.dart'
    show book, chapter, dio, frames, json, scope;

const _secretHint = 'SECRET_GUIDE_ME_EXCERPT';
const _secretTest = 'SECRET_TEST_ME_EXCERPT';
const _revealed = 'Evaporation changes liquid water into water vapour.';

/// A real NCTB-like book: not a demonstration, with a credited external source.
final _nctb = Book(
  id: 'nctb-science-6',
  title: 'Science',
  editionId: 'nctb-2026',
  editionYear: 2026,
  grades: const [6],
  provenanceStatus: 'official',
  rightsStatus: 'licensed',
  medium: 'english',
  track: 'general_secondary',
  revisionId: 'nctb-science-6-r1',
);

Map<String, Object?> _envelope(Object? data, {String id = 'req'}) => {
  'status': 'live',
  'request_id': id,
  'contract_version': '1.0.0-draft.1',
  'data': data,
};

Map<String, Object?> _error(String code) => {
  'status': 'error',
  'request_id': 'req-error',
  'contract_version': '1.0.0-draft.1',
  'error': {'code': code, 'message': 'x', 'retryable': false},
};

Map<String, Object?> _citation(Book b, String quote) => {
  'id': 'cit-1',
  'source_page_id': 'page-1',
  'book_id': b.id,
  'edition_id': b.editionId,
  'revision_id': b.revisionId,
  'span_start': 0,
  'span_end': quote.length,
  'quote': quote,
  'verification_status': 'verified_excerpt',
  'pdf_page_index': 1,
  'printed_page_label': '8',
  if (b.isDemonstration)
    'source_kind': 'synthetic_fixture'
  else ...{
    'source_kind': 'official_pdf',
    'attribution': 'National Curriculum and Textbook Board',
  },
};

Map<String, Object?> _answer(
  Book b,
  String quote, {
  Map<String, Object?>? study,
  String? provider,
}) => {
  'answer_status': 'grounded',
  'text': quote,
  'claims': [
    {
      'text': quote,
      'citation_ids': ['cit-1'],
      'support_status': 'excerpt_only',
    },
  ],
  'citations': [_citation(b, quote)],
  'limitations': <String>[],
  'study': ?study,
  if (provider != null) 'usage': {'provider': provider},
};

Map<String, Object?> _study(
  String mode,
  String reveal,
  List<(String, String, String?)> items,
) => {
  'mode': mode,
  'reveal': reveal,
  'items': [
    for (final (kind, text, template) in items)
      {
        'kind': kind,
        'text': text,
        'citation_ids': ['cit-1'],
        'template': ?template,
      },
  ],
};

/// The R-03 endpoints over the contract's wire shapes. Answers follow the server rules in
/// services/api/modes.py: Guide Me withholds until "show the answer", Test Me until a reply.
class _Backend {
  _Backend({Book? book}) : book = book ?? scope.book;

  final Book book;
  final requests = <RequestOptions>[];
  String streamStatus = 'live';
  Completer<void>? turnGate;
  bool turnCancelled = false;
  bool failRestoreOnce = false;
  Completer<void>? sessionGate;
  Completer<void>? restoreGate;

  /// Holds, or refuses (403), reads of a turn's event log (set once it is answered).
  Completer<void>? recheckGate;
  bool recheckRefused = false;

  /// The book open in the app, when it is not the conversation's book.
  Book? outlineBook;

  /// Turn POSTs fail with no response (the learner is offline).
  bool turnOffline = false;

  /// The mode the server reports applying, when its wording switched it.
  String? appliedMode;

  /// When set, a turn's stream sends its text as a `delta` and completes once released.
  Completer<void>? deltaHold;

  /// Session creates by Idempotency-Key, as the server's `requests.replay` keeps them.
  final _sessionKeys = <String, ({String body, String id})>{};

  /// `Usage.provider` of the stored (restored) answers; null omits `usage`.
  String? storedProvider;

  /// Stored turns before the two Guide Me turns of the restored conversation.
  List<Map<String, Object?>> earlierTurns = const [];
  List<Map<String, Object?>> modes = [
    for (final id in tutorModeIds) {'id': id, 'available': id != 'deep_dive'},
    {'id': 'guided_lesson', 'available': false},
    {'id': 'hint', 'available': true}, // a legacy id must never be offered
  ];

  String title = 'Changes of state';
  bool deleted = false;
  Map<String, Object?>? feedback;
  int _turns = 0;
  int _sessions = 0;
  final _answers = <String, Map<String, Object?>>{};

  ApiClient get client => ApiClient(dio(handle));

  List<Map<String, Object?>> bodies(String method, String path) => [
    for (final o in requests)
      if (o.method == method && o.uri.path == path)
        Map<String, Object?>.from(o.data as Map),
  ];

  RequestOptions last(String method, String path) =>
      requests.lastWhere((o) => o.method == method && o.uri.path == path);

  Map<String, Object?> _summary() => {
    'id': 'sess-1',
    'title': title,
    'mode': 'guide_me',
    'book_id': book.id,
    'revision_id': book.revisionId,
    'chapter_ids': [chapter.id],
    'grade': 6,
    'medium': 'english',
    'created_at': '2026-12-11T10:00:00+00:00',
    'updated_at': '2026-12-11T10:05:00+00:00',
    'turn_count': 2,
    'available': true,
  };

  Future<ResponseBody> handle(RequestOptions o) async {
    requests.add(o);
    final path = o.uri.path;
    final body = o.data is Map
        ? Map<String, Object?>.from(o.data as Map)
        : null;
    switch ((o.method, path)) {
      case ('GET', '/v1/capabilities'):
        return json(_envelope({'tutor_modes': modes}));
      case ('POST', '/v1/tutor/sessions'):
        await sessionGate?.future;
        final key = o.headers['Idempotency-Key'] as String;
        final sent = jsonEncode(body);
        if (_sessionKeys[key] case final seen?) {
          // Same key: the same body replays, any other body is a conflict.
          return seen.body == sent
              ? json(_envelope({'id': seen.id}), 201)
              : json(_error('conflict'), 409);
        }
        final id = 'sess-${++_sessions}';
        _sessionKeys[key] = (body: sent, id: id);
        return json(_envelope({'id': id}), 201);
      case ('GET', '/v1/tutor/sessions'):
        if (o.uri.queryParameters['cursor'] == '20') {
          return json(
            _envelope({
              'items': [
                {
                  ..._summary(),
                  'id': 'sess-old',
                  'title': 'Revoked book chat',
                  'available': false,
                },
              ],
              'next_cursor': null,
            }),
          );
        }
        return json(
          _envelope({
            'items': [if (!deleted) _summary()],
            'next_cursor': '20',
          }),
        );
      case ('GET', '/v1/tutor/sessions/sess-1'):
        await restoreGate?.future;
        if (failRestoreOnce) {
          failRestoreOnce = false;
          return json(_error('dependency_unavailable'), 503);
        }
        return json(
          _envelope({
            ..._summary(),
            'scope': {
              ...scope.toJson(),
              'edition_id': book.editionId,
              'book_id': book.id,
              'revision_id': book.revisionId,
            },
          }),
        );
      case ('GET', '/v1/tutor/sessions/sess-1/turns'):
        return json(
          _envelope({
            'items': [
              ...earlierTurns,
              {
                'id': 'turn-r1',
                'question': 'What is evaporation?',
                'language': 'en',
                'mode': 'guide_me',
                'follow_up_to': null,
                'created_at': '2026-12-11T10:01:00+00:00',
                'answer': _answer(
                  book,
                  _secretHint,
                  study: _study('guide_me', 'on_request', [
                    ('hint', 'Hint: the answer is on page 8.', 'hint_page'),
                  ]),
                  provider: storedProvider,
                ),
              },
              {
                'id': 'turn-r2',
                'question': 'Show me the answer',
                'language': 'en',
                'mode': 'guide_me',
                'follow_up_to': 'turn-r1',
                'created_at': '2026-12-11T10:02:00+00:00',
                'answer': _answer(
                  book,
                  _revealed,
                  study: _study('guide_me', 'immediate', [
                    ('support', _revealed, null),
                  ]),
                  provider: storedProvider,
                ),
                'feedback': feedback,
              },
            ],
            'next_cursor': null,
          }),
        );
      case ('PATCH', '/v1/tutor/sessions/sess-1'):
        title = body!['title']! as String;
        return json(_envelope(_summary()));
      case ('DELETE', '/v1/tutor/sessions/sess-1'):
        deleted = true;
        return json(_envelope({'id': 'sess-1', 'deleted': true}));
      case ('POST', '/v1/tutor/sessions/sess-1/cancel'):
        return json(_envelope({'state': 'cancelled'}));
      case ('POST', '/v1/feedback'):
        feedback = {
          'id': 'fb-1',
          'accepted': true,
          'turn_id': body!['turn_id'],
          'rating': body['rating'],
          'comment': body['comment'],
          'updated_at': '2026-12-11T10:07:00+00:00',
        };
        return json(_envelope(feedback), 201);
      case ('DELETE', '/v1/feedback/fb-1'):
        feedback = null;
        return json(_envelope({'id': 'fb-1', 'deleted': true}));
    }
    if (o.method == 'POST' && path.endsWith('/turns')) {
      await turnGate?.future;
      if (turnCancelled) return json(_error('cancelled'), 409);
      if (turnOffline) {
        throw DioException(
          requestOptions: o,
          type: DioExceptionType.connectionError,
        );
      }
      final question = body!['question']! as String;
      final mode = body['mode']! as String;
      final followUp = body['follow_up_to'] != null;
      final id = 'turn-${++_turns}';
      _answers[id] = switch (mode) {
        'guide_me' when question == 'Show me the answer' => _answer(
          book,
          _revealed,
          study: _study('guide_me', 'immediate', [
            ('hint', 'Hint: the answer is on page 8.', 'hint_page'),
            ('support', _revealed, null),
          ]),
        ),
        'guide_me' => _answer(
          book,
          _secretHint,
          study: _study('guide_me', 'on_request', [
            ('hint', 'Hint: the answer is on page 8.', 'hint_page'),
          ]),
        ),
        'test_me' when followUp => _answer(
          book,
          _revealed,
          study: _study('test_me', 'immediate', [
            ('feedback', 'Correct. The book says “Evaporation”.', 'correct'),
            ('support', _revealed, null),
          ]),
        ),
        'test_me' => _answer(
          book,
          _secretTest,
          study: _study('test_me', 'after_attempt', [
            ('question', 'Fill in the blank: ____ makes vapour.', 'question'),
          ]),
        ),
        _ => _answer(book, _revealed),
      };
      return json(
        _envelope({
          'id': id,
          'session_id': path.split('/')[4],
          'state': 'completed',
          'events_path': '/v1/tutor/turns/$id/events',
          'mode': appliedMode ?? mode,
        }, id: 'req-$id'),
        202,
      );
    }
    if (o.method == 'GET' && path.startsWith('/v1/tutor/turns/')) {
      final id = path.split('/')[4];
      // Set by a test only once the answer is on screen: every read is then a re-check.
      await recheckGate?.future;
      if (recheckRefused) return json(_error('forbidden'), 403);
      Map<String, Object?> event(int n, String name, Object? data) => {
        'status': streamStatus,
        'contract_version': '1.0.0-draft.1',
        'request_id': 'req-$id',
        'sequence': n,
        'turn_id': id,
        'event': name,
        'data': data,
      };
      if (deltaHold case final hold?) {
        // The server streams the answer text (the excerpt) before it completes.
        Stream<Uint8List> body() async* {
          yield utf8.encode(
            frames([
              event(1, 'start', {'turn_id': id}),
              event(2, 'delta', {'text': _answers[id]!['text']}),
            ]),
          );
          await hold.future;
          yield utf8.encode(frames([event(3, 'complete', _answers[id])]));
        }

        return ResponseBody(body(), 200);
      }
      return ResponseBody.fromString(
        frames([
          event(1, 'start', {'turn_id': id}),
          event(2, 'complete', _answers[id]),
        ]),
        200,
      );
    }
    return json(_error('not_found'), 404);
  }
}

Future<ProviderContainer> _pump(WidgetTester tester, _Backend backend) async {
  tester.view
    ..physicalSize = const Size(430 * 3, 932 * 3)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'settings.locale': 'en'});
  final prefs = await SharedPreferences.getInstance();
  final BookOutline outline = (
    book: backend.outlineBook ?? backend.book,
    chapters: [(chapter, const <Section>[])],
  );
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      usesApiProvider.overrideWithValue(true),
      sessionOwnerProvider.overrideWithValue('learner-1'),
      tutorRepositoryProvider.overrideWithValue(
        ApiTutorRepository(backend.client),
      ),
      currentOutlineProvider.overrideWithValue(AsyncData(outline)),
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
        home: const TeacherScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _ask(WidgetTester tester, String question) async {
  await tester.enterText(find.byType(TextField).last, question);
  await tester.pump();
  await _tap(tester, find.byTooltip('Send question'));
}

void main() {
  group('ApiTutorRepository over the R-03 wire shapes', () {
    test('capabilities: only available, known modes are offered', () async {
      final backend = _Backend();
      final container = ProviderContainer(
        overrides: [
          usesApiProvider.overrideWithValue(true),
          sessionOwnerProvider.overrideWithValue('learner-1'),
          tutorRepositoryProvider.overrideWithValue(
            ApiTutorRepository(backend.client),
          ),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(tutorCapabilitiesProvider, (_, _) {});
      addTearDown(sub.close);
      final modes = await container.read(tutorCapabilitiesProvider.future);
      expect(modes.map((m) => m.id), [
        for (final id in tutorModeIds)
          if (id != 'deep_dive') id,
      ]);
    });

    test('the turn request outwaits the server turn budget (D-03)', () async {
      final backend = _Backend();
      await ApiTutorRepository(backend.client)
          .ask(TutorAttempt(question: 'What is evaporation?', scope: scope))
          .toList();
      final turn = backend.requests.singleWhere(
        (o) =>
            o.method == 'POST' &&
            o.uri.path == '/v1/tutor/sessions/sess-1/turns',
      );
      // Default 25 s: longer than the server's default 15 s budget plus up to 6 s of
      // admission queueing; other requests keep the client's base timeout.
      expect(turn.receiveTimeout, const Duration(seconds: 25));
      expect(turnReceiveTimeout, const Duration(seconds: 25));
      final session = backend.requests.singleWhere(
        (o) => o.method == 'POST' && o.uri.path == '/v1/tutor/sessions',
      );
      expect(session.receiveTimeout, isNot(const Duration(seconds: 25)));
    });

    test(
      'session and turn carry the mode; the applied mode is read back',
      () async {
        final backend = _Backend();
        final repo = ApiTutorRepository(backend.client);
        final attempt = TutorAttempt(
          question: 'What is evaporation?',
          scope: scope,
          mode: 'test_me',
        );
        await repo.ask(attempt).toList();
        expect(
          backend.bodies('POST', '/v1/tutor/sessions').single['mode'],
          'test_me',
        );
        expect(
          backend.bodies('POST', '/v1/tutor/sessions/sess-1/turns').single,
          containsPair('mode', 'test_me'),
        );
        expect(attempt.appliedMode, 'test_me');

        // Explain is sent explicitly: the reused session was opened in test_me.
        await repo.ask(TutorAttempt(question: 'Why?', scope: scope)).toList();
        expect(
          backend.bodies('POST', '/v1/tutor/sessions/sess-1/turns').last,
          containsPair('mode', 'explain'),
        );
        expect(backend.bodies('POST', '/v1/tutor/sessions'), hasLength(1));

        // A new conversation opens a new session for the same scope.
        await repo
            .ask(
              TutorAttempt(
                question: 'Again',
                scope: scope,
                newConversation: true,
              ),
            )
            .toList();
        expect(backend.bodies('POST', '/v1/tutor/sessions'), hasLength(2));
        expect(
          backend.bodies('POST', '/v1/tutor/sessions/sess-2/turns'),
          hasLength(1),
        );
      },
    );

    test('a turn cancelled on the server fails with code cancelled', () async {
      final backend = _Backend()..turnCancelled = true;
      final repo = ApiTutorRepository(backend.client);
      await expectLater(
        repo.ask(TutorAttempt(question: 'q', scope: scope)),
        emitsError(
          isA<ApiException>()
              .having((e) => e.code, 'code', ApiErrorCode.serverCancelled)
              .having((e) => e.statusCode, 'status', 409),
        ),
      );
    });

    test('cancel posts the turn key; errors are best effort (null)', () async {
      final backend = _Backend();
      final repo = ApiTutorRepository(backend.client);
      expect(await repo.cancelTurn('sess-1', 'turn-abcdefgh'), 'cancelled');
      expect(backend.bodies('POST', '/v1/tutor/sessions/sess-1/cancel'), [
        {'idempotency_key': 'turn-abcdefgh'},
      ]);
      expect(await repo.cancelTurn('sess-x', 'turn-abcdefgh'), isNull);
    });

    test('history: list, detail, turns, rename and delete', () async {
      final backend = _Backend();
      final repo = ApiTutorRepository(backend.client);
      final first = await repo.listSessions(limit: 20);
      expect(backend.last('GET', '/v1/tutor/sessions').uri.queryParameters, {
        'limit': '20',
      });
      expect(first.items.single.title, 'Changes of state');
      expect(first.nextCursor, '20');
      final next = await repo.listSessions(cursor: first.nextCursor);
      expect(backend.last('GET', '/v1/tutor/sessions').uri.queryParameters, {
        'limit': '20',
        'cursor': '20',
      });
      expect(next.items.single.available, isFalse);

      final detail = await repo.getSession('sess-1');
      expect(detail.scope.chapterIds, [chapter.id]);
      final turns = await repo.listTurns('sess-1');
      expect(turns.items.map((t) => t.id), ['turn-r1', 'turn-r2']);
      expect(turns.items.first.answer.hidesAnswer, isTrue);

      final renamed = await repo.renameSession('sess-1', '  Water  ');
      expect(backend.bodies('PATCH', '/v1/tutor/sessions/sess-1'), [
        {'title': 'Water'},
      ]);
      expect(renamed.title, 'Water');
      await repo.deleteSession('sess-1');
      expect(backend.deleted, isTrue);
    });

    test('turns with erased text still parse', () {
      final record = TutorTurnRecord.fromJson({
        'id': 't',
        'question': null,
        'language': null,
        'mode': null,
        'follow_up_to': null,
        'created_at': '2026-12-11T10:01:00+00:00',
        'answer': _answer(book, _revealed),
      });
      expect(record.question, isEmpty);
      expect(record.mode, 'explain');
    });

    test(
      'feedback upserts with a fresh key per request and deletes by id',
      () async {
        final backend = _Backend();
        final repo = ApiTutorRepository(backend.client);
        await repo.submitFeedback(turnId: 'turn-1', rating: 'helpful');
        final saved = await repo.submitFeedback(
          turnId: 'turn-1',
          rating: 'incorrect_citation',
          comment: '  wrong page  ',
        );
        expect(backend.bodies('POST', '/v1/feedback'), [
          {'turn_id': 'turn-1', 'rating': 'helpful'},
          {
            'turn_id': 'turn-1',
            'rating': 'incorrect_citation',
            'comment': 'wrong page',
          },
        ]);
        final keys = {
          for (final o in backend.requests)
            if (o.uri.path == '/v1/feedback') o.headers['Idempotency-Key'],
        };
        expect(keys, hasLength(2), reason: 'a reused key would be a 409');
        expect(saved.rating, 'incorrect_citation');
        await repo.deleteFeedback(saved.id);
        expect(backend.feedback, isNull);
      },
    );
  });

  group('AI Teacher screen', () {
    testWidgets('the selector offers server modes and the send uses one', (
      tester,
    ) async {
      final backend = _Backend();
      await _pump(tester, backend);
      expect(find.text('Learning mode'), findsOneWidget);
      for (final label in ['Explain', 'Guide me', 'Test me', 'Summarize']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('Deep dive'), findsNothing, reason: 'unavailable');

      await _tap(tester, find.text('Summarize'));
      await _ask(tester, 'What is evaporation?');
      expect(
        backend.bodies('POST', '/v1/tutor/sessions/sess-1/turns').single,
        containsPair('mode', 'summarize'),
      );
    });

    testWidgets(
      'Guide Me withholds excerpts and citations until the learner asks',
      (tester) async {
        final backend = _Backend();
        final container = await _pump(tester, backend);
        await _tap(tester, find.text('Guide me'));
        await _ask(tester, 'What is evaporation?');

        expect(find.text('Hint: the answer is on page 8.'), findsOneWidget);
        expect(find.textContaining(_secretHint), findsNothing);
        expect(find.byType(EvidencePlate), findsNothing);
        expect(container.read(citedSourcesProvider), isEmpty);
        expect(
          find.text(
            "The book's answer stays hidden until you ask for it or reply.",
          ),
          findsOneWidget,
        );

        await _tap(tester, find.byKey(const ValueKey('tutor-another-hint')));
        expect(backend.bodies('POST', '/v1/tutor/sessions/sess-1/turns').last, {
          'question': 'Another hint',
          'language': 'en',
          'allow_broader_scope': false,
          'mode': 'guide_me',
          'follow_up_to': 'turn-1',
        });

        await _tap(tester, find.byKey(const ValueKey('tutor-show-answer')));
        final reveal = backend
            .bodies('POST', '/v1/tutor/sessions/sess-1/turns')
            .last;
        expect(reveal['question'], 'Show me the answer');
        expect(reveal['follow_up_to'], 'turn-2');
        expect(find.text(_revealed), findsWidgets);
        expect(find.byType(EvidencePlate), findsWidgets);
        expect(container.read(citedSourcesProvider), isNotEmpty);
        expect(find.textContaining(_secretHint), findsNothing);
      },
    );

    testWidgets('Test Me hides the answer until the learner replies', (
      tester,
    ) async {
      final backend = _Backend();
      final container = await _pump(tester, backend);
      await _tap(tester, find.text('Test me'));
      await _ask(tester, 'Test me on evaporation');
      expect(
        find.text('Fill in the blank: ____ makes vapour.'),
        findsOneWidget,
      );
      expect(find.textContaining(_secretTest), findsNothing);
      expect(container.read(citedSourcesProvider), isEmpty);

      // The selected mode changes, but a reply stays in the question's mode.
      await _tap(tester, find.text('Explain'));
      await _ask(tester, 'Evaporation');
      final reply = backend
          .bodies('POST', '/v1/tutor/sessions/sess-1/turns')
          .last;
      expect(reply['mode'], 'test_me');
      expect(reply['follow_up_to'], 'turn-1');
      expect(
        find.text('Correct. The book says “Evaporation”.'),
        findsOneWidget,
      );
      expect(container.read(citedSourcesProvider), isNotEmpty);
    });

    testWidgets('feedback: rate, change and remove', (tester) async {
      final backend = _Backend();
      await _pump(tester, backend);
      await _ask(tester, 'What is evaporation?');

      await _tap(tester, find.byKey(const ValueKey('tutor-feedback-helpful')));
      expect(backend.feedback?['rating'], 'helpful');
      await _tap(
        tester,
        find.byKey(const ValueKey('tutor-feedback-unhelpful')),
      );
      expect(backend.bodies('POST', '/v1/feedback').last, {
        'turn_id': 'turn-1',
        'rating': 'unhelpful',
      });
      expect(find.text('Not helpful'), findsOneWidget);

      // Detailed sheet: another rating with a comment.
      await _tap(tester, find.byKey(const ValueKey('tutor-feedback-more')));
      await _tap(tester, find.byKey(const ValueKey('tutor-rating-too_simple')));
      await tester.enterText(
        find.byKey(const ValueKey('tutor-feedback-comment')),
        'Easy',
      );
      await _tap(tester, find.byKey(const ValueKey('tutor-feedback-save')));
      expect(backend.bodies('POST', '/v1/feedback').last, {
        'turn_id': 'turn-1',
        'rating': 'too_simple',
        'comment': 'Easy',
      });

      // Tapping the saved (negative) rating again removes it.
      await _tap(
        tester,
        find.byKey(const ValueKey('tutor-feedback-unhelpful')),
      );
      expect(backend.last('DELETE', '/v1/feedback/fb-1'), isNotNull);
      expect(backend.feedback, isNull);
      expect(find.text('Feedback'), findsOneWidget);
    });

    testWidgets('history: list, page, restore, rename and delete', (
      tester,
    ) async {
      final backend = _Backend();
      final container = await _pump(tester, backend);
      await _tap(tester, find.byKey(const ValueKey('teacher-history-btn')));
      expect(find.text('Changes of state'), findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('tutor-history-more')));
      expect(find.text('Revoked book chat'), findsOneWidget);
      expect(find.text('This book is no longer available'), findsOneWidget);

      await _tap(tester, find.text('Changes of state'));
      expect(container.read(teacherProvider).activeSessionId, 'sess-1');
      expect(find.text('What is evaporation?'), findsOneWidget);
      expect(find.text('Hint: the answer is on page 8.'), findsOneWidget);
      expect(find.textContaining(_secretHint), findsNothing);
      expect(find.text(_revealed), findsWidgets);
      expect(container.read(citedSourcesProvider), isNotEmpty);

      // The restored conversation continues: a follow-up goes to its session.
      await _tap(tester, find.text('Ask a follow-up'));
      await _ask(tester, 'Why?');
      expect(
        backend.bodies('POST', '/v1/tutor/sessions/sess-1/turns').single,
        containsPair('follow_up_to', 'turn-r2'),
      );

      await _tap(tester, find.byKey(const ValueKey('teacher-history-btn')));
      await _tap(
        tester,
        find.byKey(const ValueKey('tutor-history-menu-sess-1')),
      );
      await _tap(tester, find.text('Rename'));
      await tester.enterText(
        find.byKey(const ValueKey('tutor-rename-field')),
        'Water revision',
      );
      await _tap(tester, find.byKey(const ValueKey('tutor-rename-save')));
      expect(backend.bodies('PATCH', '/v1/tutor/sessions/sess-1'), [
        {'title': 'Water revision'},
      ]);
      expect(find.text('Water revision'), findsOneWidget);
      expect(
        container.read(teacherProvider).activeSessionTitle,
        'Water revision',
      );

      await _tap(
        tester,
        find.byKey(const ValueKey('tutor-history-menu-sess-1')),
      );
      await _tap(tester, find.text('Delete'));
      expect(find.text('Delete this conversation?'), findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('tutor-delete-confirm')));
      expect(backend.deleted, isTrue);
      expect(find.text('Water revision'), findsNothing);
      expect(container.read(teacherProvider).activeSessionId, isNull);
      expect(container.read(teacherProvider).turn, isA<TurnIdle>());
    });

    testWidgets('a failed restore shows an error and Try again recovers', (
      tester,
    ) async {
      final backend = _Backend()..failRestoreOnce = true;
      final container = await _pump(tester, backend);
      unawaited(
        container.read(teacherProvider.notifier).restoreSession('sess-1'),
      );
      await tester.pumpAndSettle();
      expect(find.text("Couldn't open this conversation"), findsOneWidget);
      await _tap(tester, find.text('Try again'));
      expect(find.text("Couldn't open this conversation"), findsNothing);
      expect(find.text(_revealed), findsWidgets);
    });

    testWidgets('Stop cancels the running turn on the server by its key', (
      tester,
    ) async {
      final backend = _Backend()..turnGate = Completer<void>();
      await _pump(tester, backend);
      await tester.enterText(find.byType(TextField).last, 'Why does ice melt?');
      await tester.pump();
      await tester.tap(find.byTooltip('Send question'));
      await tester.pump(const Duration(milliseconds: 50));

      await _tap(tester, find.text('Stop'));
      final turn = backend.last('POST', '/v1/tutor/sessions/sess-1/turns');
      expect(backend.bodies('POST', '/v1/tutor/sessions/sess-1/cancel'), [
        {'idempotency_key': turn.headers['Idempotency-Key']},
      ]);
      expect(
        find.text(
          'Stopped. The server cancelled your question and saved nothing; '
          'Try again asks it again.',
        ),
        findsOneWidget,
      );
      backend
        ..turnGate!.complete()
        ..turnGate = null;
      await tester.pumpAndSettle();
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets(
      'a mock stream over a real book is the book’s own words, not a demo answer',
      (tester) async {
        final backend = _Backend(book: _nctb)..streamStatus = 'mock';
        await _pump(tester, backend);
        await _ask(tester, 'What is evaporation?');
        expect(
          find.textContaining(_revealed, findRichText: true),
          findsWidgets,
        );
        expect(find.byType(AnswerKindNote), findsOneWidget);
        expect(find.text("The textbook's own words"), findsOneWidget);
        expect(find.byType(DemoBadge), findsNothing);
        expect(
          find.text('Prepared demonstration answer, not generated live'),
          findsNothing,
        );
      },
    );

    testWidgets(
      'a mock stream over a demonstration book keeps the demo badge',
      (tester) async {
        final backend = _Backend()..streamStatus = 'mock';
        expect(backend.book.isDemonstration, isTrue);
        await _pump(tester, backend);
        await _ask(tester, 'What is evaporation?');
        expect(find.byType(DemoBadge), findsOneWidget);
        expect(
          find.text('Prepared demonstration answer, not generated live'),
          findsOneWidget,
        );
        expect(find.byType(AnswerKindNote), findsNothing);
      },
    );
  });

  group('review fixes', () {
    test(
      'fix 1: an interrupted session create is retried with its first mode',
      () async {
        final backend = _Backend()..sessionGate = Completer<void>();
        final repo = ApiTutorRepository(backend.client);
        final stopped = repo
            .ask(TutorAttempt(question: 'First', scope: scope))
            .listen((_) {}, onError: (Object _) {});
        await pumpEventQueue();
        // Stop while the create is in flight; the server still commits it.
        await stopped.cancel();
        backend.sessionGate!.complete();
        backend.sessionGate = null;
        await pumpEventQueue();

        final events = await repo
            .ask(TutorAttempt(question: 'Next', scope: scope, mode: 'guide_me'))
            .toList();
        expect(events.last, isA<TutorCompleted>(), reason: 'no 409');
        final creates = [
          for (final o in backend.requests)
            if (o.method == 'POST' && o.uri.path == '/v1/tutor/sessions') o,
        ];
        expect(creates, hasLength(2));
        expect(
          creates.map((o) => o.headers['Idempotency-Key']).toSet(),
          hasLength(1),
        );
        expect(
          backend.bodies('POST', '/v1/tutor/sessions').map((b) => b['mode']),
          ['explain', 'explain'],
        );
        expect(
          backend.bodies('POST', '/v1/tutor/sessions/sess-1/turns').single,
          containsPair('mode', 'guide_me'),
        );
      },
    );

    test('an unknown reveal value withholds (fails closed)', () {
      final study = TutorStudy.fromJson({
        'mode': 'guide_me',
        'reveal': 'later',
        'items': const <Object?>[],
      });
      expect(study.isWithheld, isTrue);
    });

    testWidgets(
      'fix 2: a question typed under Guide Me hints is a new question',
      (tester) async {
        final backend = _Backend();
        final container = await _pump(tester, backend);
        await _tap(tester, find.text('Guide me'));
        await _ask(tester, 'What is evaporation?');
        expect(find.text('Ask a follow-up'), findsNothing);

        await _ask(tester, 'What is condensation?');
        final sent = backend
            .bodies('POST', '/v1/tutor/sessions/sess-1/turns')
            .last;
        expect(sent['question'], 'What is condensation?');
        expect(sent.containsKey('follow_up_to'), isFalse);
        expect(container.read(teacherProvider).historyTurns, isEmpty);
        expect(find.textContaining(_secretHint), findsNothing);
      },
    );

    Future<ProviderContainer> threadOfTwo(
      WidgetTester tester,
      _Backend backend,
    ) async {
      final container = await _pump(tester, backend);
      await _ask(tester, 'What is evaporation?');
      await _tap(tester, find.text('Ask a follow-up'));
      await _ask(tester, 'Why?');
      expect(container.read(teacherProvider).historyTurns, hasLength(1));
      return container;
    }

    Finder quotes() => find.textContaining(_revealed, findRichText: true);

    testWidgets('fix 3: a refused book takes the earlier turns down too', (
      tester,
    ) async {
      final backend = _Backend();
      final container = await threadOfTwo(tester, backend);
      expect(quotes(), findsWidgets);
      container
          .read(refusedRevisionsProvider.notifier)
          .add(backend.book.revisionId!);
      await tester.pumpAndSettle();
      expect(container.read(teacherProvider).historyTurns, isEmpty);
      expect(quotes(), findsNothing);
    });

    testWidgets('fix 3: a failed re-check takes the earlier turns down too', (
      tester,
    ) async {
      final backend = _Backend();
      final container = await threadOfTwo(tester, backend);
      backend.recheckRefused = true;
      unawaited(container.read(teacherProvider.notifier).reverify());
      await tester.pumpAndSettle();
      expect(container.read(teacherProvider).historyTurns, isEmpty);
      expect(quotes(), findsNothing);
    });

    testWidgets('fix 3: earlier turns are hidden while access is checked', (
      tester,
    ) async {
      final backend = _Backend(book: _nctb);
      final container = await threadOfTwo(tester, backend);
      expect(find.text('What is evaporation?'), findsOneWidget);
      backend.recheckGate = Completer<void>();
      unawaited(container.read(teacherProvider.notifier).reverify());
      await tester.pump();
      expect(container.read(teacherProvider).checkingAnswer, isTrue);
      expect(find.text('What is evaporation?'), findsNothing);
      expect(quotes(), findsNothing);
      backend.recheckGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('What is evaporation?'), findsOneWidget);
    });

    testWidgets(
      'fix 4: New conversation during a restore ends it; Send waits for it',
      (tester) async {
        final backend = _Backend()..restoreGate = Completer<void>();
        final container = await _pump(tester, backend);
        final teacher = container.read(teacherProvider.notifier);
        unawaited(teacher.restoreSession('sess-1'));
        await tester.pump();
        expect(container.read(teacherProvider).restoringSession, isTrue);

        await tester.enterText(find.byType(TextField).last, 'Why?');
        await tester.pump();
        await tester.tap(find.byTooltip('Send question'), warnIfMissed: false);
        await tester.pump();
        expect(
          backend.bodies('POST', '/v1/tutor/sessions'),
          isEmpty,
          reason: 'the composer is disabled while restoring',
        );

        teacher.newConversation();
        await tester.pump();
        expect(container.read(teacherProvider).restoringSession, isFalse);
        backend.restoreGate!.complete();
        await tester.pumpAndSettle();
        final state = container.read(teacherProvider);
        expect(state.restoringSession, isFalse);
        expect(state.activeSessionId, isNull);
        expect(state.turn, isA<TurnIdle>());
        expect(state.historyTurns, isEmpty);
        expect(find.byType(LinearProgressIndicator), findsNothing);
      },
    );

    testWidgets('fix 4: a question sent during a restore is not overwritten', (
      tester,
    ) async {
      final backend = _Backend()..restoreGate = Completer<void>();
      final container = await _pump(tester, backend);
      final teacher = container.read(teacherProvider.notifier);
      unawaited(teacher.restoreSession('sess-1'));
      await tester.pump();
      teacher
        ..setDraft('What is condensation?')
        ..send(scope);
      await tester.pumpAndSettle();
      backend.restoreGate!.complete();
      await tester.pumpAndSettle();
      final state = container.read(teacherProvider);
      expect(state.restoringSession, isFalse);
      expect(
        state.turn,
        isA<TurnAnswered>().having(
          (t) => t.question,
          'question',
          'What is condensation?',
        ),
      );
      expect(state.historyTurns, isEmpty);
    });

    Map<String, Object?> earlierExplain(Book b) => {
      'id': 'turn-r0',
      'question': 'Name a change of state.',
      'language': 'en',
      'mode': 'explain',
      'follow_up_to': null,
      'created_at': '2026-12-11T10:00:30+00:00',
      'answer': _answer(b, _revealed, provider: 'deterministic_demo'),
    };

    Future<void> restore(WidgetTester tester, ProviderContainer c) async {
      unawaited(c.read(teacherProvider.notifier).restoreSession('sess-1'));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'fix 5: restored demo-book answers keep the demonstration label',
      (tester) async {
        final backend = _Backend()..storedProvider = 'deterministic_demo';
        backend.earlierTurns = [earlierExplain(backend.book)];
        final container = await _pump(tester, backend);
        await restore(tester, container);
        // The current answer and the earlier explain turn (the hidden hint has none).
        expect(find.byType(DemoBadge), findsNWidgets(2));
        expect(find.byType(AnswerKindNote), findsNothing);
      },
    );

    testWidgets(
      'fix 5: restored answers over a real book are labelled by kind',
      (tester) async {
        final backend = _Backend(book: _nctb)
          ..storedProvider = 'deterministic_demo';
        backend.earlierTurns = [earlierExplain(_nctb)];
        final container = await _pump(tester, backend);
        await restore(tester, container);
        expect(find.byType(DemoBadge), findsNothing);
        expect(find.byType(AnswerKindNote), findsNWidgets(2));
        expect(find.text("The textbook's own words"), findsNWidgets(2));
      },
    );

    testWidgets('fix 5: a restored live answer is not a demonstration', (
      tester,
    ) async {
      final backend = _Backend()..storedProvider = 'openai';
      final container = await _pump(tester, backend);
      await restore(tester, container);
      expect(find.byType(DemoBadge), findsNothing);
      expect(find.byType(AnswerKindNote), findsOneWidget);
    });

    Future<void> streamDraft(
      WidgetTester tester,
      String? mode, {
      String? applied,
    }) async {
      final backend = _Backend()
        ..deltaHold = Completer<void>()
        ..appliedMode = applied;
      await _pump(tester, backend);
      if (mode != null) await _tap(tester, find.text(mode));
      await tester.enterText(find.byType(TextField).last, 'Evaporation?');
      await tester.pump();
      await tester.tap(find.byTooltip('Send question'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      addTearDown(() => backend.deltaHold!.complete());
    }

    testWidgets('a streamed draft is shown in Explain (control)', (
      tester,
    ) async {
      await streamDraft(tester, null);
      expect(find.text('Draft answer, still being checked'), findsOneWidget);
    });

    testWidgets('Guide Me shows no streamed draft of the withheld excerpt', (
      tester,
    ) async {
      await streamDraft(tester, 'Guide me');
      expect(find.text('Stop'), findsOneWidget);
      expect(find.text('Draft answer, still being checked'), findsNothing);
      expect(find.textContaining(_secretHint), findsNothing);
    });

    testWidgets('a mode the server switched to (applied mode) shows no draft', (
      tester,
    ) async {
      await streamDraft(tester, null, applied: 'test_me');
      expect(find.text('Stop'), findsOneWidget);
      expect(find.text('Draft answer, still being checked'), findsNothing);
    });

    Future<ProviderContainer> failedFollowUp(
      WidgetTester tester,
      _Backend backend,
    ) async {
      final container = await threadOfTwo(tester, backend);
      backend.turnOffline = true;
      await _tap(tester, find.text('Ask a follow-up'));
      await _ask(tester, 'And then?');
      expect(container.read(teacherProvider).turn, isA<TurnFailed>());
      expect(container.read(teacherProvider).historyTurns, hasLength(2));
      return container;
    }

    testWidgets(
      'a failed follow-up does not keep external quotes past an access check',
      (tester) async {
        final backend = _Backend(book: _nctb);
        final container = await failedFollowUp(tester, backend);
        expect(quotes(), findsWidgets);
        // A resume (or the freshness interval) asks for an access check.
        container.read(catalogueEpochProvider.notifier).bump();
        await tester.pumpAndSettle();
        expect(container.read(teacherProvider).historyTurns, isEmpty);
        expect(quotes(), findsNothing);
      },
    );

    testWidgets('demonstration quotes in a failed thread stay', (tester) async {
      final backend = _Backend();
      final container = await failedFollowUp(tester, backend);
      unawaited(container.read(teacherProvider.notifier).reverify());
      await tester.pumpAndSettle();
      expect(container.read(teacherProvider).historyTurns, hasLength(2));
    });

    testWidgets('a read-only restored thread of external quotes comes down', (
      tester,
    ) async {
      // The conversation is about a real book; another book is open now.
      final backend = _Backend(book: _nctb)..outlineBook = scope.book;
      final container = await _pump(tester, backend);
      unawaited(
        container.read(teacherProvider.notifier).restoreSession('sess-1'),
      );
      await tester.pumpAndSettle();
      final restored = container.read(teacherProvider);
      expect(
        (restored.turn as TurnAnswered).attempt,
        isNull,
        reason: 'read-only',
      );
      expect(find.text(_revealed), findsWidgets);

      container.read(catalogueEpochProvider.notifier).bump();
      await tester.pumpAndSettle();
      final after = container.read(teacherProvider);
      expect(after.turn, isA<TurnIdle>());
      expect(after.historyTurns, isEmpty);
      expect(find.text(_revealed), findsNothing);
      expect(quotes(), findsNothing);
    });
  });
}
