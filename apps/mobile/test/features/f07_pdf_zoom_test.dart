// Phase 0H F07: the original page can be zoomed (pinch or accessible buttons), panned and
// reset, and a zoomed view is re-rendered sharply for the visible part only, from the
// same verified PDF.
import 'package:adhyay/app/app.dart';
import 'package:adhyay/app/router.dart';
import 'package:adhyay/features/reader/presentation/pdf_zoom_viewer.dart';
import 'package:adhyay/features/reader/presentation/source_page_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

const viewport = Size(400, 600);

Future<FakePdfRenderer> openViewer(WidgetTester tester) async {
  final pdf = FakePdfRenderer();
  await pumpApp(tester, pdf: pdf);
  ProviderScope.containerOf(
    tester.element(find.byType(AdhyayApp)),
  ).read(routerProvider).push(Routes.citation('demo-cit-q2-2'));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Zoom page'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Zoom page'));
  await tester.pumpAndSettle();
  expect(find.byType(PdfZoomViewer), findsOneWidget);
  return pdf;
}

String level(WidgetTester tester) => tester
    .widget<Text>(
      find.descendant(
        of: find.byType(PdfZoomViewer),
        matching: find.textContaining('%'),
      ),
    )
    .data!;

bool enabled(WidgetTester tester, String tooltip) =>
    tester
        .widget<IconButton>(
          find.widgetWithIcon(IconButton, switch (tooltip) {
            'Zoom in' => Icons.zoom_in,
            _ => Icons.zoom_out,
          }),
        )
        .onPressed !=
    null;

void main() {
  group('geometry', () {
    test('at 100% the whole page is visible: no detail tile', () {
      expect(
        visibleRegion(Matrix4.identity(), viewport, Offset.zero & viewport),
        isNull,
      );
    });

    test('2x around the centre shows the middle half of the page', () {
      final m = zoomAroundCentre(Matrix4.identity(), 2, viewport);
      expect(
        visibleRegion(m, viewport, Offset.zero & viewport),
        const Rect.fromLTRB(0.25, 0.25, 0.75, 0.75),
      );
    });

    test('a page centred with margins maps to its own fractions', () {
      final page = Rect.fromCenter(
        center: viewport.center(Offset.zero),
        width: 400,
        height: 400,
      );
      final m = zoomAroundCentre(Matrix4.identity(), 4, viewport);
      final r = visibleRegion(m, viewport, page)!;
      expect(r.left, closeTo(0.375, 0.001));
      expect(r.right, closeTo(0.625, 0.001));
      expect(r.top, closeTo(0.3125, 0.001));
      expect(r.bottom, closeTo(0.6875, 0.001));
    });

    test('zooming never pans beyond the page edge', () {
      final panned = Matrix4.identity()
        ..translateByDouble(-800, -1200, 0, 1)
        ..scaleByDouble(3, 3, 1, 1);
      final m = zoomAroundCentre(panned, 2, viewport);
      final t = m.getTranslation();
      expect(t.x, inInclusiveRange(viewport.width - viewport.width * 2, 0));
      expect(t.y, inInclusiveRange(viewport.height - viewport.height * 2, 0));
    });
  });

  testWidgets('buttons zoom in steps, a sharp tile is requested, Fit resets', (
    tester,
  ) async {
    final pdf = await openViewer(tester);
    expect(level(tester), '100%');
    expect(enabled(tester, 'Zoom out'), isFalse, reason: 'already at 100%');
    final before = pdf.regions.length;

    await tester.tap(find.byTooltip('Zoom in'));
    await tester.pumpAndSettle();
    expect(level(tester), '150%');
    final tiles = pdf.regions.skip(before).whereType<Rect>().toList();
    expect(tiles, isNotEmpty, reason: 'the visible part is rendered again');
    final tile = tiles.last;
    expect(tile.left, greaterThanOrEqualTo(0));
    expect(tile.right, lessThanOrEqualTo(1));
    expect(tile.width, closeTo(1 / 1.5, 0.01));
    expect(pdf.widths.every((w) => w <= 2400), isTrue);
    expect(pdf.digests.toSet(), hasLength(1), reason: 'one verified PDF');
    expect(find.byKey(const ValueKey('pdf-detail-tile')), findsOneWidget);

    await tester.tap(find.text('Fit page'));
    await tester.pumpAndSettle();
    expect(level(tester), '100%');
    expect(find.byKey(const ValueKey('pdf-detail-tile')), findsNothing);
  });

  testWidgets('zoom stops at 600%', (tester) async {
    await openViewer(tester);
    for (var i = 0; i < zoomSteps.length; i++) {
      if (!enabled(tester, 'Zoom in')) break;
      await tester.tap(find.byTooltip('Zoom in'));
      await tester.pumpAndSettle();
    }
    expect(level(tester), '600%');
    expect(enabled(tester, 'Zoom in'), isFalse);
    expect(enabled(tester, 'Zoom out'), isTrue);
  });

  testWidgets('zoom ticks keep the authorized base image subtree stable', (
    tester,
  ) async {
    final pdf = await openViewer(tester);
    final image = find
        .descendant(
          of: find.byType(PdfZoomViewer),
          matching: find.byType(Image),
        )
        .first;
    final base = tester.widget<Image>(image);
    final requests = pdf.requests.length;
    await tester.tap(find.byTooltip('Zoom in'));
    await tester.pump();
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 24));
      expect(tester.widget<Image>(image), same(base));
      expect(pdf.requests, hasLength(requests));
    }
    expect(level(tester), isNot('100%'));
    await tester.pumpAndSettle();
    expect(level(tester), '150%');
    expect(
      pdf.requests,
      hasLength(requests + 1),
      reason: 'one settled detail tile',
    );
  });

  testWidgets('a two-finger pinch zooms the page', (tester) async {
    final pdf = await openViewer(tester);
    final centre = tester.getCenter(find.byType(InteractiveViewer));
    final a = await tester.startGesture(centre - const Offset(20, 0));
    final b = await tester.startGesture(
      centre + const Offset(20, 0),
      pointer: 2,
    );
    for (var i = 1; i <= 10; i++) {
      await a.moveTo(centre - Offset(20.0 + i * 10, 0));
      await b.moveTo(centre + Offset(20.0 + i * 10, 0));
      await tester.pump();
    }
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    expect(int.parse(level(tester).replaceAll('%', '')), greaterThan(150));
    expect(pdf.regions.last, isNotNull, reason: 'a tile for the pinched view');
  });

  testWidgets('with reduced motion a step is applied at once', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await openViewer(tester);
    await tester.tap(find.byTooltip('Zoom in'));
    await tester.pump();
    expect(level(tester), '150%');
  });

  testWidgets(
    'controls are labelled 48dp targets; back keeps the source page',
    (tester) async {
      await openViewer(tester);
      expect(find.byTooltip('Zoom in'), findsOneWidget);
      expect(find.byTooltip('Zoom out'), findsOneWidget);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await tester.tap(find.byTooltip('Zoom in'));
      await tester.pumpAndSettle();
      final viewer = find.byType(InteractiveViewer);
      final transform = tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!;
      final beforePan = transform.value.getTranslation();
      await tester.drag(viewer, const Offset(75, 45));
      await tester.pumpAndSettle();
      expect(transform.value.getTranslation(), isNot(beforePan));
      expect(level(tester), '150%');
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(find.byType(PdfZoomViewer), findsNothing);
      // The same source page, at the same place in its scroll.
      expect(find.byType(SourcePageScreen), findsOneWidget);
      expect(find.text('Zoom page').hitTestable(), findsOneWidget);
    },
  );
}
