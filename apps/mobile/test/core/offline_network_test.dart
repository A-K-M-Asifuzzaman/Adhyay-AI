// Workstream G: the official catalogue and reading progress when the Adhyay server cannot
// be reached, through the real providers and Dio client over an in-process transport that
// can be switched off (a removed tunnel: connections are refused, no response arrives).
import 'dart:convert';

import 'package:adhyay/app/theme/theme.dart';
import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/content/official_books.dart';
import 'package:adhyay/core/network/network_status.dart';
import 'package:adhyay/core/progress/reading_recorder.dart';
import 'package:adhyay/core/settings/settings.dart';
import 'package:adhyay/features/curriculum/presentation/official_books_screen.dart';
import 'package:adhyay/l10n/generated/app_localizations.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart' show FakeAuthGateway;
import 'api_client_test.dart' show FakeAdapter;
import 'backend_contract_test.dart' show book, json;
import 'official_books_test.dart' show row;

class Server {
  bool offline = false;
  final paths = <String>[];
  final events = <Map<String, Object?>>[];

  int count(String path) => paths.where((p) => p == path).length;

  Future<ResponseBody> handle(RequestOptions o) async {
    paths.add(o.uri.path);
    if (offline) {
      throw DioException(
        requestOptions: o,
        type: DioExceptionType.connectionError,
      );
    }
    Map<String, Object?> ok(Object? data) => {
      'status': 'ok',
      'request_id': 'r',
      'data': data,
    };
    return switch (o.uri.path) {
      '/health' => json({'status': 'ok', 'contract_version': '1'}),
      '/v1/nctb/official-books' => json(
        ok({
          'items': [
            row('Science', 'available'),
            row('Mathematics', 'add_to_library'),
          ],
        }),
      ),
      '/v1/learning/events' => () {
        events.add((o.data as Map).cast());
        return json(ok(o.data), 201);
      }(),
      // Anything else the reconnection check asks for: the server's own "not found".
      _ => json({
        'status': 'error',
        'request_id': 'r',
        'error': {'code': 'not_found', 'retryable': false},
      }, 404),
    };
  }
}

const listing = '/v1/nctb/official-books';
const probe = Duration(seconds: 5);

Future<(SharedPreferences, FakeAuthGateway)> prefsFor(String email) async {
  SharedPreferences.setMockInitialValues({
    'private.uid-$email.catalogue': jsonEncode({
      'grade': 6,
      'medium': 'bangla',
    }),
  });
  return (
    await SharedPreferences.getInstance(),
    FakeAuthGateway(signedInAs: email),
  );
}

List<Override> overrides(
  Server server,
  SharedPreferences prefs,
  FakeAuthGateway auth,
) => [
  usesApiProvider.overrideWithValue(true),
  sharedPreferencesProvider.overrideWithValue(prefs),
  authGatewayProvider.overrideWithValue(auth),
  apiBaseUrlProvider.overrideWithValue('http://127.0.0.1:8000'),
  httpAdapterProvider.overrideWithValue(FakeAdapter(server.handle)),
  networkProbeIntervalProvider.overrideWithValue(probe),
];

Future<ProviderContainer> pumpCatalogue(
  WidgetTester tester,
  Server server, {
  String email = 'a',
}) async {
  final (prefs, auth) = await prefsFor(email);
  await tester.pumpWidget(
    ProviderScope(
      retry: providerRetry, // the app's own policy, as in main.dart
      overrides: overrides(server, prefs, auth),
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const OfficialBooksScreen(),
      ),
    ),
  );
  await settle(tester);
  return ProviderScope.containerOf(
    tester.element(find.byType(OfficialBooksScreen)),
  );
}

/// A few frames and microtasks; never waits for the probe timer.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

const offlineBanner =
    "You're offline. Downloaded books still open; the AI Teacher and Practice need a connection.";

