import 'dart:io';

import 'package:adhyay/app/router.dart';
import 'package:adhyay/app/theme/theme.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/content/models.dart';
import 'package:adhyay/core/content/official_books.dart';
import 'package:adhyay/design/aurora/aurora_v3_components.dart';
import 'package:adhyay/features/curriculum/presentation/choose_book_screen.dart';
import 'package:adhyay/features/curriculum/presentation/official_books_screen.dart';
import 'package:adhyay/features/curriculum/presentation/personal_pdf.dart';
import 'package:adhyay/features/reader/presentation/reader_screen.dart';
import 'package:adhyay/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../app/aurora_integration_test.dart' show stateOf;
import '../helpers.dart';

List<OfficialBook> _sampleOfficialBooks() => [
  OfficialBook.fromJson({
    'title': 'Science',
    'grade': '7',
    'subject_family': 'science',
    'official_page': 'https://nctb.gov.bd/pages/static-pages/example',
    'availability': 'available',
    'book_id': 'nctb-2026-sci7',
    'pdf_url': 'https://drive.egovcloud.gov.bd/index.php/s/SciToken7/download',
    'source_sha256': 'a' * 64,
  }),
  OfficialBook.fromJson({
    'title': 'Mathematics',
    'grade': '7',
    'subject_family': 'mathematics',
    'official_page': 'https://nctb.gov.bd/pages/static-pages/example',
    'availability': 'add_to_library',
    'book_id': 'nctb-2026-math7',
    'pdf_url': 'https://drive.egovcloud.gov.bd/index.php/s/MathTok7/download',
    'source_sha256': 'b' * 64,
  }),
  OfficialBook.fromJson({
    'title': 'Bangladesh and Global Studies',
    'grade': '7',
    'subject_family': 'social_science',
    'official_page': 'https://nctb.gov.bd/pages/static-pages/example',
    'availability': 'add_to_library',
    'book_id': 'nctb-2026-bgs7',
    'pdf_url': 'https://drive.egovcloud.gov.bd/index.php/s/BgsTok07/download',
    'source_sha256': 'c' * 64,
  }),
  OfficialBook.fromJson({
    'title': 'Information and Communication Technology',
    'grade': '7',
    'subject_family': 'ict',
    'official_page': 'https://nctb.gov.bd/pages/static-pages/example',
    'availability': 'official_link',
    'book_id': 'nctb-2026-ict7',
  }),
];

