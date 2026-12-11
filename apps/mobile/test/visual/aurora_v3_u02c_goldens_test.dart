// Aurora 3.0 (U-02C) NCTB Library and Intelligent Reading verification screenshots.
// Rendered by Flutter with the real bundled Inter + Hind Siliguri + Noto Sans Bengali +
// TiroBangla fonts and real demo PDF page images. All captures here are fixture-driven
// demonstrations (not live production backend or server uploads).
//
//   flutter test -j 1 --update-goldens test/visual/aurora_v3_u02c_goldens_test.dart
//   flutter test -j 1 test/visual/aurora_v3_u02c_goldens_test.dart
@Tags(['golden'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:adhyay/app/app.dart';
import 'package:adhyay/app/router.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/content/models.dart';
import 'package:adhyay/core/content/official_books.dart';
import 'package:adhyay/core/progress/reader_marks.dart';
import 'package:adhyay/design/aurora/aurora_v3_components.dart';
import 'package:adhyay/features/curriculum/presentation/personal_pdf.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import 'journey_goldens_test.dart' show loadFonts;

const _out = '../../../../docs/v2/u02c/screenshots';

Future<void> _tapTab(WidgetTester tester, String label) async {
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

List<OfficialBook> _nctbClassCatalogue(String grade, String version) {
  final data =
      jsonDecode(
            File(
              '../../services/api/data/nctb-official-2026.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>;
  final rows = [
    for (final b in (data['books'] as List).cast<Map<String, dynamic>>())
      if (b['grade'] == grade && b['version'] == version) b,
  ].take(8).toList();
  const states = [
    'available',
    'available',
    'add_to_library',
    'add_to_library',
    'add_to_library',
    'official_link',
  ];
  return [
    for (final (i, b) in rows.indexed)
      OfficialBook.fromJson({
        ...b,
        'book_id': 'nctb-2026-${b['token']}',
        'availability': states[i < states.length ? i : states.length - 1],
        'pdf_url':
            'https://drive.egovcloud.gov.bd/index.php/s/${b['token']}/download',
        'source_sha256': '0' * 64,
      }),
  ];
}

const _shelfBooks = [
  Book(
    id: 'nctb-sci-7',
    title: 'Science — Class 7',
    editionId: 'nctb-2026',
    editionYear: 2026,
    grades: [7],
    provenanceStatus: 'verified',
    rightsStatus: 'verified_grant',
    subjectId: 'science',
    medium: 'english',
    revisionId: 'rev-sci-7-r1',
  ),
  Book(
    id: 'nctb-math-7',
    title: 'Mathematics — Class 7',
    editionId: 'nctb-2026',
    editionYear: 2026,
    grades: [7],
    provenanceStatus: 'verified',
    rightsStatus: 'verified_grant',
    subjectId: 'mathematics',
    medium: 'english',
    revisionId: 'rev-math-7-r1',
  ),
  Book(
    id: 'nctb-ict-7',
    title: 'Information and Communication Technology',
    editionId: 'nctb-2026',
    editionYear: 2026,
    grades: [7],
    provenanceStatus: 'verified',
    rightsStatus: 'verified_grant',
    subjectId: 'ict',
    medium: 'english',
    revisionId: 'rev-ict-7-r1',
  ),
  Book(
    id: 'nctb-bgs-7',
    title: 'Bangladesh and Global Studies',
    editionId: 'nctb-2026',
    editionYear: 2026,
    grades: [7],
    provenanceStatus: 'verified',
    rightsStatus: 'verified_grant',
    subjectId: 'social_science',
    medium: 'english',
    revisionId: 'rev-bgs-7-r1',
  ),
];

void main() {
  setUpAll(loadFonts);

  // 1. Premium Learn dashboard (EN Light)
  testWidgets('01 learn dashboard en light 393x852', (tester) async {
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      prefs: {
        'settings.locale': 'en',
        'settings.theme_mode': 'light',
        'private.demo.reader':
            '{"chapter":"demo-ch-1","section":"demo-sec-1-2","offset":0}',
      },
    );
    await _tapTab(tester, 'Learn');
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/01_learn_dashboard_en_light_393x852.png'),
    );
  });

  // 2. My Library (ChooseBookScreen grid bookshelf + personal PDFs)
  testWidgets('02 my library en light 393x852', (tester) async {
    final tmp = Directory.systemTemp.createTempSync('u02c-lib-');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final samplePdf = File('${tmp.path}/algebra_notes_ch4.pdf')
      ..writeAsBytesSync(const [0x25, 0x50, 0x44, 0x46]);
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      prefs: {'settings.locale': 'en', 'settings.theme_mode': 'light'},
      overrides: [
        gradesProvider.overrideWith((ref) async => const [6, 7, 8, 9, 10]),
        editionsProvider.overrideWith(
          (ref) async => const [(id: 'nctb-2026', year: 2026)],
        ),
        catalogueBooksProvider.overrideWith((ref, _) async => _shelfBooks),
        editionSubjectsProvider.overrideWith(
          (ref, _) async => const [
            (id: 'science', title: 'Science'),
            (id: 'mathematics', title: 'Mathematics'),
            (id: 'ict', title: 'ICT'),
            (id: 'social_science', title: 'Social Studies'),
          ],
        ),
        personalPdfsProvider.overrideWith((ref) async => [samplePdf]),
      ],
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AdhyayApp)),
    );
    container
        .read(catalogueSelectionProvider.notifier)
        .choose(
          const CatalogueSelection(
            grade: 7,
            medium: 'english',
            editionId: 'nctb-2026',
            bookId: 'nctb-sci-7',
            revisionId: 'rev-sci-7-r1',
          ),
        );
    container.read(routerProvider).push(Routes.choose);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Grid view'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -610));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/02_my_library_en_light_393x852.png'),
    );
  });

  // 3. Official NCTB textbook catalogue (2026 Class 6 English)
  testWidgets('03 official catalogue en light 393x852', (tester) async {
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      prefs: {'settings.locale': 'en', 'settings.theme_mode': 'light'},
      overrides: [
        officialBooksProvider.overrideWith(
          (ref) async => _nctbClassCatalogue('6', 'english'),
        ),
      ],
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AdhyayApp)),
    );
    container
        .read(catalogueSelectionProvider.notifier)
        .choose(const CatalogueSelection(grade: 6, medium: 'english'));
    container.read(routerProvider).push(Routes.official);
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/03_official_catalogue_en_light_393x852.png'),
    );
  });

  // 4. Class selection (Classes 6–10 + language + academic year)
  testWidgets('04 class selection 393x852', (tester) async {
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      prefs: {'settings.locale': 'en', 'settings.theme_mode': 'light'},
      overrides: [
        gradesProvider.overrideWith((ref) async => const [6, 7, 8, 9, 10]),
        editionsProvider.overrideWith(
          (ref) async => const [(id: 'nctb-2026', year: 2026)],
        ),
        catalogueBooksProvider.overrideWith((ref, _) async => _shelfBooks),
        editionSubjectsProvider.overrideWith(
          (ref, _) async => const [
            (id: 'science', title: 'Science'),
            (id: 'mathematics', title: 'Mathematics'),
            (id: 'ict', title: 'ICT'),
          ],
        ),
      ],
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AdhyayApp)),
    );
    container
        .read(catalogueSelectionProvider.notifier)
        .choose(
          const CatalogueSelection(
            grade: 7,
            medium: 'english',
            editionId: 'nctb-2026',
          ),
        );
    container.read(routerProvider).push(Routes.choose);
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/04_class_selection_393x852.png'),
    );
  });

  // 5. Subject selection (filtered subject shelf)
  testWidgets('05 subject selection 393x852', (tester) async {
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      prefs: {'settings.locale': 'en', 'settings.theme_mode': 'light'},
      overrides: [
        gradesProvider.overrideWith((ref) async => const [6, 7, 8, 9, 10]),
        editionsProvider.overrideWith(
          (ref) async => const [(id: 'nctb-2026', year: 2026)],
        ),
        catalogueBooksProvider.overrideWith((ref, _) async => _shelfBooks),
        editionSubjectsProvider.overrideWith(
          (ref, _) async => const [
            (id: 'science', title: 'Science'),
            (id: 'mathematics', title: 'Mathematics'),
            (id: 'ict', title: 'ICT'),
            (id: 'social_science', title: 'Social Studies'),
          ],
        ),
      ],
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AdhyayApp)),
    );
    container
        .read(catalogueSelectionProvider.notifier)
        .choose(
          const CatalogueSelection(
            grade: 7,
            medium: 'english',
            editionId: 'nctb-2026',
            subjectId: 'science',
          ),
        );
    container.read(routerProvider).push(Routes.choose);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -350));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/05_subject_selection_393x852.png'),
    );
  });

  // 6. Book detail (hero book jacket, reading progress, Ask AI Teacher, library actions)
  testWidgets('06 book detail 393x852', (tester) async {
    final BookOutline outline = (
      book: demoBundle.book,
      chapters: [
        for (final ch in demoBundle.chapters)
          (ch, demoBundle.sections.where((s) => s.chapterId == ch.id).toList()),
      ],
    );
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      prefs: {
        'settings.locale': 'en',
        'settings.theme_mode': 'light',
        'private.demo.reader':
            '{"chapter":"demo-ch-1","section":"demo-sec-1-2","offset":0}',
      },
      overrides: [
        usesApiProvider.overrideWithValue(true),
        sessionOwnerProvider.overrideWithValue('demo'),
        currentOutlineProvider.overrideWithValue(AsyncData(outline)),
      ],
    );
    await _tapTab(tester, 'Learn');
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/06_book_detail_393x852.png'),
    );
  });

  // 7. Chapter navigation (chapter cards + AtlasMap journey)
  testWidgets('07 chapter navigation 393x852', (tester) async {
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      prefs: {
        'settings.locale': 'en',
        'settings.theme_mode': 'light',
        'private.demo.reader':
            '{"chapter":"demo-ch-1","section":"demo-sec-1-2","offset":0}',
      },
    );
    await _tapTab(tester, 'Learn');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -480));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/07_chapter_navigation_393x852.png'),
    );
  });

  // 8. Immersive textbook reader (authentic TiroBangla prose + provenance + page marker)
  testWidgets('08 immersive reader 393x852', (tester) async {
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      pdf: PageImageRenderer(),
      prefs: {'settings.locale': 'en', 'settings.theme_mode': 'light'},
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AdhyayApp)),
    );
    container
        .read(routerProvider)
        .go(Routes.section('demo-ch-1', 'demo-sec-1-2'));
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/08_immersive_reader_393x852.png'),
    );
  });

  // 9. Reader with existing highlight span & active bookmark
  testWidgets('09 reader highlights bookmarks 393x852', (tester) async {
    final sec = demoBundle.sections.firstWhere((s) => s.id == 'demo-sec-1-2');
    final firstPara = sec.blocks!.firstWhere(
      (b) => b.kind == ContentBlock.paragraph,
    );
    const rev = 'demo-rev-1';
    final revBook = Book(
      id: demoBundle.book.id,
      title: demoBundle.book.title,
      editionId: demoBundle.book.editionId,
      editionYear: demoBundle.book.editionYear,
      grades: demoBundle.book.grades,
      provenanceStatus: demoBundle.book.provenanceStatus,
      rightsStatus: demoBundle.book.rightsStatus,
      subjectId: demoBundle.book.subjectId,
      medium: demoBundle.book.medium,
      revisionId: rev,
    );
    final BookOutline revOutline = (
      book: revBook,
      chapters: [
        for (final ch in demoBundle.chapters)
          (ch, demoBundle.sections.where((s) => s.chapterId == ch.id).toList()),
      ],
    );
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      pdf: PageImageRenderer(),
      prefs: {'settings.locale': 'en', 'settings.theme_mode': 'light'},
      overrides: [
        usesApiProvider.overrideWithValue(true),
        sessionOwnerProvider.overrideWithValue('demo'),
        currentOutlineProvider.overrideWithValue(AsyncData(revOutline)),
        contentRepositoryProvider.overrideWithValue(
          DemoContentRepository(() async => demoBundle),
        ),
      ],
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AdhyayApp)),
    );
    final marks = container.read(readerMarksProvider.notifier);
    marks.toggleBookmark(rev, sec.id);
    marks.setHighlight(rev, firstPara.id, (start: 0, end: 44));
    container
        .read(routerProvider)
        .go(Routes.section('demo-ch-1', 'demo-sec-1-2'));
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/09_reader_highlights_bookmarks_393x852.png'),
    );
  });

  // 10. Personal PDF import guided experience
  testWidgets('10 personal pdf import 393x852', (tester) async {
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      prefs: {'settings.locale': 'en', 'settings.theme_mode': 'light'},
      overrides: [
        officialBooksProvider.overrideWith(
          (ref) async => _nctbClassCatalogue('6', 'english'),
        ),
        importPdfProvider.overrideWithValue(
          (_) async => (ImportOutcome.matchedOfficialBook, null),
        ),
      ],
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AdhyayApp)),
    );
    container.read(routerProvider).push(Routes.official);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import a PDF'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/10_personal_pdf_import_393x852.png'),
    );
  });

  // 11. Offline reading (active offline copy indicator in Reader)
  testWidgets('11 offline reading 393x852', (tester) async {
    final offlineBook = demoBundle.book.asOfflineCopy(DateTime(2026, 3, 18));
    final BookOutline offlineOutline = (
      book: offlineBook,
      chapters: [
        for (final ch in demoBundle.chapters)
          (ch, demoBundle.sections.where((s) => s.chapterId == ch.id).toList()),
      ],
    );
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      pdf: PageImageRenderer(),
      prefs: {'settings.locale': 'en', 'settings.theme_mode': 'light'},
      overrides: [
        currentOutlineProvider.overrideWithValue(AsyncData(offlineOutline)),
      ],
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AdhyayApp)),
    );
    container
        .read(routerProvider)
        .go(Routes.section('demo-ch-1', 'demo-sec-1-2'));
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/11_offline_reading_393x852.png'),
    );
  });

  // 12. Reader-to-AI Teacher interaction (chapter-scoped ask + Back to reading)
  testWidgets('12 reader to ai teacher 393x852', (tester) async {
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      prefs: {'settings.locale': 'en', 'settings.theme_mode': 'light'},
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AdhyayApp)),
    );
    container
        .read(routerProvider)
        .go(Routes.section('demo-ch-1', 'demo-sec-1-2'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ask about this section'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/12_reader_to_ai_teacher_393x852.png'),
    );
  });

  // 13. Bangla interface (Learn dashboard + chapter cards in Bangla)
  testWidgets('13 bangla interface 393x852', (tester) async {
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      prefs: {
        'settings.locale': 'bn',
        'settings.theme_mode': 'light',
        'private.demo.reader':
            '{"chapter":"demo-ch-1","section":"demo-sec-1-2","offset":0}',
      },
    );
    await _tapTab(tester, 'শেখা');
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/13_bangla_interface_393x852.png'),
    );
  });

  // 14. Dark mode (Midnight Dark Bangla Reader)
  testWidgets('14 dark mode bn 393x852', (tester) async {
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      pdf: PageImageRenderer(),
      prefs: {'settings.locale': 'bn', 'settings.theme_mode': 'dark'},
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AdhyayApp)),
    );
    container
        .read(routerProvider)
        .go(Routes.section('demo-ch-1', 'demo-sec-1-2'));
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/14_dark_mode_bn_393x852.png'),
    );
  });

  // 15. Tablet split-pane reader (1366x1024 pinned TOC + prose + side PDF page)
  testWidgets('15 tablet split pane reader 1366x1024', (tester) async {
    await pumpApp(
      tester,
      size: const Size(1366, 1024),
      dpr: 1,
      pdf: PageImageRenderer(),
      prefs: {'settings.locale': 'bn', 'settings.theme_mode': 'light'},
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AdhyayApp)),
    );
    container
        .read(routerProvider)
        .go(Routes.section('demo-ch-1', 'demo-sec-1-2'));
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('সূচিপত্র'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/15_tablet_split_pane_reader_1366x1024.png'),
    );
  });

  // 16. Compact phone layout (360x800 Bangla Learn dashboard)
  testWidgets('16 compact phone layout 360x800', (tester) async {
    await pumpApp(
      tester,
      size: const Size(360, 800),
      dpr: 2,
      prefs: {
        'settings.locale': 'bn',
        'settings.theme_mode': 'light',
        'private.demo.reader':
            '{"chapter":"demo-ch-1","section":"demo-sec-1-2","offset":0}',
      },
    );
    await _tapTab(tester, 'শেখা');
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/16_compact_phone_layout_360x800.png'),
    );
  });
}
