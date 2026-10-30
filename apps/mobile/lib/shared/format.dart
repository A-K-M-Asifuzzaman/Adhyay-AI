import 'package:flutter/widgets.dart';

/// Numbers in the reader's script: Bangla digits in the Bangla UI, ASCII otherwise.
String localDigits(BuildContext context, Object value) {
  final text = '$value';
  if (Localizations.localeOf(context).languageCode != 'bn') return text;
  return text.replaceAllMapped(
    RegExp('[0-9]'),
    (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)],
  );
}
