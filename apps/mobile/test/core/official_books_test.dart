// Each official book says what the learner can do now: open it in Adhyay, add it (the PDF
// comes from NCTB's own download, checked by hash), or open it on nctb.gov.bd.
import 'package:adhyay/app/theme/theme.dart';
import 'package:adhyay/core/content/official_books.dart';
import 'package:adhyay/features/curriculum/presentation/official_books_screen.dart';
import 'package:adhyay/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const sha = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const pdf = 'https://drive.egovcloud.gov.bd/index.php/s/ExampleToken1/download';

Map<String, Object?> row(String title, String? availability) => {
  'title': title,
  'grade': '6',
  'subject_family': 'science',
  'official_page': 'https://nctb.gov.bd/pages/static-pages/example',
  'availability': ?availability,
  'book_id': 'nctb-2026-ExampleToken1',
  if (availability != 'official_link') 'pdf_url': pdf,
  if (availability != 'official_link') 'source_sha256': sha,
};

void main() {
  test('states parse; anything unknown is a plain link', () {
    expect(
      OfficialBook.fromJson(row('A', 'available')).availability,
      BookAvailability.available,
    );
    final add = OfficialBook.fromJson(row('B', 'add_to_library'));
    expect(add.availability, BookAvailability.addToLibrary);
    expect((add.pdfUrl, add.sourceSha256), (pdf, sha));
    expect(
      OfficialBook.fromJson(row('C', 'ai_teacher')).availability,
      BookAvailability.officialLink,
    );
    expect(
      OfficialBook.fromJson(row('D', null)).availability,
      BookAvailability.officialLink,
    );
  });

  test('only NCTB\'s own download address is followed', () {
    expect(isOfficialPdf(pdf), isTrue);
    for (final other in [
      'http://drive.egovcloud.gov.bd/index.php/s/ExampleToken1/download',
      'https://drive.egovcloud.gov.bd.evil.test/index.php/s/ExampleToken1/download',
      'https://drive.egovcloud.gov.bd/index.php/s/Example/../download',
      'https://example.com/book.pdf',
    ]) {
      expect(isOfficialPdf(other), isFalse, reason: other);
    }
    expect(fetchOfficialPdf('https://example.com/book.pdf'), throwsException);
  });

  testWidgets('each book shows its state and one action', (tester) async {
    final added = <String>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          officialBooksProvider.overrideWith(
            (ref) async => [
              OfficialBook.fromJson(row('Science', 'available')),
              OfficialBook.fromJson(row('Mathematics', 'add_to_library')),
              OfficialBook.fromJson(row('History', 'official_link')),
            ],
          ),
          addToLibraryProvider.overrideWithValue(
            (b) async => added.add(b.title),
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
    expect(find.text('Ready to add'), findsOneWidget);
    expect(find.text('On nctb.gov.bd'), findsOneWidget);
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(added, ['Mathematics']);
  });
}
