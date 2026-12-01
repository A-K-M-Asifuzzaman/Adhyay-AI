import 'package:adhyay/app/router.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/features/reader/presentation/pdf_zoom_viewer.dart';
import 'package:adhyay/features/reader/presentation/reader_appearance.dart';
import 'package:adhyay/features/reader/presentation/reader_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../app/aurora_integration_test.dart' show stateOf;
import '../helpers.dart';
import 'backend_mode_test.dart' show pumpBackend;
import 'open_session_test.dart' show RevocableBackend, openSection, evaporation;
import 'reader_journey_test.dart' show tapVisible;

void main() {
  testWidgets('chapter sheet navigates to the exact selected demo section', (
    tester,
  ) async {
    await pumpApp(tester);
    final router = stateOf(tester).read(routerProvider);
    router.go(Routes.section('demo-ch-1', 'demo-sec-1-1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Table of contents'));
    await tester.pumpAndSettle();
    final sheet = find.byType(BottomSheet);
    final destination = find.descendant(
      of: sheet,
      matching: find.text('১.২ সালোকসংশ্লেষণ'),
    );
    await tapVisible(tester, destination);
    expect(sheet, findsNothing);
    expect(
      router.routeInformationProvider.value.uri.path,
      Routes.section('demo-ch-1', 'demo-sec-1-2'),
    );
  });

  testWidgets(
    'appearance persists outside learner data and keeps 200% scaling',
    (tester) async {
      final store = await pumpApp(
        tester,
        size: const Size(360, 640),
        textScale: 2,
      );
      final router = stateOf(tester).read(routerProvider);
      router.go(Routes.section('demo-ch-1', 'demo-sec-1-2'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Reading appearance'));
      await tester.pumpAndSettle();
      for (final label in [
        'Warm paper',
        'Larger reading text',
        'More space between lines',
      ]) {
        await tapVisible(tester, find.text(label));
      }
      await tapVisible(tester, find.text('Close'));
      await tester.scrollUntilVisible(
        find.byWidgetPredicate(
          (widget) => widget is GlossaryText && widget.text.startsWith('সবুজ'),
        ),
        120,
        scrollable: find
            .descendant(
              of: find.byType(ReaderScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      final paragraph = tester.element(find.byType(GlossaryText).first);
      expect(MediaQuery.textScalerOf(paragraph).scale(22), 44);
      expect(store.getString('settings.reader.paper'), 'warm');
      expect(
        store.getKeys().where((key) => key.startsWith('settings.reader.')),
        hasLength(3),
      );
      await pumpApp(
        tester,
        prefs: {
          for (final key in store.getKeys().where(
            (key) => key.startsWith('settings.reader.'),
          ))
            key: store.get(key)!,
        },
      );
      expect(stateOf(tester).read(readerAppearanceProvider), (
        paper: ReadingPaper.warm,
        largerText: true,
        openSpacing: true,
      ));
    },
  );

  testWidgets('open contents drops protected titles when access is withdrawn', (
    tester,
  ) async {
    final backend = RevocableBackend();
    await pumpBackend(tester, backend);
    await openSection(tester, 'Evaporation');
    await tester.tap(find.byTooltip('Table of contents'));
    await tester.pumpAndSettle();
    final entry = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text('Condensation'),
    );
    expect(entry, findsOneWidget);
    backend.revoked = true;
    stateOf(tester).read(catalogueEpochProvider.notifier).bump();
    await tester.pumpAndSettle();
    expect(entry, findsNothing);
    expect(find.text(evaporation, findRichText: true), findsNothing);
  });

  testWidgets('open PDF zoom removes the canvas on catalogue withdrawal', (
    tester,
  ) async {
    final backend = RevocableBackend();
    await pumpBackend(tester, backend, pdf: FakePdfRenderer());
    await openSection(tester, 'Evaporation');
    await tester.tap(find.byTooltip('Open original page'));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Zoom page'));
    expect(find.byType(PdfZoomViewer), findsOneWidget);
    await tester.tap(find.byTooltip('Zoom in'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 32));
    backend.revoked = true;
    stateOf(tester).read(catalogueEpochProvider.notifier).bump();
    await tester.pumpAndSettle();
    expect(find.byType(PdfZoomViewer), findsNothing);
  });

  testWidgets('long bilingual maths keeps all source characters at 200%', (
    tester,
  ) async {
    await pumpApp(tester, size: const Size(360, 640), textScale: 2);
    final content =
        'পরীক্ষা: (x² + ১২x + ৩) / ৫ ≠ H₂O₂ × ১০⁻³\n${'যৌগিকশব্দ' * 18}';
    final appContext = tester.element(find.text('Your study grove'));
    Navigator.of(appContext).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(30),
            child: SingleChildScrollView(child: GlossaryText(content)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final text = find.text(content, findRichText: true);
    final paragraph = tester.renderObject<RenderParagraph>(text);
    expect(paragraph.text.toPlainText(), content);
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(paragraph.size.width, lessThanOrEqualTo(300));
    expect(tester.takeException(), isNull);
  });
}
