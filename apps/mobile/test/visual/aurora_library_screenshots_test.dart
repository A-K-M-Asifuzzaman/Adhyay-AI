@Tags(['golden'])
library;

import 'dart:io';

import 'package:adhyay/app/router.dart';
import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/content/offline_library.dart';
import 'package:adhyay/features/reader/presentation/reader_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../app/aurora_integration_test.dart' show stateOf, demoOutline;
import '../core/api_client_test.dart' show FakeAdapter;
import '../features/backend_mode_test.dart' show WidgetBackend, selection;
import '../features/reader_journey_test.dart' show tapVisible;
import '../helpers.dart';
import 'journey_goldens_test.dart' show loadFonts;

class _SyntheticDownload extends OfflineDownloads {
  @override
  Map<String, DownloadProgress> build() => {
    'demo-water@demo-water-r1': const DownloadProgress(3, 8),
  };
}

void main() {
  setUpAll(loadFonts);
  for (final (name, size, page, dark, bn, scale) in [
    ('library-phone', const Size(390, 844), 'library', true, false, 1.0),
    ('book-overview', const Size(430, 932), 'library', false, true, 1.0),
    ('library-tablet', const Size(768, 1024), 'library', true, false, 1.0),
    ('library-landscape', const Size(1366, 1024), 'library', true, true, 1.0),
    ('choose-catalogue', const Size(390, 844), 'choose', false, false, 1.0),
    ('empty-catalogue', const Size(390, 844), 'empty', true, false, 1.0),
    ('reader-light', const Size(390, 844), 'reader', false, true, 1.0),
    ('reader-dark', const Size(430, 932), 'reader', true, false, 1.0),
    ('reader-lightweight', const Size(390, 844), 'reader', true, false, 1.0),
    ('reader-contents', const Size(390, 844), 'contents', true, false, 1.0),
    (
      'reader-contents-tablet',
      const Size(1366, 1024),
      'contents',
      false,
      false,
      1.0,
    ),
    ('reader-math-large', const Size(360, 640), 'math', false, true, 2.0),
    (
      'reader-appearance',
      const Size(390, 844),
      'appearance',
      false,
      false,
      1.0,
    ),
    ('original-page', const Size(390, 844), 'zoom', true, false, 1.0),
    ('download-progress', const Size(430, 932), 'download', true, false, 1.0),
    ('offline-library', const Size(430, 932), 'offline', false, false, 1.0),
    ('access-withdrawn', const Size(390, 844), 'withdrawn', true, false, 1.0),
    ('permission-denied', const Size(390, 844), 'denied', false, false, 1.0),
  ]) {
    testWidgets('UI-03 production render: $name', (tester) async {
      final needsApi = [
        'choose',
        'empty',
        'download',
        'offline',
        'withdrawn',
        'denied',
      ].contains(page);
      final disk = Directory.systemTemp.createTempSync('adhyay-ui03-render');
      addTearDown(() => disk.deleteSync(recursive: true));
      final library = OfflineLibrary(disk);
      if (page == 'withdrawn') library.ledger.withdraw('synthetic-demo');
      final backend = WidgetBackend();
      final offline = demoOutline(
        book: demoBundle.book.asOfflineCopy(DateTime.utc(2026, 11, 30)),
      );
      await pumpApp(
        tester,
        size: size,
        textScale: scale,
        dpr: 1,
        apiMode: needsApi,
        pdf: PageImageRenderer(),
        prefs: {
          'settings.locale': bn ? 'bn' : 'en',
          'settings.theme_mode': dark ? 'dark' : 'light',
          'settings.reduce_motion': true,
          if (name == 'reader-lightweight') 'settings.lightweight': true,
          if (page == 'choose' || page == 'download')
            'private.uid-visual@example.test.catalogue': selection,
          if (name == 'book-overview')
            'private.demo.reader':
                '{"chapter":"demo-ch-1","section":"demo-sec-1-2","offset":95}',
        },
        overrides: [
          if (needsApi) ...[
            authGatewayProvider.overrideWithValue(
              FakeAuthGateway(signedInAs: 'visual@example.test'),
            ),
            httpAdapterProvider.overrideWithValue(FakeAdapter(backend.handle)),
            catalogueEditionProvider.overrideWithValue('demo-original-2026'),
            offlineLibraryProvider.overrideWithValue(library),
            offlineEntriesProvider.overrideWith((_) async => const []),
          ],
          if (page == 'empty')
            gradesProvider.overrideWith((_) async => const []),
          if (page == 'download')
            offlineDownloadsProvider.overrideWith(_SyntheticDownload.new),
          if (page == 'offline') ...[
            activeBookProvider.overrideWith((_) async => offline.book),
            bookOutlineProvider.overrideWith((_) async => offline),
          ],
          if (page == 'withdrawn' || page == 'denied')
            activeBookProvider.overrideWith((_) async {
              throw ApiException(
                page == 'withdrawn'
                    ? ApiErrorCode.notFound
                    : ApiErrorCode.forbidden,
              );
            }),
        ],
      );
      final router = stateOf(tester).read(routerProvider);
      if (page == 'choose' || page == 'empty') {
        router.go(Routes.choose);
      } else if (page == 'zoom') {
        router.go(Routes.page('demo-page-2'));
      } else if (['reader', 'contents', 'math', 'appearance'].contains(page)) {
        router.go(Routes.section('demo-ch-1', 'demo-sec-1-2'));
      } else {
        router.go(Routes.learn);
      }
      await tester.pumpAndSettle();
      if (page == 'zoom') await tapVisible(tester, find.text('Zoom page'));
      if (page == 'contents') {
        await tapVisible(tester, find.byTooltip('Table of contents'));
      }
      if (page == 'appearance') {
        await tapVisible(tester, find.byTooltip('Reading appearance'));
      }
      if (page == 'math') {
        await tester.scrollUntilVisible(
          find.byWidgetPredicate(
            (widget) => widget is GlossaryText && widget.text.contains('6CO₂'),
          ),
          200,
          scrollable: find
              .descendant(
                of: find.byType(ReaderScreen),
                matching: find.byType(Scrollable),
              )
              .first,
        );
      }
      if (page == 'download' || page == 'offline') {
        final message = find.textContaining(
          page == 'download'
              ? 'Downloading'
              : 'Showing the copy you downloaded',
        );
        await tester.scrollUntilVisible(message, 190);
      }
      await tester.runAsync(() async {
        for (final element in find.byType(Image).evaluate()) {
          await precacheImage((element.widget as Image).image, element);
        }
      });
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final baseline = switch (page) {
        'choose' ||
        'empty' ||
        'download' => 'goldens/f01_${name.replaceAll('-', '_')}.png',
        _ => '../../../../docs/ui-03/screenshots/widget/$name.png',
      };
      await expectLater(find.byType(MaterialApp), matchesGoldenFile(baseline));
    });
  }
}
