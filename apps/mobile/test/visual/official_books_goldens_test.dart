// N-01: the official books list in its real current state. Rows are the public Class 6 catalogue
// (titles only); every book is "link only" because no NCTB book has a documented permission.
// Written to docs/v2/nctb/screens/ as evidence.
@Tags(['golden'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:adhyay/app/theme/theme.dart';
import 'package:adhyay/core/content/official_books.dart';
import 'package:adhyay/features/curriculum/presentation/official_books_screen.dart';
import 'package:adhyay/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'journey_goldens_test.dart' show loadFonts;

List<OfficialBook> classSix(String version) {
  final data =
      jsonDecode(
            File(
              '../../services/api/data/nctb-official-2026.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>;
  final rows = [
    for (final b in (data['books'] as List).cast<Map<String, dynamic>>())
      if (b['grade'] == '6' && b['version'] == version) b,
  ].take(6).toList();
  // The three states the server reports: in this learner's library, processed and ready to
  // add (downloaded from NCTB's own share), and link only.
  const states = [
    'available',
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

void main() {
  setUpAll(loadFonts);
  for (final (locale, brightness, version) in [
    (const Locale('en'), Brightness.light, 'english'),
    (const Locale('bn'), Brightness.dark, 'bangla'),
  ]) {
    testWidgets('official books ${locale.languageCode}-${brightness.name}', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390 * 3, 1000 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            officialBooksProvider.overrideWith(
              (ref) async => classSix(version),
            ),
          ],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildTheme(brightness),
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const OfficialBooksScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(OfficialBooksScreen),
        matchesGoldenFile(
          '../../../../docs/v2/nctb/screens/official-books-${locale.languageCode}-${brightness.name}.png',
        ),
      );
    });
  }
}
