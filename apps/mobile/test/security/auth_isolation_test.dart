// Phase 0F F01: a token, refresh or response belonging to one learner must never serve
// another. Races are driven by completers (barriers), never by sleeps.
import 'dart:async';

import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/settings/settings.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_client_test.dart' show FakeAdapter;
import '../core/backend_contract_test.dart' show json, raw, unauthenticated;
import '../helpers.dart' show FakeAuthGateway;

/// Records every request that reaches the network, with the bearer it carried.
class Wire {
  final sent = <String>[];
  Future<ResponseBody> Function(RequestOptions o)? respond;

  Future<ResponseBody> handle(RequestOptions o) async {
    sent.add(o.headers['Authorization'] as String? ?? 'none');
    return respond?.call(o) ?? json(raw('books'));
  }
}

/// A client bound to [owner]; [user] says who is signed in now and whose token the token
/// source issues (as Firebase does: it only ever has the current user's token).
({ApiClient api, Wire wire}) client({
  required String owner,
  required String Function() user,
  Future<String> Function({bool forceRefresh})? token,
}) {
  final wire = Wire();
  final d = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000'))
    ..httpClientAdapter = FakeAdapter(wire.handle);
  d.interceptors.add(
    AuthInterceptor(
      d,
      owner: owner,
      currentOwner: user,
      token: ({bool forceRefresh = false}) async {
        final who = user();
        final t = token == null
            ? '$who-${forceRefresh ? 'fresh' : 'initial'}'
            : await token(forceRefresh: forceRefresh);
        return (uid: who, token: t);
      },
    ),
  );
  return (api: ApiClient(d), wire: wire);
}

Matcher get isUnauthenticated => throwsA(
  isA<ApiException>().having((e) => e.code, 'code', 'unauthenticated'),
);

Future<ResponseBody> onlyFresh(RequestOptions o) async =>
    '${o.headers['Authorization']}'.endsWith('-fresh')
    ? json(raw('books'))
    : json(unauthenticated, 401);

