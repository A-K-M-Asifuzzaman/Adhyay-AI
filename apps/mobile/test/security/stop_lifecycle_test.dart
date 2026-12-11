// Phase 0F F04: what Stop does at each point of a question's life. The real controller,
// repository, client provider and interceptor run over a gated in-process transport;
// assertions are about what reached the transport, not only what the screen shows.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/settings/settings.dart';
import 'package:adhyay/features/tutor/application/teacher_controller.dart';
import 'package:adhyay/features/tutor/data/tutor_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_client_test.dart' show FakeAdapter;
import '../core/backend_contract_test.dart'
    show events, frames, json, raw, scope;
import '../helpers.dart' show FakeAuthGateway;

const question = 'Describe the two changes of state.';

/// The server side: records what arrived and can hold each step open.
class Transport {
  final arrived = <RequestOptions>[];
  Completer<void>? sessionGate;
  Completer<void>? turnGate;
  Completer<void>? eventsGate;
  int turnFailures = 0;
  int eventFailures = 0;

  /// When set, the event stream is fed by the test frame by frame.
  StreamController<List<int>>? live;

  List<RequestOptions> get turns => [
    for (final o in arrived)
      if (o.method == 'POST' && o.uri.path.endsWith('/turns')) o,
  ];
  List<RequestOptions> get sessions => [
    for (final o in arrived)
      if (o.uri.path == '/v1/tutor/sessions') o,
  ];

  Future<ResponseBody> handle(RequestOptions o) async {
    arrived.add(o);
    if (o.uri.path == '/v1/tutor/sessions') {
      await sessionGate?.future;
      return json(raw('session'), 201);
    }
    if (o.uri.path.endsWith('/turns')) {
      await turnGate?.future;
      if (turnFailures-- > 0) {
        // The server committed the turn but the response was lost on the way back.
        throw DioException(
          requestOptions: o,
          type: DioExceptionType.connectionError,
        );
      }
      return json(raw('turn-grounded'), 202);
    }
    await eventsGate?.future;
    if (eventFailures-- > 0) {
      throw DioException(
        requestOptions: o,
        type: DioExceptionType.connectionError,
      );
    }
    if (live case final stream?) {
      return ResponseBody(stream.stream.map(Uint8List.fromList), 200);
    }
    final after = int.tryParse('${o.headers['Last-Event-ID'] ?? 0}') ?? 0;
    return ResponseBody.fromString(
      frames(events('grounded').where((e) => (e['sequence']! as int) > after)),
      200,
    );
  }
}

