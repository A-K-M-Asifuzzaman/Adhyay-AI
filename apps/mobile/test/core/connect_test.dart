// H-01 Adhyay Connect: the screen reports the server's real state and never claims a working
// service before the network has accepted a message.
import 'package:adhyay/app/theme/theme.dart';
import 'package:adhyay/core/connect/connect_repository.dart';
import 'package:adhyay/features/practice/presentation/connect_screen.dart';
import 'package:adhyay/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> status({
  bool receiving = false,
  String? accepted,
  List<Object?> phones = const [],
}) => {
  'receiving_configured': receiving,
  'sending_enabled': receiving,
  'short_code': receiving ? '21213' : null,
  'keyword': receiving ? 'ADHYAY' : null,
  'ussd_code': null,
  'last_provider_acceptance': accepted,
  'last_inbound_message': null,
  'commands': ['HELP'],
  'phones': phones,
};

Future<void> pump(WidgetTester tester, Map<String, Object?> json) async {
  tester.view.physicalSize = const Size(1200, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        connectStatusProvider.overrideWith(
          (ref) async => ConnectStatus.fromJson(json),
        ),
        connectHistoryProvider.overrideWith((ref) async => const []),
      ],
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const ConnectScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('before provisioning: says so, shows no codes, cannot link', (
    tester,
  ) async {
    await pump(tester, status());
    expect(find.textContaining('waiting for provisioning'), findsOneWidget);
    expect(find.text('Not assigned yet'), findsNWidgets(3));
    expect(find.textContaining('Working'), findsNothing);
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
  });

  testWidgets('configured but unconfirmed is not shown as working', (
    tester,
  ) async {
    await pump(tester, status(receiving: true));
    expect(find.textContaining("hasn't accepted a message"), findsOneWidget);
    expect(find.text('21213'), findsOneWidget);
    expect(find.text('ADHYAY QUIZ / NEXT'), findsOneWidget);
  });

  testWidgets('working only after a real acceptance; linked phone is masked', (
    tester,
  ) async {
    await pump(
      tester,
      status(
        receiving: true,
        accepted: '2026-12-11T10:00:00+00:00',
        phones: [
          {
            'phone': '…376',
            'linked_at': '2026-12-11T10:00:00+00:00',
            'opted_in': true,
            'daily_quiz': false,
          },
        ],
      ),
    );
    expect(
      find.textContaining('Working: the network last accepted'),
      findsOneWidget,
    );
    expect(find.text('Linked phone …376'), findsOneWidget);
    expect(find.byType(SwitchListTile), findsOneWidget);
  });
}
