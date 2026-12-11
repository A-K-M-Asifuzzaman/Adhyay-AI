// QA-01 audit reproduction (not part of the production suite). In-app Dark appearance on
// iOS: which status-bar style does each primary tab request? Production sets no
// AnnotatedRegion<SystemUiOverlayStyle>, so screens without an AppBar request nothing.
import 'package:adhyay/l10n/generated/app_localizations_en.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

void main() {
  testWidgets('QA-01: status bar style requested under in-app Dark on iOS', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.dark);
    await pumpApp(tester, prefs: {'settings.theme_mode': 'dark'});
    final l10n = AppLocalizationsEn();
    final seen = <String, String>{};
    for (final tab in [l10n.tabHome, l10n.tabLearn, l10n.tabTeacher, l10n.tabPractice]) {
      final target = find.text(tab).last;
      await tester.tap(target);
      await tester.pumpAndSettle();
      final s = SystemChrome.latestStyle;
      seen[tab] =
          'statusBarBrightness=${s?.statusBarBrightness} statusBarIconBrightness=${s?.statusBarIconBrightness}';
    }
    // ignore: avoid_print
    for (final e in seen.entries) print('QA01 ${e.key}: ${e.value}');
    // Light icons on a dark screen means statusBarBrightness == Brightness.dark on iOS.
    expect(
      seen.values.every((v) => v.startsWith('statusBarBrightness=Brightness.dark')),
      isTrue,
      reason: 'dark screens must request light status-bar content: $seen',
    );
    debugDefaultTargetPlatformOverride = null;
  });
}