void main() {
  late FakeAuthGateway auth;
  late Transport server;
  late ProviderContainer container;

  TeacherController teacher() => container.read(teacherProvider.notifier);
  TurnState turn() => container.read(teacherProvider).turn;

  Future<void> settle() => pumpEventQueue(times: 50);

  void send([String text = question]) {
    teacher()
      ..setDraft(text)
      ..send(scope);
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    auth = FakeAuthGateway(signedInAs: 'a@example.test');
    server = Transport();
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
        usesApiProvider.overrideWithValue(true),
        authGatewayProvider.overrideWithValue(auth),
        httpAdapterProvider.overrideWithValue(FakeAdapter(server.handle)),
      ],
    );
    container.listen(authUserProvider, (_, _) {});
    container.listen(teacherProvider, (_, _) {});
    await container.read(authUserProvider.future);
  });
  tearDown(() => container.dispose());

  void expectStopped({required bool dispatched, required bool saved}) {
    final state = turn();
    expect(state, isA<TurnFailed>());
    final failed = state as TurnFailed;
    expect((failed.error as ApiException).code, ApiErrorCode.cancelled);
    expect(failed.attempt.turnDispatched, dispatched, reason: 'dispatched');
    expect(failed.attempt.eventsPath != null, saved, reason: 'accepted');
  }

  test(
    '1. Stop while the auth token is being fetched: nothing is sent',
    () async {
      auth.tokenGate = Completer<void>();
      send();
      await settle();
      teacher().cancel();
      auth.tokenGate!.complete();
      await settle();
      expect(server.arrived, isEmpty);
      expectStopped(dispatched: false, saved: false);
    },
  );

  test(
    '2. Stop while the session is being created: the question is never sent',
    () async {
      server.sessionGate = Completer<void>();
      send();
      await settle();
      expect(server.sessions, hasLength(1));
      teacher().cancel();
      server.sessionGate!.complete();
      await settle();
      expect(server.turns, isEmpty);
      expectStopped(dispatched: false, saved: false);
    },
  );

  test('3. Stop in the same moment as Send: no turn is dispatched', () async {
    send(); // First question creates the session.
    await settle();
    expect(turn(), isA<TurnAnswered>());
    send('What is condensation?');
    teacher().cancel();
    await settle();
    expect(server.turns, hasLength(1), reason: 'only the first question');
    expectStopped(dispatched: false, saved: false);
  });

  test(
    '4. Stop after the server accepted: no late answer, Retry shows the saved one',
    () async {
      server.eventsGate = Completer<void>();
      send();
      await settle();
      expect(server.turns, hasLength(1));
      teacher().cancel();
      server.eventsGate!.complete();
      server.eventsGate = null;
      await settle();
      expectStopped(dispatched: true, saved: true);
      teacher().retry();
      await settle();
      expect(turn(), isA<TurnAnswered>());
      expect(server.turns, hasLength(1), reason: 'never posted again');
    },
  );

  test('5. Stop during streaming: later frames are never shown', () async {
    server.live = StreamController<List<int>>();
    send();
    await settle();
    final log = events('grounded');
    server.live!.add(utf8.encode(frames(log.take(6))));
    await settle();
    expect(turn(), isA<TurnSending>());
    teacher().cancel();
    server.live!.add(utf8.encode(frames(log.skip(6))));
    await server.live!.close();
    await settle();
    expectStopped(dispatched: true, saved: true);
  });

  test('6. Stop, then a new question: one turn, with a new key', () async {
    auth.tokenGate = Completer<void>();
    send();
    await settle();
    teacher().cancel();
    final stopped = (turn() as TurnFailed).attempt.turnKey;
    auth.tokenGate!.complete();
    auth.tokenGate = null;
    send('What is condensation?');
    await settle();
    expect(turn(), isA<TurnAnswered>());
    expect(server.turns, hasLength(1));
    expect(server.turns.single.headers['Idempotency-Key'], isNot(stopped));
  });

  test(
    '7. Stop, then sign out: the learner state is cleared, nothing more is sent',
    () async {
      server.eventsGate = Completer<void>();
      send();
      await settle();
      teacher().cancel();
      final before = server.arrived.length;
      await auth.signOut();
      await settle();
      server.eventsGate!.complete();
      await settle();
      expect(turn(), isA<TurnIdle>());
      expect(server.arrived.length, before);
    },
  );

  test(
    '8. Stop, then B signs in: B sees nothing of A, A sends nothing more',
    () async {
      server.eventsGate = Completer<void>();
      send();
      await settle();
      teacher().cancel();
      final before = server.arrived.length;
      await auth.signOut();
      await auth.signIn('b@example.test', 'pw');
      await settle();
      server.eventsGate!.complete();
      await settle();
      expect(turn(), isA<TurnIdle>());
      expect(container.read(teacherProvider).draft, isEmpty);
      expect(server.arrived.length, before);
    },
  );

  test(
    'a running question when the account changes: never completes for B',
    () async {
      server.eventsGate = Completer<void>();
      send();
      await settle();
      await auth.signOut();
      await auth.signIn('b@example.test', 'pw');
      await settle();
      server.eventsGate!.complete();
      await settle();
      expect(turn(), isA<TurnIdle>());
      expect(
        server.arrived.every(
          (o) => '${o.headers['Authorization']}'.contains('uid-a@'),
        ),
        isTrue,
      );
    },
  );

  test(
    '9. Lost connection, then Stop during the retry: still one turn',
    () async {
      server.eventFailures = 1;
      send();
      await settle();
      expect((turn() as TurnFailed).error, isA<ApiException>());
      server.eventsGate = Completer<void>();
      teacher().retry();
      await settle();
      teacher().cancel();
      server.eventsGate!.complete();
      server.eventsGate = null;
      await settle();
      expectStopped(dispatched: true, saved: true);
      teacher().retry();
      await settle();
      expect(turn(), isA<TurnAnswered>());
      expect(server.turns, hasLength(1));
    },
  );

  test(
    'the audit probe: cancelling only the subscription during session creation',
    () async {
      // Phase 0F's exact scenario at the repository level: no controller involved.
      server.sessionGate = Completer<void>();
      final subscription = container
          .read(tutorRepositoryProvider)
          .ask(TutorAttempt(question: question, scope: scope))
          .listen((_) {}, onError: (Object _) {});
      await settle();
      expect(server.sessions, hasLength(1));
      final cancelling = subscription.cancel();
      server.sessionGate!.complete();
      await cancelling;
      await settle();
      expect(server.turns, isEmpty);
    },
  );

  test(
    '10. A POST whose response was lost is retried with the same key',
    () async {
      server.turnFailures = 1;
      send();
      await settle();
      expect(turn(), isA<TurnFailed>());
      teacher().retry();
      await settle();
      expect(turn(), isA<TurnAnswered>());
      final keys = server.turns
          .map((o) => o.headers['Idempotency-Key'])
          .toSet();
      expect(server.turns, hasLength(2));
      expect(keys, hasLength(1), reason: 'the server sees one action, twice');
    },
  );
}
