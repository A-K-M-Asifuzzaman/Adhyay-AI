// Adapters against the Phase 0E contract, using the responses captured from the
// running backend (test/fixtures/phase0e, copied from
// contracts/http/examples and services/api/fixtures/water-demo-r1.pdf).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/content/models.dart';
import 'package:adhyay/core/content/pdf_page_renderer.dart';
import 'package:adhyay/core/content/text_spans.dart';
import 'package:adhyay/features/tutor/data/tutor_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'api_client_test.dart' show FakeAdapter;
import 'package:adhyay/core/content/scope.dart';

Map<String, Object?> raw(String name) =>
    jsonDecode(File('test/fixtures/phase0e/$name.json').readAsStringSync())
        as Map<String, Object?>;
Map<String, Object?> data(String name) => asJson(raw(name)['data']);
Map<String, Object?> firstItem(String name) =>
    asJson((data(name)['items']! as List).first);

final book = Book.fromJson(firstItem('books'));
final chapter = Chapter.fromJson(firstItem('chapters'));
final scope = TutorScope(book: book, chapter: chapter, grade: 6);
final pdf = File('test/fixtures/phase0e/water-demo-r1.pdf').readAsBytesSync();

List<Map<String, Object?>> events(String name) => [
  for (final e
      in jsonDecode(
            File('test/fixtures/phase0e/events-$name.json').readAsStringSync(),
          )
          as List)
    asJson(e),
];

String frames(Iterable<Map<String, Object?>> list) => [
  for (final e in list)
    'id: ${e['sequence']}\nevent: ${e['event']}\ndata: ${jsonEncode(e)}\n\n',
].join();

ResponseBody json(Object body, [int status = 200]) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

final unauthenticated = {
  'status': 'error',
  'request_id': 'rid',
  'contract_version': '1.0.0-draft.1',
  'error': {'code': 'unauthenticated', 'message': 'x', 'retryable': false},
};

/// An interceptor for one account, `a`, whose token source is [token].
AuthInterceptor authFor(
  Dio d,
  Future<String> Function({bool forceRefresh}) token,
) => AuthInterceptor(
  d,
  owner: 'a',
  currentOwner: () => 'a',
  token: ({bool forceRefresh = false}) async =>
      (uid: 'a', token: await token(forceRefresh: forceRefresh)),
);

Dio dio(Future<ResponseBody> Function(RequestOptions) handle) =>
    Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000'))
      ..httpClientAdapter = FakeAdapter(handle);

/// Records requests; serves sessions, turns and the event log of [scenario].
class Backend {
  Backend({this.scenario = 'grounded'});

  final String scenario;
  final requests = <RequestOptions>[];

  /// Called for GET event requests; return null to serve the normal log.
  FutureOr<ResponseBody?> Function(RequestOptions o, int call)? onEvents;
  int _eventCalls = 0;

  ApiClient get client => ApiClient(dio(handle));

  Future<ResponseBody> handle(RequestOptions o) async {
    requests.add(o);
    if (o.method == 'POST' && o.path.endsWith('/turns')) {
      return json(raw('turn-$scenario'), 202);
    }
    if (o.method == 'POST') return json(raw('session'), 201);
    final custom = await onEvents?.call(o, _eventCalls++);
    if (custom != null) return custom;
    final after = int.tryParse('${o.headers['Last-Event-ID'] ?? 0}') ?? 0;
    return ResponseBody.fromString(
      frames(events(scenario).where((e) => (e['sequence']! as int) > after)),
      200,
    );
  }

