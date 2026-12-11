@Tags(['golden'])
library;

import 'package:adhyay/app/router.dart';
import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../app/aurora_integration_test.dart' show demoOutline, stateOf;
import '../helpers.dart';
import 'journey_goldens_test.dart' show loadFonts;

void main() {
  setUpAll(loadFonts);
  for (final (name, size, dark, locale, scale, variant) in [
    ('phone-dark', const Size(390, 844), true, 'en', 1.0, 'resume'),
    ('phone-light', const Size(390, 844), false, 'en', 1.0, 'resume'),
    ('phone-lightweight', const Size(390, 844), true, 'en', 1.0, 'lightweight'),
    ('phone-bangla', const Size(430, 932), true, 'bn', 1.0, 'resume'),
    ('phone-bangla-200', const Size(360, 640), false, 'bn', 2.0, 'resume'),
    ('tablet-portrait', const Size(768, 1024), true, 'en', 1.0, 'resume'),
    ('tablet-landscape', const Size(1366, 1024), false, 'bn', 1.0, 'resume'),
    ('empty-history', const Size(430, 932), true, 'en', 1.0, 'empty'),
    ('offline-copy', const Size(430, 932), true, 'en', 1.0, 'offline'),
    ('permission-denied', const Size(390, 844), false, 'en', 1.0, 'denied'),
    ('learn-selected', const Size(390, 844), true, 'en', 1.0, 'learn'),
  ]) {
    testWidgets('production dashboard render: $name', (tester) async {
      final api = variant == 'offline' || variant == 'denied';
      final outline = demoOutline(
        book: demoBundle.book.asOfflineCopy(DateTime.utc(2026, 11, 30)),
      );
      await pumpApp(
        tester,
        size: size,
        dpr: 1,
        textScale: scale,
        apiMode: api,
        prefs: {
          'settings.locale': locale,
          'settings.theme_mode': dark ? 'dark' : 'light',
          'settings.reduce_motion': true,
          if (variant == 'lightweight') 'settings.lightweight': true,
          if (variant == 'resume' || variant == 'lightweight')
            'private.demo.reader':
                '{"chapter":"demo-ch-1","section":"demo-sec-1-2","offset":120}',
        },
        overrides: [
          if (api)
            authGatewayProvider.overrideWithValue(
              FakeAuthGateway(signedInAs: 'visual@example.test'),
            ),
          if (api)
            activeBookProvider.overrideWith((_) async {
              if (variant == 'denied') {
                throw const ApiException(ApiErrorCode.forbidden);
              }
              return outline.book;
            }),
          if (variant == 'offline')
            bookOutlineProvider.overrideWith((_) async => outline),
        ],
      );
      if (variant == 'learn') {
        await tester.tap(find.text('Learn'));
      }
      if (variant == 'empty') {
        await tester.scrollUntilVisible(find.text('Nothing recorded yet'), 180);
      }
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      if (variant == 'learn') {
        expect(
          stateOf(
            tester,
          ).read(routerProvider).routeInformationProvider.value.uri.path,
          Routes.learn,
        );
      }
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          variant == 'learn'
              ? 'goldens/ui03_navigation_learn.png'
              : '../../../../docs/ui-02/screenshots/widget/$name.png',
        ),
      );
    });
  }
}