void main() {
  testWidgets(
    'AuroraBookJacket, AuroraAvailabilityPill, and AuroraReadingProgressBar honor reduced motion',
    (tester) async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: const Scaffold(
              body: Column(
                children: [
                  AuroraBookJacket(
                    subjectKey: 'science',
                    gradeLabel: 'Class 7',
                  ),
                  AuroraBookJacket(subjectKey: 'mathematics', compact: true),
                  AuroraAvailabilityPill(
                    status: AuroraBookAccessStatus.aiEnabled,
                    label: 'In your library',
                  ),
                  AuroraAvailabilityPill(
                    status: AuroraBookAccessStatus.localOnly,
                    label: 'Private on this device',
                  ),
                  AuroraReadingProgressBar(
                    progress: 0.5,
                    label: 'Reading progress',
                    trailingLabel: '2 / 4',
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(find.text('In your library'), findsOneWidget);
      expect(find.text('Private on this device'), findsOneWidget);
      expect(find.text('2 / 4'), findsOneWidget);
    },
  );

  testWidgets(
    'OfficialBooksScreen search, availability, and subject filters work',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            officialBooksProvider.overrideWith(
              (ref) async => _sampleOfficialBooks(),
            ),
          ],
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const OfficialBooksScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('In your library'), findsOneWidget);
      expect(find.text('Ready to add'), findsAtLeastNWidgets(1));

      // Search filters live
      await tester.enterText(find.byType(TextField), 'Math');
      await tester.pumpAndSettle();
      expect(find.text('Ready to add'), findsOneWidget);
      expect(find.text('In your library'), findsNothing);

      // Clear search and filter by Library availability
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Library'));
      await tester.pumpAndSettle();
      expect(find.text('In your library'), findsOneWidget);
      expect(find.text('Ready to add'), findsNothing);
    },
  );

  test(
    'personalPdfsProvider strictly isolates local PDFs per signed-in learner',
    () async {
      final tmp = Directory.systemTemp.createTempSync('u02c-personal-iso-');
      addTearDown(() => tmp.deleteSync(recursive: true));

      final containerA = ProviderContainer(
        overrides: [
          personalPdfStorageProvider.overrideWithValue(tmp),
          sessionOwnerProvider.overrideWithValue('learner-alpha'),
        ],
      );
      addTearDown(containerA.dispose);
      final containerB = ProviderContainer(
        overrides: [
          personalPdfStorageProvider.overrideWithValue(tmp),
          sessionOwnerProvider.overrideWithValue('learner-beta'),
        ],
      );
      addTearDown(containerB.dispose);

      expect(await containerA.read(personalPdfsProvider.future), isEmpty);
      final bucketFile = File(
        '${tmp.path}/personal-pdfs/test-unrelated/doc.pdf',
      );
      bucketFile.createSync(recursive: true);
      bucketFile.writeAsBytesSync('%PDF-1.4 alpha-only'.codeUnits);

      final filesB = await containerB.read(personalPdfsProvider.future);
      expect(filesB, isEmpty);
    },
  );

  testWidgets('ChooseBookScreen supports Grid/List toggle and Book selection', (
    tester,
  ) async {
    const books = [
      Book(
        id: 'b-sci',
        title: 'Science Class 7',
        editionId: 'nctb-2026',
        editionYear: 2026,
        grades: [7],
        provenanceStatus: 'verified',
        rightsStatus: 'verified_grant',
        subjectId: 'science',
        medium: 'english',
        revisionId: 'rev-sci-1',
      ),
      Book(
        id: 'b-math',
        title: 'Mathematics Class 7',
        editionId: 'nctb-2026',
        editionYear: 2026,
        grades: [7],
        provenanceStatus: 'verified',
        rightsStatus: 'verified_grant',
        subjectId: 'mathematics',
        medium: 'english',
        revisionId: 'rev-math-1',
      ),
    ];
    await pumpApp(
      tester,
      size: const Size(393, 852),
      overrides: [
        gradesProvider.overrideWith((ref) async => const [6, 7, 8, 9, 10]),
        editionsProvider.overrideWith(
          (ref) async => const [(id: 'nctb-2026', year: 2026)],
        ),
        catalogueBooksProvider.overrideWith((ref, filter) async => books),
        editionSubjectsProvider.overrideWith(
          (ref, filter) async => const [
            (id: 'science', title: 'Science'),
            (id: 'mathematics', title: 'Mathematics'),
          ],
        ),
      ],
    );
    final router = stateOf(tester).read(routerProvider);
    stateOf(tester)
        .read(catalogueSelectionProvider.notifier)
        .choose(
          const CatalogueSelection(
            grade: 7,
            medium: 'english',
            editionId: 'nctb-2026',
          ),
        );
    router.push(Routes.choose);
    await tester.pumpAndSettle();

    expect(find.byType(ChooseBookScreen), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Science Class 7'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Science Class 7'), findsOneWidget);
    expect(find.text('Mathematics Class 7'), findsOneWidget);

    // Switch to Grid view
    await tester.tap(find.byTooltip('Grid view'));
    await tester.pumpAndSettle();
    expect(find.byType(GridView), findsOneWidget);
    expect(find.byTooltip('List view'), findsOneWidget);
  });

  testWidgets(
    'ReaderScreen supports Focus mode and tablet split-pane contents',
    (tester) async {
      await pumpApp(tester, size: const Size(1280, 900));
      final router = stateOf(tester).read(routerProvider);
      router.go(Routes.section('demo-ch-1', 'demo-sec-1-2'));
      await tester.pumpAndSettle();

      expect(find.byType(ReaderScreen), findsOneWidget);
      // Toggle split-pane contents on tablet width (>= 960)
      await tester.tap(find.byTooltip('Table of contents'));
      await tester.pumpAndSettle();
      expect(find.text('Table of contents'), findsOneWidget);

      // Toggle distraction-free focus mode
      await tester.tap(find.byTooltip('Focus mode'));
      await tester.pumpAndSettle();
      expect(find.text('Exit focus'), findsOneWidget);
      expect(find.byTooltip('Reading appearance'), findsNothing);

      // Exit focus mode restores toolbar
      await tester.tap(find.text('Exit focus'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Reading appearance'), findsOneWidget);
    },
  );

  testWidgets(
    'PersonalPdfImportSheet presents truthful on-device privacy flow',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            importPdfProvider.overrideWithValue(
              (_) async => (ImportOutcome.matchedOfficialBook, null),
            ),
          ],
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: PersonalPdfImportSheet()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Official match → AI Teacher'), findsOneWidget);
      expect(find.text('On this device only'), findsOneWidget);
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(find.textContaining('Added to your library'), findsOneWidget);
    },
  );
}
