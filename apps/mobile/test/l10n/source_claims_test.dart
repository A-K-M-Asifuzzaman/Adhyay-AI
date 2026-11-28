import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The demonstration books are self-authored. No interface string may claim NCTB coverage:
/// every string that names NCTB must be a disclaimer ("not NCTB" / "NCTB নয়").
void main() {
  for (final (file, negation) in [
    (
      'lib/l10n/app_en.arb',
      RegExp(r'\bnot\b|\bno\b|\bNothing\b', caseSensitive: false),
    ),
    ('lib/l10n/app_bn.arb', RegExp(r'নয়|নেই|নয়|নেই')),
  ]) {
    test('$file: every NCTB mention is a disclaimer', () {
      final strings =
          (jsonDecode(File(file).readAsStringSync()) as Map<String, dynamic>)
              .entries
              .where((e) => !e.key.startsWith('@') && e.value is String);
      final claims = [
        for (final e in strings)
          if ((e.value as String).contains('NCTB') &&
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

  test('the check catches an affirmative claim', () {
    final negation = RegExp(r'\bnot\b|\bno\b', caseSensitive: false);
    const claim = 'Adhyay teaches from your NCTB textbook.';
    expect(claim.contains('NCTB') && !negation.hasMatch(claim), isTrue);
  });
}
