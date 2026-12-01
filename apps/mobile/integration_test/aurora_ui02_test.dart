import 'package:adhyay/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Run only in bundled-demo mode, on a fresh disposable test installation.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('UI-02 demo navigation and debug frame timings', (tester) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('settings.theme_mode', 'dark');
    await prefs.setString('settings.locale', 'en');
    await app.main();
    await tester.pumpAndSettle();

    final timings = <FrameTiming>[];
    final binding = SchedulerBinding.instance;
    binding.addTimingsCallback(timings.addAll);
    addTearDown(() => binding.removeTimingsCallback(timings.addAll));

    double p95(Iterable<Duration> values) {
      final micros = values.map((d) => d.inMicroseconds).toList()..sort();
      return micros.isEmpty
          ? 0
          : micros[(micros.length * .95).ceil() - 1] / 1000;
    }

    Future<void> visit(String tab, String expected) async {
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(tab),
        ),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 16));
      expect(find.text(expected), findsWidgets);
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }

    debugPrint('AURORA_UI02_READY');
    await Future<void>.delayed(const Duration(seconds: 3));
    await visit('Learn', 'Your library');
    await visit('AI Teacher', 'Ask about a page you are reading');
    await visit('Practice', 'No practice sets yet');
    await visit('Home', 'Your study grove');
    final homeScroll = find.byType(CustomScrollView).hitTestable().first;
    await tester.fling(homeScroll, const Offset(0, -420), 800);
    await tester.pumpAndSettle(const Duration(milliseconds: 16));
    await Future<void>.delayed(const Duration(milliseconds: 600));
    expect(timings, isNotEmpty);
    debugPrint(
      'AURORA_UI02_FRAMES count=${timings.length} '
      'ui_p95_ms=${p95(timings.map((frame) => frame.buildDuration)).toStringAsFixed(2)} '
      'raster_p95_ms=${p95(timings.map((frame) => frame.rasterDuration)).toStringAsFixed(2)} '
      'over16ms=${timings.where((frame) => frame.buildDuration > const Duration(microseconds: 16667) || frame.rasterDuration > const Duration(microseconds: 16667)).length}',
    );
    timings.clear();
    await Future<void>.delayed(const Duration(seconds: 2));
    debugPrint('AURORA_UI02_IDLE reported_frames=${timings.length}');
    expect(tester.takeException(), isNull);
  });
}