void main() {
  group('the interceptor serves one account only', () {
    test('A refreshed token is never used once B is signed in', () async {
      var user = 'A';
      final c = client(owner: 'A', user: () => user);
      c.wire.respond = onlyFresh;
      await c.api.get(
        '/v1/catalog/books',
        (x) => x,
      ); // A refreshes: A-fresh cached.
      expect(c.wire.sent, ['Bearer A-initial', 'Bearer A-fresh']);
      user = 'B';
      final before = c.wire.sent.length;
      await expectLater(
        c.api.get('/v1/catalog/books', (x) => x),
        isUnauthenticated,
      );
      expect(
        c.wire.sent.length,
        before,
        reason: 'nothing leaves after the switch',
      );
    });

    test(
      'a refresh that finishes after the switch never authorises a request',
      () async {
        var user = 'A';
        final refresh = Completer<String>();
        final refreshing = Completer<void>();
        final c = client(
          owner: 'A',
          user: () => user,
          token: ({bool forceRefresh = false}) async {
            if (!forceRefresh) return 'A-initial';
            refreshing.complete();
            return refresh.future;
          },
        );
        c.wire.respond = onlyFresh;
        final pending = c.api.get('/v1/catalog/books', (x) => x);
        await refreshing
            .future; // A's request got a 401 and is waiting for its refresh.
        user = 'B';
        refresh.complete('A-fresh');
        await expectLater(pending, isUnauthenticated);
        expect(c.wire.sent, [
          'Bearer A-initial',
        ], reason: 'the retry is never sent');
      },
    );

    test(
      'a token issued for a different account is refused, not sent',
      () async {
        final wire = Wire();
        final d = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000'))
          ..httpClientAdapter = FakeAdapter(wire.handle);
        d.interceptors.add(
          AuthInterceptor(
            d,
            owner: 'A',
            currentOwner: () => 'A',
            token: ({bool forceRefresh = false}) async =>
                (uid: 'B', token: 'B-token'),
          ),
        );
        await expectLater(
          ApiClient(d).get('/v1/catalog/books', (x) => x),
          isUnauthenticated,
        );
        expect(wire.sent, isEmpty);
      },
    );

    test(
      'the account changing while its token is fetched stops the request',
      () async {
        var user = 'A';
        final issue = Completer<String>();
        final asked = Completer<void>();
        final c = client(
          owner: 'A',
          user: () => user,
          token: ({bool forceRefresh = false}) {
            asked.complete();
            return issue.future;
          },
        );
        final pending = c.api.post('/v1/tutor/sessions', {}, (x) => x);
        await asked.future; // A's token is being fetched now.
        user = 'B';
        issue.complete('A-initial');
        await expectLater(pending, isUnauthenticated);
        expect(
          c.wire.sent,
          isEmpty,
          reason: 'a write never leaves for the wrong learner',
        );
      },
    );

    test(
      'a response arriving after the switch is dropped, not delivered',
      () async {
        var user = 'A';
        final reply = Completer<void>();
        final c = client(owner: 'A', user: () => user);
        c.wire.respond = (o) async {
          await reply.future;
          return json(raw('books'));
        };
        final pending = c.api.get('/v1/catalog/books', (x) => x);
        await pumpEventQueue();
        expect(c.wire.sent, ['Bearer A-initial']);
        user = 'B';
        reply.complete();
        await expectLater(pending, isUnauthenticated);
      },
    );

    test('no account: nothing is sent', () async {
      final c = client(owner: 'A', user: () => '');
      await expectLater(
        c.api.get('/v1/catalog/books', (x) => x),
        isUnauthenticated,
      );
      expect(c.wire.sent, isEmpty);
    });

    test(
      'same-account 401s held inside one refresh share it (barrier)',
      () async {
        var refreshes = 0;
        final release = Completer<String>();
        var rejected = 0;
        final allRejected = Completer<void>();
        final c = client(
          owner: 'A',
          user: () => 'A',
          token: ({bool forceRefresh = false}) async {
            if (!forceRefresh) return 'A-initial';
            refreshes++;
            return release.future;
          },
        );
        c.wire.respond = (o) async {
          if (o.headers['Authorization'] == 'Bearer A-fresh') {
            return json(raw('books'));
          }
          if (++rejected == 5) allRejected.complete();
          return json(unauthenticated, 401);
        };
        final all = Future.wait([
          for (var i = 0; i < 5; i++) c.api.get('/v1/catalog/books', (x) => x),
        ]);
        await allRejected.future;
        await pumpEventQueue(); // Every 401 is now inside the interceptor's refresh path.
        release.complete('A-fresh');
        expect(await all, hasLength(5));
        expect(refreshes, 1);
      },
    );
  });

  group('the app client is rebuilt per account', () {
    late FakeAuthGateway auth;
    late Wire wire;
    late ProviderContainer container;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      auth = FakeAuthGateway(signedInAs: 'a@example.test');
      wire = Wire();
      container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(
            await SharedPreferences.getInstance(),
          ),
          usesApiProvider.overrideWithValue(true),
          authGatewayProvider.overrideWithValue(auth),
          httpAdapterProvider.overrideWithValue(FakeAdapter(wire.handle)),
        ],
      );
      container.listen(authUserProvider, (_, _) {});
      await container.read(authUserProvider.future);
    });
    tearDown(() => container.dispose());

    Future<void> settle() async {
      await pumpEventQueue();
    }

    test(
      'sign out A, sign in B: B never carries A token; A request is cut',
      () async {
        final reply = Completer<void>();
        wire.respond = (o) async {
          await reply.future;
          return json(raw('books'));
        };
        final clientA = container.read(apiClientProvider);
        final pendingA = clientA.get('/v1/catalog/books', (x) => x);
        await settle();
        expect(wire.sent, ['Bearer token-uid-a@example.test-0']);

        await auth.signOut();
        await settle();
        await auth.signIn('b@example.test', 'pw');
        await settle();
        reply.complete();
        await expectLater(pendingA, throwsA(isA<ApiException>()));

        wire.respond = null;
        final clientB = container.read(apiClientProvider);
        expect(identical(clientA, clientB), isFalse);
        await clientB.get('/v1/catalog/books', (x) => x);
        expect(wire.sent.last, 'Bearer token-uid-b@example.test-0');
        expect(
          wire.sent.where((t) => t.contains('uid-a')),
          hasLength(1),
          reason: 'only the request sent while A was signed in',
        );
      },
    );

    test('repeated A/B/A switches with refreshes never mix tokens', () async {
      wire.respond = (o) async {
        final t = '${o.headers['Authorization']}';
        // Each account's first token is "expired"; its refreshed token works.
        return t.endsWith('-0')
            ? json(unauthenticated, 401)
            : json(raw('books'));
      };
      for (final who in ['b', 'a', 'b', 'a']) {
        await auth.signOut();
        await settle();
        await auth.signIn('$who@example.test', 'pw');
        await settle();
        final start = wire.sent.length;
        await container
            .read(apiClientProvider)
            .get('/v1/catalog/books', (x) => x);
        expect(
          wire.sent.skip(start).every((t) => t.contains('uid-$who@')),
          isTrue,
          reason: '${wire.sent.skip(start)}',
        );
      }
    });

    test(
      'concurrent requests during a switch: none goes out with the wrong token',
      () async {
        final reply = Completer<void>();
        wire.respond = (o) async {
          await reply.future;
          return json(raw('books'));
        };
        final client = container.read(apiClientProvider);
        final pending = [
          for (var i = 0; i < 4; i++)
            client
                .get('/v1/catalog/books', (x) => x)
                .then<Object?>((v) => v, onError: (Object e) => e),
        ];
        await settle();
        await auth.signOut();
        await auth.signIn('b@example.test', 'pw');
        await settle();
        reply.complete();
        for (final r in await Future.wait(pending)) {
          expect(
            r,
            isA<ApiException>(),
            reason: 'A results never arrive for B',
          );
        }
        expect(wire.sent.every((t) => t.contains('uid-a')), isTrue);
      },
    );
  });
}
