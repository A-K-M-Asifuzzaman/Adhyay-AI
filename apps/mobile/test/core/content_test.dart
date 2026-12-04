import 'dart:convert';
import 'dart:io';

import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/content/models.dart';
import 'package:adhyay/core/content/text_spans.dart';
import 'package:adhyay/features/tutor/data/tutor_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import 'package:adhyay/core/content/scope.dart';

const sample = 'প্রথম বাক্য। দ্বিতীয় বাক্য।';
final pdfDigest = 'f' * 64;

SourcePage pageWith(String text, {String id = 'p', String? textHash}) =>
    SourcePage(
      id: id,
      bookId: 'b',
      editionId: 'e',
      originalText: text,
      provenanceStatus: 'mock',
      pdfPageIndex: 0,
      printedPageLabel: '1',
      revisionId: 'r',
      textSha256: textHash ?? textSha256(text),
      sourceSha256: pdfDigest,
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
  pdfPageIndex: 0,
  printedPageLabel: '1',
  sourceChunkId: 'k',
  revisionId: 'r',
  sourceSha256: pdfDigest,
  pageTextSha256: textSha256(sample),
);

EvidenceMatch check(Citation c, SourcePage page) =>
    checkEvidence(c, page, canonical: c);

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
    final page = pageWith(sample);

    test('matched only when the quote is exactly the cited span', () {
      expect(check(citing(0, 12, 'প্রথম বাক্য।'), page), EvidenceMatch.matched);
    });

    test('shifted span or edited quote is a mismatch', () {
      expect(
        check(citing(1, 13, 'প্রথম বাক্য।'), page),
        EvidenceMatch.mismatched,
      );
      expect(
        check(citing(0, 12, 'প্রথম বাক্য!'), page),
        EvidenceMatch.mismatched,
      );
      expect(
        check(citing(0, 99, 'প্রথম বাক্য।'), page),
        EvidenceMatch.mismatched,
      );
    });

    test('a citation for another page is a mismatch', () {
      expect(
        check(citing(0, 12, 'প্রথম বাক্য।'), pageWith(sample, id: 'other')),
        EvidenceMatch.mismatched,
      );
    });

    test('page text that no longer hashes to its digest is a mismatch', () {
      expect(
        check(
          citing(0, 12, 'প্রথম বাক্য।'),
          pageWith(sample, textHash: textSha256('edited')),
        ),
        EvidenceMatch.mismatched,
      );
    });

    test('the server withdrawing verification wins over the answer copy', () {
      final cited = citing(0, 12, 'প্রথম বাক্য।');
      expect(
        checkEvidence(
          cited,
          page,
          canonical: cited.withStatus(Citation.unverified),
        ),
        EvidenceMatch.mismatched,
      );
    });

    test('a citation missing any locator field is never matched', () {
      final bare = Citation(
        id: 'c',
        sourcePageId: 'p',
        bookId: 'b',
        editionId: 'e',
        spanStart: 0,
        spanEnd: 12,
        quote: 'প্রথম বাক্য।',
        verificationStatus: Citation.verifiedExcerpt,
      );
      expect(check(bare, page), EvidenceMatch.mismatched);
    });

    test('mock and unverified stay unverified even when the text matches', () {
      for (final status in ['mock', Citation.unverified, 'something_new']) {
        expect(
          check(citing(0, 12, 'প্রথম বাক্য।', status: status), page),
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

  test('unverified OCR is not labelled as a demonstration book', () {
    const book = Book(
      id: 'authorized-fixture',
      title: 'Authorization test book',
      editionId: '2026',
      editionYear: 2026,
      grades: [6],
      provenanceStatus: 'unverified',
      rightsStatus: 'unknown',
    );
    expect(book.isDemonstration, isFalse);
  });

  group('bundled demonstration book', () {
    test('every block and citation quote is exactly its page span', () {
      final citations = demoBundle.citations.values.toList();
      expect(citations, hasLength(greaterThan(10)));
      for (final c in citations) {
        expect(
          check(c, demoBundle.pages[c.sourcePageId]!),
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
    Future<TutorAnswer> ask(
      String q, {
      DemoBundle? bundle,
      Chapter? chapter,
    }) async {
      final events =
          await DemoTutorRepository(
                () async => bundle ?? demoBundle,
                step: Duration.zero,
              )
              .ask(
                TutorAttempt(
                  question: q,
                  scope: TutorScope(
                    book: demoBundle.book,
                    chapter: chapter ?? demoBundle.chapters.first,
                    grade: 7,
                  ),
                ),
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

    test('a prepared answer outside the scoped chapter abstains', () async {
      // Phase 0D probe 17: the chapter-1 question asked in chapter 2's scope.
      final a = await ask(
        'আলো না থাকলে কি উদ্ভিদ খাদ্য তৈরি করতে পারে?',
        chapter: demoBundle.chapters.last,
      );
      expect(a.hasClaims, isFalse);
      expect(a.citations, isEmpty);
    });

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
}
