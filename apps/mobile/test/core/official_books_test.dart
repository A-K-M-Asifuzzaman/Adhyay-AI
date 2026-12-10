// N-01: each official book says whether the AI Teacher can use it; the default is link only.
import 'package:adhyay/app/theme/theme.dart';
import 'package:adhyay/core/content/official_books.dart';
import 'package:adhyay/features/curriculum/presentation/official_books_screen.dart';
import 'package:adhyay/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> row(String title, String? availability) => {
  'title': title,
  'grade': '6',
  'subject_family': 'science',
  'official_page': 'https://nctb.gov.bd/pages/static-pages/example',
  'availability': ?availability,
};

void main() {
  test('only an explicit ai_teacher state counts as usable', () {
    expect(OfficialBook.fromJson(row('A', 'ai_teacher')).inAiTeacher, isTrue);
    expect(
      OfficialBook.fromJson(row('B', 'official_link')).inAiTeacher,
      isFalse,
    );
    expect(OfficialBook.fromJson(row('C', null)).inAiTeacher, isFalse);
  });

  testWidgets('the list labels link-only and usable books', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          officialBooksProvider.overrideWith(
            (ref) async => [
              OfficialBook.fromJson(row('Science', 'ai_teacher')),
              OfficialBook.fromJson(row('History', 'official_link')),
            ],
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
    expect(
      find.text('In the AI Teacher · Open on nctb.gov.bd'),
      findsOneWidget,
    );
    expect(
      find.text('Link only: not in the AI Teacher yet · Open on nctb.gov.bd'),
      findsOneWidget,
    );
  });
}
