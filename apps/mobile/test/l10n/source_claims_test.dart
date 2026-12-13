import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Claims about NCTB stay accurate. Only the official-textbook strings (`official…`), which
/// describe the public catalogue and books the learner adds from NCTB, may name NCTB as a
/// source. Every other string, above all the demonstration book's, either does not name
/// NCTB or names it only to say something is not NCTB's.
void main() {
  for (final (file, negation) in [
    (
      'lib/l10n/app_en.arb',
      RegExp(r'\bnot\b|\bno\b|\bNothing\b', caseSensitive: false),
    ),
    ('lib/l10n/app_bn.arb', RegExp(r'নয়|নেই|নয়|নেই')),
  ]) {
    test('$file: NCTB is named as a source only by official-book strings', () {
      final strings =
          (jsonDecode(File(file).readAsStringSync()) as Map<String, dynamic>)
              .entries
              .where((e) => !e.key.startsWith('@') && e.value is String);
      final claims = [
        for (final e in strings)
          if (!e.key.startsWith('official') &&
              ((e.value as String).contains('NCTB') ||
                  (e.value as String).contains('এনসিটিবি')) &&
              !negation.hasMatch(e.value as String))
            e.key,
      ];
      expect(
        claims,
        isEmpty,
        reason: 'Strings implying NCTB coverage: $claims',
      );
    });
  }

  test('the demonstration book is never called an NCTB book', () {
    final en =
        jsonDecode(File('lib/l10n/app_en.arb').readAsStringSync())
            as Map<String, dynamic>;
    for (final key in [
      'demoBookNotice',
      'demoBookShort',
      'practiceDemoNotice',
    ]) {
      expect(en[key] as String, isNot(contains('NCTB')));
    }
  });

  test('the check catches an affirmative claim', () {
    final negation = RegExp(r'\bnot\b|\bno\b', caseSensitive: false);
    const claim = 'Adhyay teaches from your NCTB textbook.';
    expect(claim.contains('NCTB') && !negation.hasMatch(claim), isTrue);
  });
}
