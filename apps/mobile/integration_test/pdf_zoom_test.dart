import 'dart:ui' as ui;

import 'package:adhyay/app/app.dart';
import 'package:adhyay/app/router.dart';
import 'package:adhyay/features/reader/presentation/pdf_zoom_viewer.dart';
import 'package:adhyay/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// On-device check of the PDF zoom viewer with the platform engine (PDFKit / PdfRenderer):
/// the zoomed view gets a detail tile that the native renderer cut from the page at
/// screen resolution. Bundled demonstration book; prints ADHYAY_SHOT for screenshots.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> waitFor(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 80 && finder.evaluate().isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      await tester.pump();
    }
    expect(finder, findsWidgets);
  }

  Future<void> shot(String name) async {
    debugPrint('ADHYAY_SHOT:$name');
    await Future<void>.delayed(const Duration(milliseconds: 2200));
  }

  testWidgets('zoomed original page gets a native detail tile', (tester) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs.setString('settings.locale', 'en');
    await app.main();
    await tester.pumpAndSettle();
    ProviderScope.containerOf(
      tester.element(find.byType(AdhyayApp)),
    ).read(routerProvider).push(Routes.citation('demo-cit-q2-2'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Zoom page'),
      250,
      scrollable: find.byType(Scrollable).hitTestable().first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zoom page'));
    await tester.pumpAndSettle();
    await waitFor(tester, find.byType(PdfZoomViewer));
    // The viewer's own page image, not the source page underneath it.
    await waitFor(
      tester,
      find.descendant(
        of: find.byType(PdfZoomViewer),
        matching: find.byWidgetPredicate(
          (w) =>
              w is Image &&
              (w.semanticLabel?.contains('original page') ?? false),
        ),
      ),
    );
    await shot('zoom-100');

    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byTooltip('Zoom in'));
      await tester.pumpAndSettle();
    }
    final tile = find.byKey(const ValueKey('pdf-detail-tile'));
    await waitFor(tester, tile);
    expect(find.text('300%'), findsOneWidget);

    // The native renderer returned a tile at screen resolution, not an upscaled page.
    final bytes = (tester.widget<Image>(tile).image as MemoryImage).bytes;
    final decoded = await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(bytes);
      return (await codec.getNextFrame()).image;
    });
    final view = tester.view;
    final screenPx = view.physicalSize.width;
    debugPrint(
      'ADHYAY_TILE:${decoded!.width}x${decoded.height} screen=$screenPx',
    );
    expect(decoded.width, greaterThanOrEqualTo(screenPx * 0.8));
    await shot('zoom-300-detail');

    await tester.tap(find.text('Fit page'));
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsOneWidget);
    expect(tile, findsNothing);
  });
}
