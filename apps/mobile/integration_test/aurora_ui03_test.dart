import 'package:adhyay/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Bundled self-authored content only. Run on an isolated simulator installation.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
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
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle(const Duration(milliseconds: 16));
    }

    Future<void> shot(String name) async {
      debugPrint('ADHYAY_UI03_SHOT:$name');
      await Future<void>.delayed(const Duration(seconds: 3));
    }

    await tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Learn'),
      ),
    );
    await shot('library');
    await tap(find.text('Open chapter'));
    await shot('reader-dark');
    await tap(find.byTooltip('Table of contents'));
    await shot('contents');
    await tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('১.২ সালোকসংশ্লেষণ'),
      ),
    );
    await tap(find.byTooltip('Reading appearance'));
    await tap(find.text('Warm paper'));
    await tap(find.text('Close'));
    await shot('reader-warm');
    await tester.fling(
      find.byType(ListView).hitTestable().first,
      const Offset(0, -310),
      750,
    );
    await tester.pumpAndSettle();
    await tap(find.byTooltip('Open original page'));
    final zoom = find.text('Zoom page');
    if (zoom.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        zoom,
        240,
        scrollable: find.byType(Scrollable).hitTestable().first,
      );
    }
    await tap(zoom);
    await tap(find.byTooltip('Zoom in'));
    expect(find.text('150%'), findsOneWidget);
    await shot('pdf-zoom');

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
