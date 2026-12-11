// Open-session revocation: content already on screen is checked with the server again on
// navigation, on resume and at least every `accessFreshness`, and comes off the screen
// once access has ended. Self-authored demonstration book; "revoked" is the server
// refusing it, exactly as it answers for a revoked, expired or narrowed permission.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/access_refresh.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/content/offline_library.dart';
import 'package:adhyay/features/reader/presentation/reader_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../core/api_client_test.dart' show FakeAdapter;
import '../core/backend_contract_test.dart' show data, events, frames;
import '../helpers.dart';
import 'backend_mode_test.dart'
    show WidgetBackend, ask, pumpBackend, question, selection;
import 'offline_reading_test.dart' show Catalogue, download;
import 'reader_journey_test.dart' show tapNav, tapVisible;

const evaporation = 'Evaporation changes liquid water into water vapour.';
const condensation = 'Condensation changes water vapour into liquid water.';

class RevocableBackend extends WidgetBackend {
  /// The server refuses the book: not listed, and every record of it 404.
  bool revoked = false;

  /// No response at all (no connection).
  bool down = false;

  /// What the availability check answers for a downloaded revision.
  bool offlineCopy = true;

  /// The answers quote an external holder's text (with its credit), not demo content.
  bool external = false;

  /// The stored answer may no longer be shown (its permission narrowed), while the book
  /// itself stays listed.
  bool answerRefused = false;

  static Map<String, Object?> _asExternal(Map<String, Object?> e) {
    if (e['event'] != 'complete' && e['event'] != 'citation') return e;
    Map<String, Object?> credit(Object? c) => {
      ...(c! as Map).cast<String, Object?>(),
      'source_kind': 'official_pdf',
      'attribution': 'Used with permission of the test rights holder.',
    };
    final d = (e['data']! as Map).cast<String, Object?>();
    return {
      ...e,
      'data': e['event'] == 'citation'
          ? credit(d)
          : {
              ...d,
              'citations': [for (final c in d['citations']! as List) credit(c)],
            },
    };
  }

  /// The server accepts requests and never answers (a hanging connection).
  bool hang = false;

