import 'dart:convert';
import 'dart:developer';
import 'dart:io';

import 'package:adhyay/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Bundled self-authored content only. Run on an isolated simulator installation.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('library, chapter selection, reading appearance and native PDF', (
    tester,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('settings.locale', 'en');
    await prefs.setString('settings.theme_mode', 'dark');
    await prefs.remove('settings.reader.paper');
    await prefs.remove('private.demo.reader');
    await app.main();
    await tester.pumpAndSettle();

    final timings = <FrameTiming>[];
    SchedulerBinding.instance.addTimingsCallback(timings.addAll);
    addTearDown(
      () => SchedulerBinding.instance.removeTimingsCallback(timings.addAll),
    );
    Future<void> tap(String target, Finder finder) async {
      final task = TimelineTask()
        ..start('reader step', arguments: {'target': target});
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle(const Duration(milliseconds: 16));
      task.finish();
    }

    Future<void> shot(String name) async {
      debugPrint('ADHYAY_UI03_SHOT:$name');
      await Future<void>.delayed(const Duration(seconds: 3));
    }

    Future<void> readJourney() async {
      await tap(
        'Learn tab',
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Learn'),
        ),
      );
      await shot('library');
      await tap('open chapter', find.text('Open chapter'));
      await shot('reader-dark');
      await tap('table of contents', find.byTooltip('Table of contents'));
      await shot('contents');
      await tap(
        'choose photosynthesis',
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('১.২ সালোকসংশ্লেষণ'),
        ),
      );
      await tap('reader menu', find.byTooltip('Show menu'));
      await tap('reading appearance', find.text('Reading appearance'));
      await tap('warm paper', find.text('Warm paper'));
      await tap('close appearance', find.text('Close'));
      await shot('reader-warm');
      final scroll = TimelineTask()..start('reader scroll');
      await tester.fling(
        find.byType(ListView).hitTestable().first,
        const Offset(0, -310),
        750,
      );
      await tester.pumpAndSettle();
      scroll.finish();
      await tap('reader menu', find.byTooltip('Show menu'));
      await tap('open original page', find.text('Open original page'));
      final zoom = find.text('Zoom page');
      if (zoom.evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          zoom,
          240,
          scrollable: find.byType(Scrollable).hitTestable().first,
        );
      }
      await tap('open PDF zoom', zoom);
      await tap('zoom in', find.byTooltip('Zoom in'));
      expect(find.text('150%'), findsOneWidget);
      await shot('pdf-zoom');
    }

    if (const bool.fromEnvironment('ADHYAY_READER_TRACE')) {
      final timeline = await binding.traceTimeline(
        readJourney,
        streams: ['Dart', 'Embedder', 'GC'],
      );
      final file = File(
        '${Directory.systemTemp.path}/adhyay-reader-timeline.json',
      );
      await file.writeAsString(jsonEncode(timeline.toJson()));
      debugPrint('ADHYAY_READER_TRACE:${file.path}');
      await Future<void>.delayed(const Duration(seconds: 5));
    } else {
      await readJourney();
    }

    String summary(Iterable<Duration> values) {
      final micros = values.map((duration) => duration.inMicroseconds).toList()
        ..sort();
      final avg = micros.reduce((a, b) => a + b) / micros.length / 1000;
      final p95 = micros[(micros.length * .95).ceil() - 1] / 1000;
      return '${avg.toStringAsFixed(2)}/${p95.toStringAsFixed(2)}';
    }

    expect(timings, isNotEmpty);
    const budget = Duration(microseconds: 16667);
    debugPrint(
      'ADHYAY_UI03_FRAMES count=${timings.length} '
      'ui_mean_p95_ms=${summary(timings.map((f) => f.buildDuration))} '
      'raster_mean_p95_ms=${summary(timings.map((f) => f.rasterDuration))} '
      'over_budget=${timings.where((f) => f.buildDuration > budget || f.rasterDuration > budget).length}',
    );
    timings.clear();
    await Future<void>.delayed(const Duration(seconds: 2));
    debugPrint('ADHYAY_UI03_IDLE count=${timings.length}');
    expect(tester.takeException(), isNull);
  });
}
