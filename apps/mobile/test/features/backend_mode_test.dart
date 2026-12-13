// The app in API mode: real repositories, auth interceptor and screens over an in-process
// HTTP fake that serves the captured Phase 0E responses. Device runs against the real
// backend are separate (integration_test/backend_journey_test.dart).
import 'dart:async';

import 'package:adhyay/app/app.dart';
import 'package:adhyay/app/router.dart';
import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/settings/settings.dart';
import 'package:adhyay/core/progress/reader_marks.dart';
import 'package:adhyay/features/account/presentation/sign_in_screen.dart';
import 'package:adhyay/features/reader/presentation/reader_screen.dart';
import 'package:adhyay/features/tutor/presentation/teacher_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../core/api_client_test.dart' show FakeAdapter;
import '../core/backend_contract_test.dart'
    show data, events, firstItem, frames, json, raw;
import '../helpers.dart';
import 'reader_journey_test.dart' show tapNav, tapVisible;

const question = 'Describe the two changes of state.';
const selection = '{"grade":6,"medium":"english","subject":"demo-science"}';

class WidgetBackend {
  final requests = <RequestOptions>[];
  int bookFailures = 0;
  int citationStatus = 200;
  Map<String, Object?> Function(Map<String, Object?>)? canonical;

  /// While set, event requests wait for it (a slow or stalled stream).
  Completer<void>? hold;
  int eventFailures = 0;

  List<String> get turnKeys => [
    for (final o in requests)
      if (o.method == 'POST' && o.uri.path.endsWith('/turns'))
        o.headers['Idempotency-Key'] as String,
  ];

  Future<ResponseBody> handle(RequestOptions o) async {
    requests.add(o);
    final path = o.uri.path;
    if (o.headers['Authorization'] is! String) {
      return json({
        'status': 'error',
        'request_id': 'r',
        'error': {'code': 'unauthenticated', 'retryable': false},
      }, 401);
    }
    if (path == '/v1/catalog/grades') {
      return json({
        ...raw('books'),
        'data': {
          'items': [
            {'id': 'grade-6', 'grade': 6},
          ],
          'next_cursor': null,
        },
      });
    }
    if (path == '/v1/catalog/editions') {
      return json({
        ...raw('books'),
        'data': {
          'items': [
            {'id': 'demo-original-2026', 'year': 2026},
          ],
          'next_cursor': null,
        },
      });
    }
    if (path.endsWith('/page-search')) {
      return json({
        ...raw('books'),
        'data': {
          'items': [
            {
              'page_id': 'demo-r1-page-1',
              'chapter_id': 'demo-r1-changes',
              'section_id': 'demo-r1-section-1',
              'printed_page_label': 'D-8',
            },
          ],
          'next_cursor': null,
        },
      });
    }
    if (path == '/v1/catalog/subjects') {
      return json({
        ...raw('books'),
        'data': {
          'items': [
            {
              'id': 'demo-science',
              'title': 'DEMONSTRATION CONTENT - Science',
              'provenance_status': 'mock',
            },
          ],
          'next_cursor': null,
        },
      });
    }
    if (path == '/v1/catalog/books') {
      if (bookFailures-- > 0) {
        return json({
          'status': 'error',
          'request_id': 'r',
          'error': {'code': 'dependency_unavailable', 'retryable': true},
        }, 503);
      }
      return json(raw('books'));
    }
    if (path.endsWith('/chapters')) return json(raw('chapters'));
    if (path == '/v1/learning/progress') {
      return json({
        ...raw('books'),
        'data': {
          'completed_chapters': [],
          'recent_scores': [],
          'weak_chapters': [],
          'suggestions': [],
          'history': [],
        },
      });
    }
    if (path.startsWith('/v1/learning/recommendations')) {
      // F-05: a new learner has no recommendations yet.
      return json({
        ...raw('books'),
        'data': {'items': [], 'next_cursor': null},
      });
    }
    if (path.endsWith('/sections')) return json(raw('sections'));
    if (path.contains('/pages/')) {
      return json(raw(path.endsWith('page-1') ? 'page-1' : 'page-0'));
    }
    if (path.contains('/citations/')) {
      if (citationStatus != 200) {
        return json({
          'status': 'error',
          'request_id': 'r',
          'error': {'code': 'not_found', 'retryable': false},
        }, citationStatus);
      }
      final id = path.split('/').last;
      final record = [
        for (final c in asJsonList(events('grounded').last['data']))
          if (c['id'] == id) c,
      ].single;
      return json({
        ...raw('citation'),
        'data': canonical?.call(record) ?? record,
      });
    }
    if (o.method == 'POST' && path.endsWith('/turns')) {
      final asked = (o.data as Map)['question'];
      return json(
        raw(asked == question ? 'turn-grounded' : 'turn-unsupported'),
        202,
      );
    }
    // The AI Teacher's mode selector (I-01B); only Explain, as with the live provider.
    if (path == '/v1/capabilities') {
      return json({
        'status': 'live',
        'request_id': 'rid-capabilities',
        'contract_version': '1.0.0-draft.1',
        'data': {
          'tutor_modes': [
            {'id': 'explain', 'available': true},
          ],
        },
      });
    }
    if (o.method == 'POST') return json(raw('session'), 201);
    await hold?.future;
    if (eventFailures-- > 0) {
      throw DioException(
        requestOptions: o,
        type: DioExceptionType.connectionError,
      );
    }
    final grounded = path.contains(data('turn-grounded')['id']! as String);
    final after = int.tryParse('${o.headers['Last-Event-ID'] ?? 0}') ?? 0;
    return ResponseBody.fromString(
      frames(
        events(
          grounded ? 'grounded' : 'unsupported',
        ).where((e) => (e['sequence']! as int) > after),
      ),
      200,
    );
  }
}