  @override
  Future<ResponseBody> handle(RequestOptions o) async {
    final path = o.uri.path;
    final replay = o.method == 'GET' && path.startsWith('/v1/tutor/turns/');
    if (hang && (replay || path.startsWith('/v1/catalog/'))) {
      requests.add(o);
      return Completer<ResponseBody>().future;
    }
    if (replay && down) {
      requests.add(o);
      throw DioException(
        requestOptions: o,
        type: DioExceptionType.connectionError,
      );
    }
    if (replay && (revoked || answerRefused)) {
      requests.add(o);
      return ResponseBody.fromString(
        jsonEncode({
          'status': 'error',
          'request_id': 'r',
          'error': {'code': 'not_found', 'retryable': false},
        }),
        404,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (replay && external) {
      requests.add(o);
      final grounded = path.contains(data('turn-grounded')['id']! as String);
      final after = int.tryParse('${o.headers['Last-Event-ID'] ?? 0}') ?? 0;
      return ResponseBody.fromString(
        frames(
          events(
            grounded ? 'grounded' : 'unsupported',
          ).where((e) => (e['sequence']! as int) > after).map(_asExternal),
        ),
        200,
      );
    }
    if (path.endsWith('/availability') && !down) {
      requests.add(o);
      return ResponseBody.fromString(
        jsonEncode({
          'status': 'ok',
          'request_id': 'r',
          'data': {
            'revision_id': path.split('/')[4],
            'available': !revoked,
            'offline_copy': !revoked && offlineCopy,
          },
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    final catalogue = path.startsWith('/v1/catalog/');
    if (down && catalogue) {
      requests.add(o);
      throw DioException(
        requestOptions: o,
        type: DioExceptionType.connectionError,
      );
    }
    if (revoked &&
        catalogue &&
        !path.endsWith('/grades') &&
        !path.endsWith('/subjects')) {
      requests.add(o);
      return ResponseBody.fromString(
        jsonEncode({
          'status': 'error',
          'request_id': 'r',
          'error': {'code': 'not_found', 'retryable': false},
        }),
        404,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    return super.handle(o);
  }
}

Finder text(String t) => find.textContaining(t, findRichText: true);

Future<void> openSection(WidgetTester tester, String title) async {
  await tapNav(tester, 'Learn');
  await tapVisible(tester, find.text(title).first);
}

void main() {
  testWidgets(
    'navigating to another section after revocation shows nothing of it',
    (tester) async {
      final backend = RevocableBackend();
      await pumpBackend(tester, backend);
      await openSection(tester, 'Evaporation');
      expect(text(evaporation), findsWidgets);
      backend.revoked = true;
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Condensation').first);
      expect(text(condensation), findsNothing);
      expect(find.byType(ReaderScreen), findsOneWidget);
    },
  );

  testWidgets('a stale provider cannot bring the text back after a refusal', (
    tester,
  ) async {
    final backend = RevocableBackend();
    await pumpBackend(tester, backend);
    await openSection(tester, 'Evaporation');
    backend.revoked = true;
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Condensation').first);
    // Back to the section that was readable before: still refused, not served from cache.
    await tester.pageBack();
    await tester.pumpAndSettle();
    if (find.text('Evaporation').evaluate().isNotEmpty) {
      await tapVisible(tester, find.text('Evaporation').first);
    }
    expect(text(evaporation), findsNothing);
  });

  testWidgets('the original page opened after revocation is refused', (
    tester,
  ) async {
    final backend = RevocableBackend();
    await pumpBackend(tester, backend);
    await openSection(tester, 'Evaporation');
    backend.revoked = true;
    await tapVisible(tester, find.byTooltip('Open original page'));
    expect(
      find.text("The quote matches this page's text exactly."),
      findsNothing,
    );
    expect(text(evaporation), findsNothing);
  });

  testWidgets('resuming the app after revocation takes the open section away', (
    tester,
  ) async {
    final backend = RevocableBackend();
    await pumpBackend(tester, backend);
    await openSection(tester, 'Evaporation');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    backend.revoked = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(text(evaporation), findsNothing);
  });

  for (final reason in ['expires', 'is narrowed to another audience']) {
    testWidgets(
      'a permission that $reason while the reader stays open is enforced '
      'within the freshness interval',
      (tester) async {
        final backend = RevocableBackend();
        await pumpBackend(tester, backend);
        await openSection(tester, 'Evaporation');
        backend.revoked = true; // the server's answer for either change
        expect(
          text(evaporation),
          findsWidgets,
        ); // still on screen, nothing re-checked yet
        await tester.pump(accessFreshness + const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(text(evaporation), findsNothing);
      },
    );
  }

  testWidgets(
    'an answer on screen is taken down once a refresh confirms access ended',
    (tester) async {
      final backend = RevocableBackend();
      await pumpBackend(tester, backend);
      await tapNav(tester, 'AI Teacher');
      await ask(tester, question);
      expect(find.text('From 2 pages of the book'), findsOneWidget);
      backend.revoked = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('From 2 pages of the book'), findsNothing);
      expect(text(evaporation), findsNothing);
      expect(find.textContaining('Open page'), findsNothing);
    },
  );

  testWidgets(
    'with no connection and no download, open content is not kept on trust',
    (tester) async {
      final backend = RevocableBackend();
      await pumpBackend(tester, backend);
      await openSection(tester, 'Evaporation');
      backend.down = true;
      await tester.pump(accessFreshness + const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(text(evaporation), findsNothing);
    },
  );

  // The withdrawal path in a running app (L4). The D-R2 "hang" was this test environment,
  // not the app: a fake-clock widget test must give real time to real file work. Here the
  // copy is downloaded in real time, deletion uses the library's synchronous seam, and the
  // decision, the request and the screen run as shipped.
  testWidgets(
    'a download the server no longer allows is withdrawn in the running app',
    (tester) async {
      final tmp = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('adhyay-open-session'),
      ))!;
      addTearDown(() => tmp.deleteSync(recursive: true));
      final library = OfflineLibrary(tmp, delete: (f) async => f.deleteSync());
      await tester.runAsync(() => download(library, Catalogue()));
      final listed = (await tester.runAsync(library.entries))!;
      expect(listed, hasLength(1));
      final backend = RevocableBackend()..offlineCopy = false;
      await pumpApp(
        tester,
        apiMode: true,
        prefs: {'private.uid-a@example.test.catalogue': selection},
        overrides: [
          authGatewayProvider.overrideWithValue(
            FakeAuthGateway(signedInAs: 'a@example.test'),
          ),
          catalogueEditionProvider.overrideWithValue('demo-original-2026'),
          httpAdapterProvider.overrideWithValue(FakeAdapter(backend.handle)),
          offlineLibraryProvider.overrideWithValue(library),
        ],
      );
      await tapNav(tester, 'Learn');
      final copy = File('${tmp.path}/demo-water@demo-water-r1.json');
      expect(copy.existsSync(), isTrue);
      for (
        var i = 0;
        i < 40 &&
            (copy.existsSync() || library.ledger.pendingDeletion.isNotEmpty);
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(copy.existsSync(), isFalse);
      expect(
        backend.requests.where((o) => o.uri.path.endsWith('/availability')),
        isNotEmpty,
      );
      expect(library.ledger.pendingDeletion, isEmpty);
      expect((await tester.runAsync(library.entries))!, isEmpty);
      // The library list is re-read from disk after the withdrawal: real file work again.
      final label = find.textContaining('Downloaded on');
      for (var i = 0; i < 40 && label.evaluate().isNotEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(label, findsNothing);
    },
  );

  testWidgets(
    'probe D: an external answer leaves the screen when the server cannot '
    'be reached, within the freshness interval',
    (tester) async {
      final backend = RevocableBackend()..external = true;
      await pumpBackend(tester, backend);
      await tapNav(tester, 'AI Teacher');
      await ask(tester, question);
      expect(find.text('From 2 pages of the book'), findsOneWidget);
      expect(
        text('Used with permission of the test rights holder.'),
        findsWidgets,
      );
      backend.down = true;
      await tester.pump(accessFreshness + const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('From 2 pages of the book'), findsNothing);
      expect(text(evaporation), findsNothing);
      expect(
        text('Used with permission of the test rights holder.'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'an answer whose permission narrows is taken down while the book stays '
    'listed',
    (tester) async {
      final backend = RevocableBackend()..external = true;
      await pumpBackend(tester, backend);
      await tapNav(tester, 'AI Teacher');
      await ask(tester, question);
      expect(find.text('From 2 pages of the book'), findsOneWidget);
      backend.answerRefused = true; // the catalogue still serves the book
      await tester.pump(accessFreshness + const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('From 2 pages of the book'), findsNothing);
      await openSection(tester, 'Evaporation');
      expect(
        text(evaporation),
        findsWidgets,
        reason: 'the book itself is still readable',
      );
    },
  );

  testWidgets('resuming the app re-checks the answer on screen', (
    tester,
  ) async {
    final backend = RevocableBackend()..external = true;
    await pumpBackend(tester, backend);
    await tapNav(tester, 'AI Teacher');
    await ask(tester, question);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    backend.answerRefused = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('From 2 pages of the book'), findsNothing);
  });
}
