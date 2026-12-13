// H-01: the Connect screen in its real current state (AppLink not yet provisioned), English and
// Bangla, light and dark. Written to docs/v2/applink/screens/ as evidence.
@Tags(['golden'])
library;

import 'package:adhyay/app/theme/theme.dart';
import 'package:adhyay/core/connect/connect_repository.dart';
import 'package:adhyay/features/practice/presentation/connect_screen.dart';
import 'package:adhyay/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'journey_goldens_test.dart' show loadFonts;

const notProvisioned = <String, Object?>{
  'receiving_configured': false,
  'sending_enabled': false,
  'short_code': null,
  'keyword': null,
  'ussd_code': null,
  'last_provider_acceptance': null,
  'last_inbound_message': null,
  'commands': ['HELP'],
  'phones': [],
};

void main() {
  setUpAll(loadFonts);
  for (final (locale, brightness) in [
    (const Locale('en'), Brightness.light),
    (const Locale('bn'), Brightness.dark),
  ]) {
    testWidgets('connect ${locale.languageCode}-${brightness.name}', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390 * 3, 1400 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            connectStatusProvider.overrideWith(
              (ref) async => ConnectStatus.fromJson(notProvisioned),
            ),
            connectHistoryProvider.overrideWith((ref) async => const []),
          ],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildTheme(brightness),
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const ConnectScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(ConnectScreen),
        matchesGoldenFile(
          '../../../../docs/v2/applink/screens/connect-${locale.languageCode}-${brightness.name}.png',
        ),
      );
    });
  }
}