List<Map<String, Object?>> asJsonList(Object? answer) => [
  for (final c in (answer! as Map)['citations'] as List) (c as Map).cast(),
];

Future<FakeAuthGateway> pumpBackend(
  WidgetTester tester,
  WidgetBackend backend, {
  String? signedInAs = 'a@example.test',
  bool chosen = true,
  FakePdfRenderer? pdf,
  Size size = phone,
  double textScale = 1,
}) async {
  final auth = FakeAuthGateway(signedInAs: signedInAs);
  await pumpApp(
    tester,
    apiMode: true,
    pdf: pdf,
    size: size,
    textScale: textScale,
    prefs: {
      if (chosen && signedInAs != null)
        'private.uid-$signedInAs.catalogue': selection,
    },
    overrides: [
      authGatewayProvider.overrideWithValue(auth),
      catalogueEditionProvider.overrideWithValue('demo-original-2026'),
      // The real client provider (account binding, closing on account change) over an
      // in-process transport.
      httpAdapterProvider.overrideWithValue(FakeAdapter(backend.handle)),
    ],
  );
  return auth;
}

GoRouter routerOf(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(find.byType(AdhyayApp)),
).read(routerProvider);

Future<void> ask(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump();
  await tester.tap(find.byTooltip('Send question'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('signed out, only sign-in is reachable; signing in opens Home', (
    tester,
  ) async {
    final backend = WidgetBackend();
    await pumpBackend(tester, backend, signedInAs: null);
    expect(find.byType(SignInScreen), findsOneWidget);
    routerOf(tester).go(Routes.teacher);
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(backend.requests, isEmpty, reason: 'nothing is fetched signed out');

    await tester.enterText(find.byType(TextFormField).at(0), 'a@example.test');
    await tester.enterText(find.byType(TextFormField).at(1), 'wrong');
    await tester.tap(find.text('Sign in').last);
    await tester.pumpAndSettle();
    expect(
      find.text("That email and password don't match an account."),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'secret-pass');
    await tester.tap(find.text('Sign in').last);
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsNothing);
    expect(find.text('Choose your class'), findsOneWidget);
  });

  testWidgets('class, medium, year and exact book come from the catalogue', (
    tester,
  ) async {
    final backend = WidgetBackend();
    await pumpBackend(tester, backend, chosen: false);
    await tapVisible(tester, find.text('Choose class and subject'));
    await tester.tap(find.text('Class 6'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('2026'), findsOneWidget);
    await tapVisible(tester, find.text(firstItem('books')['title']! as String));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Water changes (not NCTB)'),
      findsWidgets,
      reason: 'the book for exactly that choice',
    );
    final books = backend.requests.lastWhere(
      (o) => o.uri.path == '/v1/catalog/books',
    );
    expect(books.uri.queryParameters, {
      'grade': '6',
      'medium': 'english',
      'edition_id': 'demo-original-2026',
    });
  });

  testWidgets(
    'search opens the exact reader section and page Ask stays scoped',
    (tester) async {
      final backend = WidgetBackend();
      await pumpBackend(tester, backend);
      await tapNav(tester, 'Learn');
      await tapVisible(tester, find.text('Search this book'));
      await tester.enterText(find.byType(TextField), 'condensation');
      await tester.pumpAndSettle();
      await tapVisible(
        tester,
        find.widgetWithText(FilledButton, 'Search this book'),
      );
      await tapVisible(tester, find.textContaining('D-8').last);
      expect(find.byType(ReaderScreen), findsOneWidget);
      final search = backend.requests.singleWhere(
        (o) => o.uri.path.endsWith('/page-search'),
      );
      expect(search.uri.queryParameters['revision_id'], 'demo-water-r1');
      expect(search.uri.queryParameters['q'], 'condensation');

      await tester.tap(find.byTooltip('Bookmark this page'));
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AdhyayApp)),
      );
      expect(
        container.read(readerMarksProvider)[bookmarkKey(
          'demo-water-r1',
          'demo-r1-section-1',
        )],
        true,
      );
      expect(find.byTooltip('Remove bookmark'), findsOneWidget);
      await tapVisible(tester, find.text('Ask about this page'));
      expect(find.byType(TeacherScreen), findsOneWidget);
      expect(
        backend.turnKeys,
        isEmpty,
        reason: 'opening the composer must never submit',
      );
      await ask(tester, question);
      final request = backend.requests.lastWhere(
        (o) => o.method == 'POST' && o.uri.path.endsWith('/sessions'),
      );
      expect((request.data as Map)['scope']['page_id'], 'demo-r1-page-1');
    },
  );

  testWidgets(
    'selected text can be highlighted and sent to an editable page-scoped draft',
    (tester) async {
      final backend = WidgetBackend();
      await pumpBackend(tester, backend);
      await tapNav(tester, 'Learn');
      await tapVisible(tester, find.text('Evaporation').first);
      final first = find.byType(SelectableText).first;
      Future<void> selectFirstWord() async {
        final editable = tester.state<EditableTextState>(
          find.descendant(of: first, matching: find.byType(EditableText)),
        );
        await tester.ensureVisible(first);
        editable.widget.focusNode.requestFocus();
        await tester.pumpAndSettle();
        editable.userUpdateTextEditingValue(
          editable.textEditingValue.copyWith(
            selection: const TextSelection(baseOffset: 0, extentOffset: 11),
          ),
          SelectionChangedCause.longPress,
        );
        await tester.pumpAndSettle();
        expect(editable.textEditingValue.selection.isCollapsed, isFalse);
        editable.showToolbar();
        await tester.pumpAndSettle();
        expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);
      }

      Future<void> selectAction(String label) async {
        if (find.text(label).evaluate().isEmpty) {
          await tapVisible(tester, find.byTooltip('More'));
        }
        await tapVisible(tester, find.text(label).last);
      }

      await selectFirstWord();
      await selectAction('Highlight');
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AdhyayApp)),
      );
      final mark = container.read(
        readerMarksProvider,
      )[highlightKey('demo-water-r1', 'demo-r1-p1-evaporation')];
      expect(mark, isA<List<int>>());
      await selectFirstWord();
      await selectAction('Ask AI Teacher');
      expect(find.byType(TeacherScreen), findsOneWidget);
      final composer = tester.widget<TextField>(find.byType(TextField));
      expect(composer.controller!.text, startsWith('Explain this passage'));
      expect(backend.turnKeys, isEmpty);
    },
  );

  testWidgets(
    'explicit follow-up reuses only the current accepted turn and scope',
    (tester) async {
      final backend = WidgetBackend();
      await pumpBackend(tester, backend);
      await tapNav(tester, 'AI Teacher');
      await ask(tester, question);
      final first = backend.requests.singleWhere(
        (request) =>
            request.method == 'POST' && request.uri.path.endsWith('/turns'),
      );
      expect((first.data as Map).containsKey('follow_up_to'), isFalse);
      await tapVisible(tester, find.text('Ask a follow-up'));
      expect(find.text('Follow-up question'), findsOneWidget);
      expect(backend.turnKeys, hasLength(1));
      await ask(tester, question);
      final latest = backend.requests.lastWhere(
        (request) =>
            request.method == 'POST' && request.uri.path.endsWith('/turns'),
      );
      expect(latest.uri.path, first.uri.path);
      expect((latest.data as Map)['follow_up_to'], data('turn-grounded')['id']);
      expect(backend.turnKeys.toSet(), hasLength(2));
    },
  );

  testWidgets(
    'read → ask → server-verified evidence → exact PDF page → back to the answer',
    (tester) async {
      final backend = WidgetBackend();
      final pdf = FakePdfRenderer();
      await pumpBackend(tester, backend, pdf: pdf);
      await tapNav(tester, 'Learn');
      await tapVisible(tester, find.text('Condensation').first);
      expect(find.byType(ReaderScreen), findsOneWidget);
      // Source details are one tap away, not in the way of the lesson.
      expect(find.textContaining('revision demo-water-r1'), findsNothing);
      await tapVisible(tester, find.byTooltip('Show details'));
      expect(find.textContaining('revision demo-water-r1'), findsOneWidget);
      await tapVisible(tester, find.byTooltip('Ask about this section'));
      expect(find.textContaining('Changes of state'), findsWidgets);
      await ask(tester, question);

      expect(
        tester.testTextInput.isVisible,
        isFalse,
        reason: 'the keyboard closes so the answer is not covered',
      );
      expect(find.text('From 2 pages of the book'), findsOneWidget);
      expect(
        find.text('Prepared demonstration answer, not generated live'),
        findsOneWidget,
        reason: 'mock envelope: never presented as live AI',
      );
      expect(find.text('Page D-7, PDF page 1'), findsOneWidget);
      expect(find.text('Page D-8, PDF page 2'), findsOneWidget);

      await tapVisible(tester, find.text('Open page D-8'));
      expect(
        find.text("The quote matches this page's text exactly."),
        findsOneWidget,
      );
      expect(pdf.requests.last, 1, reason: 'zero-based index of D-8');
      expect(pdf.digests.last, firstItem('books')['source_sha256']);
      final canonical = backend.requests.lastWhere(
        (o) => o.uri.path.contains('/citations/'),
      );
      expect(canonical.uri.path, endsWith('demo-r1-cite-2-condensation'));
      expect(canonical.uri.queryParameters['revision_id'], 'demo-water-r1');
      expect(
        backend.requests.every(
          (o) => (o.headers['Authorization'] as String).startsWith('Bearer '),
        ),
        isTrue,
      );

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(TeacherScreen), findsOneWidget);
      expect(
        tester.testTextInput.isVisible,
        isFalse,
        reason: 'returning to the answer does not reopen the keyboard',
      );
      expect(find.text('From 2 pages of the book'), findsOneWidget);
    },
  );

  testWidgets('evidence the server no longer has is shown as unavailable', (
    tester,
  ) async {
    final backend = WidgetBackend()..citationStatus = 404;
    await pumpBackend(tester, backend);
    await tapNav(tester, 'AI Teacher');
    await ask(tester, question);
    await tapVisible(tester, find.text('Open page D-7'));
    expect(find.text('This source is no longer available'), findsOneWidget);
    expect(find.textContaining('matches this page'), findsNothing);
  });

  testWidgets('a canonical record that disagrees with the answer is refused', (
    tester,
  ) async {
    final backend = WidgetBackend()
      ..canonical = (c) => {...c, 'source_chunk_id': 'another-chunk'};
    await pumpBackend(tester, backend);
    await tapNav(tester, 'AI Teacher');
    await ask(tester, question);
    await tapVisible(tester, find.text('Open page D-7'));
    expect(
      find.text(
        'This quote does not match the page text, so nothing is highlighted.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('an unsupported question abstains, with no sources', (
    tester,
  ) async {
    final backend = WidgetBackend();
    await pumpBackend(tester, backend);
    await tapNav(tester, 'AI Teacher');
    await ask(tester, 'Why is the sky blue?');
    expect(find.text('Sources'), findsNothing);
    expect(find.textContaining('Open page'), findsNothing);
  });

  testWidgets(
    'Stop, then Try again, loads the same turn: one POST, same key, resumed stream',
    (tester) async {
      final backend = WidgetBackend()..hold = Completer<void>();
      await pumpBackend(tester, backend);
      await tapNav(tester, 'AI Teacher');
      await tester.enterText(find.byType(TextField), question);
      await tester.pump();
      await tester.tap(find.byTooltip('Send question'));
      await tester.tap(find.byTooltip('Send question'), warnIfMissed: false);
      await tester.pump();
      await tester.pump();
      expect(find.text('Stop'), findsOneWidget);
      // Switching tabs keeps the running turn.
      await tapNav(tester, 'Learn');
      await tapNav(tester, 'AI Teacher');
      await tapVisible(tester, find.text('Stop'));
      expect(find.text('Stopped'), findsOneWidget);

      backend.hold!.complete();
      backend.hold = null;
      await tapVisible(tester, find.text('Try again'));
      expect(find.text('From 2 pages of the book'), findsOneWidget);
      expect(
        backend.turnKeys,
        hasLength(1),
        reason: 'double tap, stop and retry',
      );
    },
  );

  testWidgets('a lost connection keeps the question; Try again resumes it', (
    tester,
  ) async {
    final backend = WidgetBackend()..eventFailures = 1;
    await pumpBackend(tester, backend);
    await tapNav(tester, 'AI Teacher');
    await ask(tester, question);
    expect(find.text('You seem to be offline'), findsOneWidget);
    await tapVisible(tester, find.text('Try again'));
    expect(find.text('From 2 pages of the book'), findsOneWidget);
    expect(backend.turnKeys, hasLength(1));
  });

  testWidgets('Phase 0D 18: Try again re-requests the failed book lookup', (
    tester,
  ) async {
    final backend = WidgetBackend()..bookFailures = 1;
    await pumpBackend(tester, backend);
    expect(
      find.text('This service is temporarily unavailable.'),
      findsOneWidget,
    );
    await tapVisible(tester, find.text('Try again'));
    expect(
      backend.requests.where((o) => o.uri.path == '/v1/catalog/books'),
      hasLength(2),
    );
    expect(find.textContaining('Water changes'), findsWidgets);
  });

  testWidgets(
    'switching account: the next learner sees none of the previous one',
    (tester) async {
      final backend = WidgetBackend();
      final auth = await pumpBackend(tester, backend);
      await tapNav(tester, 'AI Teacher');
      await ask(tester, question);
      await tester.enterText(find.byType(TextField), 'A private follow-up');
      await tester.pump();
      final store = ProviderScope.containerOf(
        tester.element(find.byType(AdhyayApp)),
      ).read(sharedPreferencesProvider);
      expect(store.getKeys(), contains('private.uid-a@example.test.catalogue'));

      await tapVisible(tester, find.byTooltip('Profile and settings'));
      await tapVisible(tester, find.text('Sign out'));
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(
        store.getKeys().where((k) => k.contains('uid-a@example.test')),
        isEmpty,
        reason: 'sign-out deletes the learner\'s saved state',
      );

      await auth.signIn('b@example.test', 'secret-pass');
      await tester.pumpAndSettle();
      expect(find.text('Choose your class'), findsOneWidget);
      await tapNav(tester, 'AI Teacher');
      expect(find.text('A private follow-up'), findsNothing);
      expect(find.text(question), findsNothing);
      expect(find.text('From 2 pages of the book'), findsNothing);
    },
  );
}