  List<String> get posts => [
    for (final o in requests)
      if (o.method == 'POST') '${o.path} ${o.headers['Idempotency-Key']}',
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the emulator placeholder key has the shape Firebase requires', () {
    expect(emulatorApiKey, matches(RegExp(r'^A[\w-]{38}$')));
  });

  group('authentication on every request', () {
    test(
      'Bearer goes on JSON, PDF and SSE requests to the API origin',
      () async {
        final seen = <String?>[];
        final d = dio((o) async {
          seen.add(o.headers['Authorization'] as String?);
          if (o.path.endsWith('.pdf')) return ResponseBody.fromBytes(pdf, 200);
          if (o.path.contains('/events')) {
            return ResponseBody.fromString(frames(events('grounded')), 200);
          }
          return json(raw('books'));
        });
        d.interceptors.add(
          authFor(d, ({bool forceRefresh = false}) async => 'tok'),
        );
        final api = ApiClient(d);
        await api.get('/v1/catalog/books', (x) => x);
        await api.getBytes('/v1/catalog/books/demo-water/source.pdf');
        await api.events('/v1/tutor/turns/t/events').toList();
        expect(seen, ['Bearer tok', 'Bearer tok', 'Bearer tok']);
      },
    );

    test('the token is never sent to another host', () async {
      final seen = <Object?>[];
      final d = dio((o) async {
        seen.add(o.headers['Authorization']);
        return json(raw('books'));
      });
      d.interceptors.add(
        authFor(d, ({bool forceRefresh = false}) async => 'tok'),
      );
      await ApiClient(d).get('https://elsewhere.example/x', (x) => x);
      expect(seen, [null]);
    });

    test(
      'signed out: the request fails as unauthenticated and is never sent',
      () async {
        var sent = 0;
        final d = dio((o) async {
          sent++;
          return json(raw('books'));
        });
        d.interceptors.add(
          AuthInterceptor(
            d,
            owner: null,
            currentOwner: () => null,
            token: ({bool forceRefresh = false}) async =>
                throw const ApiException(ApiErrorCode.unauthenticated),
          ),
        );
        await expectLater(
          ApiClient(d).get('/v1/catalog/books', (x) => x),
          throwsA(
            isA<ApiException>().having(
              (e) => e.code,
              'code',
              'unauthenticated',
            ),
          ),
        );
        expect(sent, 0);
      },
    );

    test(
      'an expired token is refreshed once and the request repeated',
      () async {
        final tokens = <Object?>[];
        var refreshes = 0;
        final d = dio((o) async {
          tokens.add(o.headers['Authorization']);
          return o.headers['Authorization'] == 'Bearer fresh'
              ? json(raw('books'))
              : json(unauthenticated, 401);
        });
        d.interceptors.add(
          authFor(d, ({bool forceRefresh = false}) async {
            if (!forceRefresh) return 'stale';
            refreshes++;
            return 'fresh';
          }),
        );
        final books = await ApiClient(d).get('/v1/catalog/books', (x) => x);
        expect(books.requestId, isNotEmpty);
        expect(tokens, ['Bearer stale', 'Bearer fresh']);
        expect(refreshes, 1);
      },
    );

    test('concurrent 401s share one refresh (no refresh storm)', () async {
      var refreshes = 0;
      final gate = Completer<void>();
      final d = dio((o) async {
        if (o.headers['Authorization'] == 'Bearer fresh') {
          return json(raw('books'));
        }
        return json(unauthenticated, 401);
      });
      d.interceptors.add(
        authFor(d, ({bool forceRefresh = false}) async {
          if (!forceRefresh) return 'stale';
          refreshes++;
          await gate.future;
          return 'fresh';
        }),
      );
      final api = ApiClient(d);
      final all = Future.wait([
        for (var i = 0; i < 5; i++) api.get('/v1/catalog/books', (x) => x),
      ]);
      await Future<void>.delayed(Duration.zero);
      gate.complete();
      expect(await all, hasLength(5));
      expect(refreshes, 1);
    });

    test(
      'a 401 that survives a refresh reaches the caller as unauthenticated',
      () async {
        final d = dio((o) async => json(unauthenticated, 401));
        d.interceptors.add(
          authFor(d, ({bool forceRefresh = false}) async => 'tok'),
        );
        await expectLater(
          ApiClient(d).get('/v1/catalog/books', (x) => x),
          throwsA(
            isA<ApiException>().having(
              (e) => e.code,
              'code',
              'unauthenticated',
            ),
          ),
        );
      },
    );

    test('Phase 0D 14: PDF and SSE errors keep the backend code', () async {
      final unavailable = ApiClient(
        dio(
          (o) async => json({
            ...unauthenticated,
            'error': {'code': 'dependency_unavailable', 'retryable': true},
          }, 503),
        ),
      );
      await expectLater(
        unavailable.getBytes('/v1/catalog/books/demo-water/source.pdf'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', 'dependency_unavailable')
              .having((e) => e.retryable, 'retryable', isTrue),
        ),
      );
      await expectLater(
        unavailable.events('/v1/tutor/turns/t/events').toList(),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            'dependency_unavailable',
          ),
        ),
      );
      final api = ApiClient(dio((o) async => json(unauthenticated, 401)));
      await expectLater(
        api.getBytes('/v1/catalog/books/demo-water/source.pdf'),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'unauthenticated'),
        ),
      );
      await expectLater(
        api.events('/v1/tutor/turns/t/events').toList(),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'unauthenticated'),
        ),
      );
    });
  });

  group('catalogue', () {
    const choice = CatalogueSelection(
      grade: 6,
      medium: 'english',
      subjectId: 'demo-science',
    );

    test(
      'Phase 0D 2: books are requested for grade, medium and edition',
      () async {
        final queries = <Map<String, Object?>>[];
        final repo = ApiContentRepository(
          ApiClient(
            dio((o) async {
              queries.add(o.uri.queryParameters);
              return json(raw('books'));
            }),
          ),
          selection: choice,
          editionId: 'demo-original-2026',
        );
        final b = await repo.activeBook();
        expect(queries.single, {
          'grade': '6',
          'medium': 'english',
          'edition_id': 'demo-original-2026',
        });
        expect(
          (b.id, b.revisionId, b.medium),
          ('demo-water', 'demo-water-r1', 'english'),
        );
      },
    );

    test('no other book or edition is substituted', () async {
      Future<Object> attempt(
        CatalogueSelection? sel,
        Map<String, Object?> body,
      ) async {
        try {
          return await ApiContentRepository(
            ApiClient(dio((o) async => json(body))),
            selection: sel,
            editionId: 'demo-original-2026',
          ).activeBook();
        } on ApiException catch (e) {
          return e.code;
        }
      }

      final empty = {
        ...raw('books'),
        'data': {'items': [], 'next_cursor': null},
      };
      final otherEdition = {
        ...raw('books'),
        'data': {
          'items': [
            {...firstItem('books'), 'edition_id': 'another-edition'},
          ],
          'next_cursor': null,
        },
      };
      expect(await attempt(choice, empty), ApiErrorCode.notFound);
      expect(await attempt(choice, otherEdition), ApiErrorCode.notFound);
      expect(
        await attempt(
          const CatalogueSelection(
            grade: 6,
            medium: 'english',
            subjectId: 'maths',
          ),
          raw('books'),
        ),
        ApiErrorCode.notFound,
      );
      expect(await attempt(null, raw('books')), ApiErrorCode.noSelection);
    });

    test('lists follow next_cursor and later requests pin the revision', () async {
      final paths = <String>[];
      final repo = ApiContentRepository(
        ApiClient(
          dio((o) async {
            paths.add(
              o.uri.toString().replaceFirst('http://127.0.0.1:8000', ''),
            );
            if (o.uri.path.endsWith('/chapters')) {
              final second = o.uri.queryParameters['cursor'] == '1';
              return json({
                ...raw('chapters'),
                'data': {
                  'items': [
                    if (second)
                      {
                        ...firstItem('chapters'),
                        'id': 'demo-r1-more',
                        'order': 1,
                      }
                    else
                      firstItem('chapters'),
                  ],
                  'next_cursor': second ? null : '1',
                },
              });
            }
            if (o.uri.path.endsWith('/sections')) return json(raw('sections'));
            if (o.uri.path.contains('/pages/')) return json(raw('page-0'));
            return json(raw('citation'));
          }),
        ),
        selection: choice,
        editionId: 'demo-original-2026',
      );
      final chapters = await repo.chapters('demo-water', 'demo-water-r1');
      expect(chapters.map((c) => c.id), ['demo-r1-changes', 'demo-r1-more']);
      final sections = await repo.sections('demo-r1-changes', 'demo-water-r1');
      await repo.page('demo-r1-page-0', 'demo-water-r1');
      await repo.citation('demo-r1-cite-1-evaporation', 'demo-water-r1');
      expect(paths, [
        '/v1/catalog/books/demo-water/chapters?revision_id=demo-water-r1',
        '/v1/catalog/books/demo-water/chapters?revision_id=demo-water-r1&cursor=1',
        '/v1/catalog/chapters/demo-r1-changes/sections?revision_id=demo-water-r1',
        '/v1/catalog/pages/demo-r1-page-0?revision_id=demo-water-r1',
        '/v1/catalog/citations/demo-r1-cite-1-evaporation?revision_id=demo-water-r1',
      ]);
      // Structured blocks decode in server order with their exact spans.
      expect(sections.first.blocks!.map((b) => (b.kind, b.order)), [
        ('heading', 0),
        ('paragraph', 1),
        ('paragraph', 2),
        ('paragraph', 3),
      ]);
      expect(sections.last.blocks!.last.kind, 'pdf_fallback');
    });

    test('only PDF paths on the API catalogue are followed', () async {
      final repo = ApiContentRepository(
        ApiClient(dio((o) async => ResponseBody.fromBytes(pdf, 200))),
        selection: choice,
      );
      expect(
        await repo.sourcePdf(data('page-1')['pdf_asset_path']! as String),
        pdf,
      );
      expect(
        () => repo.sourcePdf('https://elsewhere.example/a.pdf'),
        throwsA(isA<ApiException>()),
      );
    });
  });

  group(
    'evidence: the answer copy must equal the canonical record and its page',
    () {
      final canonical = Citation.fromJson(data('citation'));
      final page = SourcePage.fromJson(data('page-0'));

      test('the captured verified citation matches its page', () {
        expect(page.textSha256, textSha256(page.originalText));
        expect(
          checkEvidence(canonical, page, canonical: canonical),
          EvidenceMatch.matched,
        );
      });

      // Phase 0D 6–13: one mutated locator field each.
      for (final change in <String, Object?>{
        'book_id': 'another-book',
        'edition_id': 'old-edition',
        'revision_id': 'stale-revision',
        'pdf_page_index': 1,
        'printed_page_label': 'wrong',
        'source_sha256': '0' * 64,
        'page_text_sha256': '0' * 64,
        'source_chunk_id': 'invented',
      }.entries) {
        test('Phase 0D: a mismatched ${change.key} is refused', () {
          final cited = Citation.fromJson({
            ...data('citation'),
            change.key: change.value,
          });
          expect(
            checkEvidence(cited, page, canonical: canonical),
            EvidenceMatch.mismatched,
          );
        });
      }

      test('an agreeing citation still needs the page it points at', () {
        for (final change in <String, Object?>{
          'printed_page_label': 'D-9',
          'pdf_page_index': 1,
          'revision_id': 'demo-water-r2',
          'source_sha256': '0' * 64,
        }.entries) {
          final elsewhere = SourcePage.fromJson({
            ...data('page-0'),
            change.key: change.value,
          });
          expect(
            checkEvidence(canonical, elsewhere, canonical: canonical),
            EvidenceMatch.mismatched,
            reason: change.key,
          );
        }
      });

      test('index 1 is printed page D-8, not page 1 or 2', () {
        final p1 = SourcePage.fromJson(data('page-1'));
        expect((p1.pdfPageIndex, p1.printedPageLabel), (1, 'D-8'));
        expect(pdfPageOf(p1, 400)!.pageIndex, 1);
        expect(pdfPageOf(p1, 400)!.sha256, book.sourceSha256);
      });
    },
  );

  group('original PDF integrity', () {
    const channel = MethodChannel('adhyay/pdf');
    final rendered = <String>[];

    setUp(() {
      rendered.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            rendered.add((call.arguments as Map)['path'] as String);
            return {
              'png': Uint8List.fromList([1]),
              'width': 100,
              'height': 141,
              'pageCount': 2,
            };
          });
    });
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    File cached(String digest) =>
        File('${Directory.systemTemp.path}/adhyay-pdf-$digest.pdf');

    test(
      'Phase 0D 15: bytes that do not hash to the digest are refused',
      () async {
        final digest = 'e' * 64;
        if (cached(digest).existsSync()) cached(digest).deleteSync();
        await expectLater(
          ChannelPdfPageRenderer().render(
            sha256: digest,
            bytes: () async => pdf,
            pageIndex: 0,
            widthPx: 100,
          ),
          throwsA(
            isA<ApiException>().having(
              (e) => e.code,
              'code',
              ApiErrorCode.integrity,
            ),
          ),
        );
        expect(cached(digest).existsSync(), isFalse);
        expect(rendered, isEmpty);
      },
    );

    test('a corrupted cache file is replaced, never rendered', () async {
      final digest = book.sourceSha256!;
      cached(digest).writeAsBytesSync([1, 2, 3]);
      addTearDown(() {
        if (cached(digest).existsSync()) cached(digest).deleteSync();
      });
      var downloads = 0;
      await ChannelPdfPageRenderer().render(
        sha256: digest,
        bytes: () async {
          downloads++;
          return pdf;
        },
        pageIndex: 1,
        widthPx: 100,
      );
      expect(downloads, 1);
      expect(cached(digest).readAsBytesSync(), pdf);
      expect(rendered, [cached(digest).path]);
    });
  });

  group('tutor session, turn and stream', () {
    test(
      'Phase 0D 1, 3, 4: both POSTs carry keys; scope is English with a chapter',
      () async {
        final backend = Backend();
        final out = await ApiTutorRepository(backend.client)
            .ask(
              TutorAttempt(
                question: 'Describe the two changes of state.',
                scope: scope,
              ),
            )
            .toList();
        final session = backend.requests.first;
        expect(
          session.headers['Idempotency-Key'],
          matches(r'^session-[a-f0-9]{32}$'),
        );
        expect(
          backend.requests[1].headers['Idempotency-Key'],
          matches(r'^turn-[a-f0-9]{32}$'),
        );
        expect((session.data as Map)['scope'], data('session')['scope']);
        expect((backend.requests[1].data as Map)['language'], 'en');
        final done = out.last as TutorCompleted;
        expect(done.isMock, isTrue);
        expect(done.answer.status, 'grounded');
        expect(done.answer.citations.map((c) => c.printedPageLabel), [
          'D-7',
          'D-8',
        ]);
        expect(out.whereType<TutorPartial>().single.text, done.answer.text);
      },
    );

    test('unsupported answers complete as an abstention', () async {
      final out =
          await ApiTutorRepository(Backend(scenario: 'unsupported').client)
              .ask(TutorAttempt(question: 'Why is the sky blue?', scope: scope))
              .toList();
      final done = out.last as TutorCompleted;
      expect(done.answer.hasClaims, isFalse);
      expect(done.answer.citations, isEmpty);
    });

    test(
      'Phase 0D 5: scopes differing only by revision are different sessions',
      () {
        final r2 = Book.fromJson({
          ...firstItem('books'),
          'revision_id': 'demo-water-r2',
        });
        expect(
          scope == TutorScope(book: r2, chapter: chapter, grade: 6),
          isFalse,
        );
        expect(
          scope == TutorScope(book: book, chapter: chapter, grade: 6),
          isTrue,
        );
      },
    );

    test(
      'Phase 0D 16: a lost stream resumes the accepted turn, never posts again',
      () async {
        final backend = Backend()
          ..onEvents = (o, call) => call == 0
              ? throw DioException(
                  requestOptions: o,
                  type: DioExceptionType.connectionError,
                )
              : null;
        final repo = ApiTutorRepository(backend.client);
        final attempt = TutorAttempt(
          question: 'Describe the two changes of state.',
          scope: scope,
        );
        await expectLater(
          repo.ask(attempt).toList(),
          throwsA(isA<ApiException>()),
        );
        final out = await repo.ask(attempt).toList();
        expect(out.last, isA<TutorCompleted>());
        expect(backend.posts, hasLength(2), reason: 'one session, one turn');
      },
    );

    test(
      'a lost POST response is retried with the same key and body',
      () async {
        var turnPosts = 0;
        final backend = Backend();
        final client = ApiClient(
          dio((o) async {
            if (o.path.endsWith('/turns') && turnPosts++ == 0) {
              backend.requests.add(o);
              throw DioException(
                requestOptions: o,
                type: DioExceptionType.connectionError,
              );
            }
            return backend.handle(o);
          }),
        );
        final repo = ApiTutorRepository(client);
        final attempt = TutorAttempt(
          question: 'What is condensation?',
          scope: scope,
        );
        await expectLater(
          repo.ask(attempt).toList(),
          throwsA(isA<ApiException>()),
        );
        await repo.ask(attempt).toList();
        final turns = [
          for (final o in backend.requests)
            if (o.path.endsWith('/turns')) o,
        ];
        expect(turns, hasLength(2));
        expect(
          turns[1].headers['Idempotency-Key'],
          turns[0].headers['Idempotency-Key'],
        );
        expect(turns[1].data, turns[0].data);
        expect(
          backend.requests.where((o) => o.path == '/v1/tutor/sessions'),
          hasLength(1),
          reason: 'the created session is reused',
        );
      },
    );

    test('a new question gets a new key; the session is reused', () async {
      final backend = Backend();
      final repo = ApiTutorRepository(backend.client);
      await repo
          .ask(TutorAttempt(question: 'What is condensation?', scope: scope))
          .toList();
      await repo
          .ask(TutorAttempt(question: 'What is condensation?', scope: scope))
          .toList();
      final keys = [
        for (final o in backend.requests)
          if (o.path.endsWith('/turns')) o.headers['Idempotency-Key'],
      ];
      expect(keys.toSet(), hasLength(2));
      expect(
        backend.requests.where((o) => o.path == '/v1/tutor/sessions'),
        hasLength(1),
      );
    });

    test(
      'a stream that ends early resumes from Last-Event-ID; duplicates are ignored',
      () async {
        final log = events('grounded');
        final backend = Backend()
          ..onEvents = (o, call) => switch (call) {
            // Two frames then the connection closes without a terminal event.
            0 => ResponseBody.fromString(frames(log.take(2)), 200),
            // The replay repeats frame 2 before continuing.
            1 => ResponseBody.fromString(frames(log.skip(1)), 200),
            _ => null,
          };
        final repo = ApiTutorRepository(backend.client);
        final attempt = TutorAttempt(
          question: 'Describe the two changes of state.',
          scope: scope,
        );
        final first = <TutorEvent>[];
        await expectLater(
          repo.ask(attempt).forEach(first.add),
          throwsA(
            isA<ApiException>().having((e) => e.retryable, 'retryable', isTrue),
          ),
        );
        expect(
          first.whereType<TutorCompleted>(),
          isEmpty,
          reason: 'never shown as complete',
        );
        expect(attempt.lastSequence, 2);
        final rest = await repo.ask(attempt).toList();
        final gets = [
          for (final o in backend.requests)
            if (o.method == 'GET') o,
        ];
        expect(gets.last.headers['Last-Event-ID'], '2');
        expect(rest.whereType<TutorStage>().map((e) => e.stage), [
          'verifying',
          'answering',
        ]);
        expect(rest.last, isA<TutorCompleted>());
        expect(backend.posts, hasLength(2));
      },
    );

    test('frames from another turn are refused', () async {
      final backend = Backend()
        ..onEvents = (o, call) => ResponseBody.fromString(
          frames([
            for (final e in events('grounded'))
              {...e, 'turn_id': 'someone-else'},
          ]),
          200,
        );
      await expectLater(
        ApiTutorRepository(
          backend.client,
        ).ask(TutorAttempt(question: 'q?', scope: scope)).toList(),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            ApiErrorCode.badResponse,
          ),
        ),
      );
    });
  });
}
