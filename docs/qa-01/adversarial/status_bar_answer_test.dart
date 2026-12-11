// QA-01 audit probe: status-bar style requested on the AI Teacher *answer* screen (iOS, in-app Dark).
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

void main() {
  testWidgets('QA-01: status bar on an AI Teacher answer under in-app Dark (iOS)', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await pumpApp(tester, prefs: {'settings.theme_mode': 'dark'});
    await tester.tap(find.text('AI Teacher').last);
    await tester.pumpAndSettle();
    String style() {
      final s = SystemChrome.latestStyle;
      return 'statusBarBrightness=${s?.statusBarBrightness} icons=${s?.statusBarIconBrightness}';
    }
    final before = style();
    await tester.enterText(find.byType(TextField).last, 'Describe the two changes of state.');
    await tester.tap(find.byTooltip('Send question'));
    await tester.pumpAndSettle();
    final after = style();
    // ignore: avoid_print
    print('QA01 teacher before answer: $before');
    // ignore: avoid_print
    print('QA01 teacher with answer:   $after');
    expect(after, startsWith('statusBarBrightness=Brightness.dark'));
    debugDefaultTargetPlatformOverride = null;
  });
}