void main() {
  testWidgets(
    'offline with nothing saved: an error with Try again at once, no retry loop',
    (tester) async {
      final server = Server()..offline = true;
      await pumpCatalogue(tester, server);
      expect(find.text('Try again'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      // A minute later: still the error (not a spinner), and the listing was asked once.
      await tester.pump(const Duration(seconds: 60));
      await settle(tester);
      expect(find.text('Try again'), findsOneWidget);
      expect(server.count(listing), 1);
      expect(server.count('/health'), greaterThan(0), reason: 'probing');
    },
  );

  testWidgets('Try again after reconnecting loads the catalogue', (
    tester,
  ) async {
    final server = Server()..offline = true;
    await pumpCatalogue(tester, server);
    expect(find.text('Try again'), findsOneWidget);
    server.offline = false;
    await tester.tap(find.text('Try again'));
    await settle(tester);
    expect(find.text('Science'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
  });

  testWidgets('reconnecting reloads the catalogue by itself', (tester) async {
    final server = Server()..offline = true;
    final container = await pumpCatalogue(tester, server);
    expect(container.read(networkStatusProvider), isFalse);
    server.offline = false;
    await tester.pump(probe);
    await settle(tester);
    expect(container.read(networkStatusProvider), isTrue);
    expect(find.text('Science'), findsOneWidget);
    expect(find.text(offlineBanner), findsNothing);
  });

  testWidgets(
    'offline, the saved listing is shown, labelled with its time, adding disabled',
    (tester) async {
      final server = Server();
      final container = await pumpCatalogue(tester, server);
      expect(find.text('Science'), findsOneWidget);
      expect(find.textContaining('Saved list from'), findsNothing);

      server.offline = true;
      container.invalidate(officialBooksProvider);
      await settle(tester);
      expect(find.text('Science'), findsOneWidget);
      expect(find.text('Mathematics'), findsOneWidget);
      expect(find.textContaining('Saved list from'), findsOneWidget);
      expect(find.text(offlineBanner), findsOneWidget);
      expect(find.text('Adding a book needs a connection.'), findsOneWidget);
      final add = tester.widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text('Add'),
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
        ),
      );
      expect(add.onPressed, isNull);
      expect(server.count(listing), 2);

      // Back online: the live listing replaces the saved one by itself.
      server.offline = false;
      await tester.pump(probe);
      await settle(tester);
      expect(find.textContaining('Saved list from'), findsNothing);
      expect(find.text(offlineBanner), findsNothing);
      expect(find.text('Adding a book needs a connection.'), findsNothing);
    },
  );

  testWidgets(
    'reading recorded offline is sent once on reconnection, with no duplicates',
    (tester) async {
      final server = Server()..offline = true;
      final container = await pumpCatalogue(tester, server);
      final recorder = container.read(readingRecorderProvider);
      // Dio schedules timers: futures complete only while the fake clock is pumped.
      final completed = recorder.completed(book, 'chapter-1');
      recorder.opened(book, 'chapter-2');
      await settle(tester);
      expect(await completed, isFalse, reason: 'kept on the device');
      expect(recorder.queued, hasLength(2));
      expect(server.events, isEmpty);

      server.offline = false;
      // A screen flushing at the same moment as the reconnection.
      final racing = recorder.flush();
      await tester.pump(probe);
      await settle(tester);
      await racing;
      final again = recorder.flush();
      await settle(tester);
      await again;
      expect(recorder.queued, isEmpty);
      expect(
        [for (final e in server.events) e['chapter_id']],
        ['chapter-1', 'chapter-2'],
      );
      expect({for (final e in server.events) e['id']}, hasLength(2));
    },
  );

  test(
    'the saved listing is per learner: never read for another account',
    () async {
      final server = Server();
      final (prefs, auth) = await prefsFor('a');
      // Learner b has the same class chosen, on the same device.
      await prefs.setString(
        'private.uid-b.catalogue',
        jsonEncode({'grade': 6, 'medium': 'bangla'}),
      );
      final container = ProviderContainer(
        overrides: overrides(server, prefs, auth),
      );
      addTearDown(container.dispose);
      container.listen(officialBooksProvider, (_, _) {});
      await container.read(authUserProvider.future);
      expect(await container.read(officialBooksProvider.future), hasLength(2));
      expect(
        prefs.getKeys(),
        contains('private.uid-a.official_books.6.bangla'),
      );

      server.offline = true;
      await auth.signOut();
      await auth.signIn('b', 'pw');
      await Future<void>.delayed(Duration.zero);
      expect(container.read(sessionOwnerProvider), 'uid-b');
      await expectLater(
        container.read(officialBooksProvider.future),
        throwsA(
          isA<ApiException>().having(
            (e) => e.serverUnreachable,
            'unreachable',
            isTrue,
          ),
        ),
      );

      // Signing out deletes everything under the learner's prefix (signOutAndForget).
      expect(
        prefs.getKeys().where((k) => k.contains('official_books')),
        everyElement(startsWith('private.uid-a.')),
      );
    },
  );
}
