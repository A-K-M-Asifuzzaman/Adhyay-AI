import 'package:adhyay/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Production Teacher over the bundled, self-authored demonstration book.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Teacher entry, context, question, evidence and local photo', (
    tester,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('settings.locale', 'en');
    await prefs.setString('settings.theme_mode', 'dark');
    await app.main();
    await tester.pumpAndSettle();

    final timings = <FrameTiming>[];
    SchedulerBinding.instance.addTimingsCallback(timings.addAll);
    addTearDown(
      () => SchedulerBinding.instance.removeTimingsCallback(timings.addAll),
    );
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    Future<void> shot(String name) async {
      debugPrint('ADHYAY_UI04_SHOT:$name');
      await Future<void>.delayed(const Duration(seconds: 2));
    }

    await tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('AI Teacher'),
      ),
    );
    await shot('landing');
    await tap(find.text('Learning context'));
    expect(find.text('Change chapter'), findsOneWidget);
    await shot('context');
    await tap(find.text('উদ্ভিদের দেহে পরিবহন'));
    expect(
      find.textContaining('প্রদর্শনী পাঠ, উদ্ভিদের দেহে পরিবহন'),
      findsOneWidget,
    );
    await tap(find.text('উদ্ভিদের খাদ্য তৈরি'));
    await tap(find.text('Learning context'));
    const question = 'আলো না থাকলে কি উদ্ভিদ খাদ্য তৈরি করতে পারে?';
    await tester.enterText(find.byType(TextField), question);
    await tester.pumpAndSettle();
    await shot('composer');
    await tester.tap(find.byTooltip('Send question'));
    await tester.pump();
    expect(find.text('Stop'), findsOneWidget);
    debugPrint('ADHYAY_UI04_SHOT:streaming');
    await Future<void>.delayed(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text('From 2 pages of the book'), findsOneWidget);
    await shot('answer');
    await tap(find.text('Read the excerpt').first);
    await tester.ensureVisible(find.text('Sources'));
    await tester.pumpAndSettle();
    await shot('expanded-evidence');
    await tap(find.text('Open page 2'));
    expect(find.text('Page 2, PDF page 3'), findsOneWidget);
    await shot('original-page');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(find.byTooltip('Photo question'));
    expect(find.text('Private on this device'), findsOneWidget);
    await shot('photo');

    String stats(Iterable<Duration> values) {
      final us = values.map((duration) => duration.inMicroseconds).toList()
        ..sort();
      final mean = us.reduce((a, b) => a + b) / us.length / 1000;
      final p95 = us[(us.length * .95).ceil() - 1] / 1000;
      return '${mean.toStringAsFixed(2)}/${p95.toStringAsFixed(2)}';
    }

    expect(timings, isNotEmpty);
    const budget = Duration(microseconds: 16667);
    debugPrint(
      'ADHYAY_UI04_FRAMES count=${timings.length} '
      'ui_mean_p95_ms=${stats(timings.map((f) => f.buildDuration))} '
      'raster_mean_p95_ms=${stats(timings.map((f) => f.rasterDuration))} '
      'over_budget=${timings.where((f) => f.buildDuration > budget || f.rasterDuration > budget).length}',
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    await Future<void>.delayed(const Duration(seconds: 1));
    timings.clear();
    await Future<void>.delayed(const Duration(seconds: 2));
    debugPrint('ADHYAY_UI04_IDLE count=${timings.length}');
    expect(tester.takeException(), isNull);
  });
}
