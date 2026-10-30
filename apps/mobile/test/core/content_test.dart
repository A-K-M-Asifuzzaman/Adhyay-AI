import 'dart:convert';
import 'dart:io';

import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/content/models.dart';
import 'package:adhyay/core/content/text_spans.dart';
import 'package:adhyay/features/tutor/data/tutor_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import 'api_client_test.dart' show FakeAdapter, fixture;

SourcePage pageWith(String text) => SourcePage(
  id: 'p',
  bookId: 'b',
  editionId: 'e',
  originalText: text,
  provenanceStatus: 'mock',
);

Citation citing(
  int start,
  int end,
  String quote, {
  String status = Citation.verifiedExcerpt,
}) => Citation(
  id: 'c',
  sourcePageId: 'p',
  bookId: 'b',
  editionId: 'e',
  spanStart: start,
  spanEnd: end,
  quote: quote,
  verificationStatus: status,
);

void main() {
  group('code-point offsets', () {
    test('Bangla text: code points and UTF-16 units coincide', () {
      expect(utf16Range('আলো ও পানি', 4, 5), (4, 5));
    });

    test('astral characters shift UTF-16 indices after them', () {
      // "𝐀" (U+1D400) is one code point but two UTF-16 units.
      const text = 'a𝐀bc';
      expect(utf16Range(text, 2, 4), (3, 5));
      expect(text.substring(3, 5), 'bc');
    });

    test('empty, reversed and out-of-range spans are refused', () {
      expect(utf16Range('abc', 1, 1), isNull);
      expect(utf16Range('abc', 2, 1), isNull);
      expect(utf16Range('abc', 1, 9), isNull);
      expect(utf16Range('abc', -1, 2), isNull);
      expect(utf16Range('abc', 0, 3), (0, 3));
    });
  });

  group('evidence check never upgrades a citation', () {
    final page = pageWith('প্রথম বাক্য। দ্বিতীয় বাক্য।');

    test('matched only when the quote is exactly the cited span', () {
      expect(
        checkEvidence(citing(0, 12, 'প্রথম বাক্য।'), page),
        EvidenceMatch.matched,
      );
    });

    test('shifted span or edited quote is a mismatch', () {
      expect(
        checkEvidence(citing(1, 13, 'প্রথম বাক্য।'), page),
        EvidenceMatch.mismatched,
      );
      expect(
        checkEvidence(citing(0, 12, 'প্রথম বাক্য!'), page),
        EvidenceMatch.mismatched,
      );
      expect(
        checkEvidence(citing(0, 99, 'প্রথম বাক্য।'), page),
        EvidenceMatch.mismatched,
      );
    });

    test('a citation for another page is a mismatch', () {
      final other = SourcePage(
        id: 'other',
        bookId: 'b',
        editionId: 'e',
        originalText: page.originalText,
        provenanceStatus: 'mock',
      );
      expect(
        checkEvidence(citing(0, 12, 'প্রথম বাক্য।'), other),
        EvidenceMatch.mismatched,
      );
    });

    test('mock and unverified stay unverified even when the text matches', () {
      for (final status in ['mock', Citation.unverified, 'something_new']) {
        expect(
          checkEvidence(citing(0, 12, 'প্রথম বাক্য।', status: status), page),
          EvidenceMatch.unverified,
        );
      }
    });
  });

  group('glossary ranges', () {
    const g = [
      GlossaryEntry('ক্লোরোফিল', ''),
      GlossaryEntry('ক্লোরো', ''),
      GlossaryEntry('', ''),
    ];

    test('no match gives no ranges', () {
      expect(glossaryRanges('এটি অন্য একটি পাঠ।', g), isEmpty);
    });

    test('repeated terms are all found, overlaps keep the longest', () {
      final r = glossaryRanges('ক্লোরোফিল আর ক্লোরোফিল', g);
      expect(r.map((e) => (e.$1, e.$2)), [(0, 9), (13, 22)]);
    });
  });

  group('bundled demonstration book', () {
    test('every block and citation quote is exactly its page span', () {
      final citations = demoBundle.citations.values.toList();
      expect(citations, hasLength(greaterThan(10)));
      for (final c in citations) {
        expect(
          checkEvidence(c, demoBundle.pages[c.sourcePageId]!),
          EvidenceMatch.matched,
          reason: c.id,
        );
      }
      for (final section in demoBundle.sections) {
        for (final block in section.blocks!) {
          final cite = demoBundle.citations[block.citationId]!;
          expect(cite.quote, block.text, reason: block.id);
        }
      }
    });

    test(
      'is labelled as demonstration content, never as a verified NCTB source',
      () {
        final raw =
            jsonDecode(File(DemoBundle.jsonAsset).readAsStringSync()) as Map;
        expect(raw['status'], 'mock');
        expect(demoBundle.book.isDemonstration, isTrue);
        expect(demoBundle.book.rightsStatus, 'synthetic');
        expect((raw['notice'] as Map)['en'], contains('Not an NCTB textbook'));
      },
    );

    test('the PDF exists and has the pages the citations point at', () {
      final pdf = File(DemoBundle.pdfAsset).readAsBytesSync();
      expect(latin1.decode(pdf.sublist(0, 5)), '%PDF-');
      final pageCount = RegExp(
        r'/Type\s*/Page[^s]',
      ).allMatches(latin1.decode(pdf)).length;
      expect(pageCount, demoBundle.pages.length);
      for (final page in demoBundle.pages.values) {
        expect(page.pdfPageIndex, inInclusiveRange(0, pageCount - 1));
      }
    });
  });

  group('demo tutor', () {
    Future<TutorAnswer> ask(String q, {DemoBundle? bundle}) async {
      final events =
          await DemoTutorRepository(
                () async => bundle ?? demoBundle,
                step: Duration.zero,
              )
              .ask(
                question: q,
                scope: TutorScope(book: demoBundle.book),
                language: 'bn',
              )
              .toList();
      expect(events.whereType<TutorStage>().map((e) => e.stage), [
        'retrieving',
        'verifying',
      ]);
      return (events.last as TutorCompleted).answer;
    }

    test(
      'matches catalogue questions despite spacing and final punctuation',
      () async {
        final a = await ask('  আলো না থাকলে কি   উদ্ভিদ খাদ্য তৈরি করতে পারে ');
        expect(a.status, 'grounded');
        expect(a.citations.map((c) => c.pdfPageIndex), [2, 3, 3]);
      },
    );

    test('anything else abstains with no citations', () async {
      final a = await ask('মাশরুম কীভাবে খাদ্য পায়?');
      expect(a.status, 'not_found');
      expect(a.citations, isEmpty);
      expect(a.hasClaims, isFalse);
    });

    test(
      'a fixture whose page text no longer matches is downgraded to unverified',
      () async {
        final raw =
            jsonDecode(File(DemoBundle.jsonAsset).readAsStringSync())
                as Map<String, Object?>;
        for (final p in raw['pages']! as List) {
          final page = p as Map<String, Object?>;
          if (page['id'] == 'demo-page-2') {
            page['original_text'] = 'সম্পাদিত পাতা।';
          }
        }
        final a = await ask(
          'আলো না থাকলে কি উদ্ভিদ খাদ্য তৈরি করতে পারে?',
          bundle: DemoBundle(raw),
        );
        expect(a.citations.first.verificationStatus, Citation.unverified);
        expect(a.citations.last.verificationStatus, Citation.verifiedExcerpt);
      },
    );
  });

  group('Dio adapters read the shared contract fixtures', () {
    ApiClient client(Future<ResponseBody> Function(RequestOptions) handler) =>
        ApiClient(
          Dio(BaseOptions(baseUrl: 'http://test'))
            ..httpClientAdapter = FakeAdapter(handler),
        );

    ResponseBody json(Object body) => ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

    String sse(String name) => [
      for (final e in fixture(name)['events']! as List)
        'id: ${(e as Map)['sequence']}\nevent: ${e['event']}\ndata: ${jsonEncode(e)}\n\n',
    ].join();

    test(
      'tutor: session, idempotent turn, then a grounded SSE answer',
      () async {
        final seen = <String>[];
        final repo = ApiTutorRepository(
          client((o) async {
            seen.add('${o.method} ${o.path}');
            if (o.method == 'POST' && o.path.endsWith('/turns')) {
              expect(
                o.headers['Idempotency-Key'],
                matches(RegExp(r'^[a-f0-9]{24}$')),
              );
              return json(fixture('turn.json'));
            }
            if (o.method == 'POST') return json(fixture('session.json'));
            expect(o.headers['Accept'], 'text/event-stream');
            return ResponseBody.fromString(sse('stream-grounded.json'), 200);
          }),
        );
        final events = await repo
            .ask(
              question: 'q',
              scope: TutorScope(book: demoBundle.book),
              language: 'bn',
            )
            .toList();
        expect(seen, [
          'POST /v1/tutor/sessions',
          'POST /v1/tutor/sessions/mock-session/turns',
          'GET /v1/tutor/turns/mock-turn/events',
        ]);
        expect((events.first as TutorStage).stage, 'retrieving');
        final done = events.last as TutorCompleted;
        expect(done.isMock, isTrue, reason: 'fixture events are status "mock"');
        expect(done.answer.status, 'grounded');
        expect(done.answer.claims.single.citationIds, ['mock-citation']);
        expect(done.answer.citations.single.verificationStatus, 'mock');
      },
    );

    test('tutor: an error event surfaces as its contract code', () async {
      final repo = ApiTutorRepository(
        client(
          (o) async => o.method == 'GET'
              ? ResponseBody.fromString(sse('stream-error.json'), 200)
              : json(
                  fixture(
                    o.path.endsWith('/turns') ? 'turn.json' : 'session.json',
                  ),
                ),
        ),
      );
      expect(
        repo
            .ask(
              question: 'q',
              scope: TutorScope(book: demoBundle.book),
              language: 'bn',
            )
            .toList(),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', 'dependency_unavailable')
              .having((e) => e.retryable, 'retryable', isTrue),
        ),
      );
    });

    test(
      'content: page and citation parse; the PDF is requested for its revision',
      () async {
        final repo = ApiContentRepository(
          client((o) async {
            if (o.path.endsWith('source.pdf')) {
              expect(o.queryParameters['revision_id'], 'demo-rev-1');
              return ResponseBody.fromBytes([37, 80, 68, 70], 200);
            }
            return json(
              fixture(
                o.path.contains('/pages/') ? 'page.json' : 'citation.json',
              ),
            );
          }),
        );
        final page = await repo.page('mock-page');
        expect(page.originalText, contains('BLUE'));
        expect(page.pdfPageIndex, isNull, reason: 'fixture has no PDF page');
        final citation = await repo.citation('mock-citation');
        expect(
          checkEvidence(citation, page),
          EvidenceMatch.unverified,
          reason: 'status is mock',
        );
        expect(await repo.sourcePdf(demoBundle.book), [37, 80, 68, 70]);
      },
    );
  });
}
