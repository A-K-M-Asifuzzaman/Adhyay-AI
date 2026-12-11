// Phase 0F F02: a redirect must never carry the bearer anywhere. Real loopback HTTP
// servers stand in for the trusted API and the untrusted destinations; the client is the
// app's own apiClientProvider, not a hand-built Dio.
import 'dart:io';

import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/settings/settings.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart' show FakeAuthGateway;

/// flutter_test blocks real HTTP by default; these tests need actual sockets.
class RealHttp extends HttpOverrides {}

/// Resolves every host (e.g. `api.adhyay.test`, `sub.api.adhyay.test`) to one loopback
/// port, so subdomain redirects run over real sockets without DNS.
class LoopbackHosts extends HttpOverrides {
  LoopbackHosts(this.port);
  final int port;

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..findProxy = ((_) => 'DIRECT')
        ..connectionFactory = (uri, host, p) =>
            Socket.startConnect(InternetAddress.loopbackIPv4, port);
}

const envelope = '{"status":"mock","request_id":"rid","data":{"items":[]}}';

/// Every request a server received: path and the Authorization header it carried.
class Server {
  Server._(this.http);
  final HttpServer http;
  final seen = <(String, String?)>[];

  static Future<Server> start(
    Future<void> Function(HttpRequest r, Server self) handle,
  ) async {
    final s = Server._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
    s.http.listen((r) async {
      s.seen.add((
        r.uri.path,
        r.headers.value(HttpHeaders.authorizationHeader),
      ));
      await handle(r, s);
      await r.response.close();
    });
    return s;
  }

  int get port => http.port;
  Future<void> close() => http.close(force: true);
}

Future<void> capture(HttpRequest r, Server _) async {
  r.response.headers.contentType = ContentType.json;
  r.response.write(envelope);
}

/// The app's API client for a signed-in learner, against [baseUrl].
Future<ApiClient> appClient(String baseUrl) async {
  SharedPreferences.setMockInitialValues({});
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(
        await SharedPreferences.getInstance(),
      ),
      usesApiProvider.overrideWithValue(true),
      authGatewayProvider.overrideWithValue(
        FakeAuthGateway(signedInAs: 'a@example.test'),
      ),
      apiBaseUrlProvider.overrideWithValue(baseUrl),
    ],
  );
  addTearDown(container.dispose);
  container.listen(authUserProvider, (_, _) {});
  await container.read(authUserProvider.future);
  return container.read(apiClientProvider);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a normal authenticated request still carries the bearer', () async {
    await HttpOverrides.runWithHttpOverrides(() async {
      final api = await Server.start(capture);
      addTearDown(api.close);
      final client = await appClient('http://127.0.0.1:${api.port}');
      await client.get('/v1/catalog/books', (x) => x);
      expect(api.seen.single.$2, startsWith('Bearer token-uid-a@example.test'));
    }, RealHttp());
  });

  for (final status in [301, 302, 303, 307, 308]) {
    test(
      '$status to another origin: the destination receives nothing',
      () async {
        await HttpOverrides.runWithHttpOverrides(() async {
          final elsewhere = await Server.start(capture);
          final api = await Server.start((r, _) async {
            r.response.statusCode = status;
            r.response.headers.set(
              'location',
              'http://127.0.0.1:${elsewhere.port}/capture',
            );
          });
          addTearDown(() async {
            await api.close();
            await elsewhere.close();
          });
          final client = await appClient('http://127.0.0.1:${api.port}');
          await expectLater(
            client.get('/v1/catalog/books', (x) => x),
            throwsA(isA<ApiException>()),
          );
          expect(elsewhere.seen, isEmpty, reason: 'redirect was followed');
          expect(
            api.seen.single.$2,
            isNotNull,
            reason: 'the API itself was asked',
          );
        }, RealHttp());
      },
    );
  }

  test(
    'the audit case: a subdomain redirect on the same port receives nothing',
    () async {
      final server = await Server.start((r, self) async {
        if (r.uri.path == '/capture') return capture(r, self);
        r.response.statusCode = 302;
        r.response.headers.set(
          'location',
          'http://sub.api.adhyay.test:${r.connectionInfo!.localPort}/capture',
        );
      });
      addTearDown(server.close);
      await HttpOverrides.runWithHttpOverrides(() async {
        final client = await appClient('http://api.adhyay.test:${server.port}');
        await expectLater(
          client.get('/v1/catalog/books', (x) => x),
          throwsA(isA<ApiException>()),
        );
      }, LoopbackHosts(server.port));
      expect(server.seen.map((s) => s.$1), ['/v1/catalog/books']);
    },
  );

  test(
    'a Dio built without the app settings still never follows a redirect with a bearer',
    () async {
      // The audit's construction: default Dio (redirects on) plus only the interceptor.
      await HttpOverrides.runWithHttpOverrides(() async {
        final elsewhere = await Server.start(capture);
        final api = await Server.start((r, self) async {
          r.response.statusCode = 302;
          r.response.headers.set(
            'location',
            'http://127.0.0.1:${elsewhere.port}/capture',
          );
        });
        addTearDown(() async {
          await api.close();
          await elsewhere.close();
        });
        final d = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:${api.port}'));
        d.interceptors.add(
          AuthInterceptor(
            d,
            owner: 'a',
            currentOwner: () => 'a',
            token: ({bool forceRefresh = false}) async =>
                (uid: 'a', token: 't'),
          ),
        );
        addTearDown(() => d.close(force: true));
        await expectLater(
          ApiClient(d).get('/v1/catalog/books', (x) => x),
          throwsA(isA<ApiException>()),
        );
        expect(elsewhere.seen, isEmpty);
      }, RealHttp());
    },
  );

  test(
    'same-origin redirects are refused too (the API never redirects)',
    () async {
      await HttpOverrides.runWithHttpOverrides(() async {
        final api = await Server.start((r, self) async {
          if (r.uri.path == '/v1/elsewhere') return capture(r, self);
          r.response.statusCode = 307;
          r.response.headers.set('location', '/v1/elsewhere');
        });
        addTearDown(api.close);
        final client = await appClient('http://127.0.0.1:${api.port}');
        await expectLater(
          client.get('/v1/catalog/books', (x) => x),
          throwsA(isA<ApiException>()),
        );
        expect(api.seen.map((s) => s.$1), ['/v1/catalog/books']);
      }, RealHttp());
    },
  );

  test(
    'PDF and event-stream requests do not follow redirects either',
    () async {
      await HttpOverrides.runWithHttpOverrides(() async {
        final elsewhere = await Server.start(capture);
        final api = await Server.start((r, _) async {
          r.response.statusCode = 302;
          r.response.headers.set(
            'location',
            'http://127.0.0.1:${elsewhere.port}/capture',
          );
        });
        addTearDown(() async {
          await api.close();
          await elsewhere.close();
        });
        final client = await appClient('http://127.0.0.1:${api.port}');
        await expectLater(
          client.getBytes('/v1/catalog/books/demo-water/source.pdf'),
          throwsA(isA<ApiException>()),
        );
        await expectLater(
          client.events('/v1/tutor/turns/t/events').toList(),
          throwsA(isA<ApiException>()),
        );
        expect(elsewhere.seen, isEmpty);
      }, RealHttp());
    },
  );

  test(
    'an absolute URL to another host gets no bearer, even if a caller set one',
    () async {
      await HttpOverrides.runWithHttpOverrides(() async {
        final api = await Server.start(capture);
        final elsewhere = await Server.start(capture);
        addTearDown(() async {
          await api.close();
          await elsewhere.close();
        });
        final client = await appClient('http://127.0.0.1:${api.port}');
        await client.post(
          'http://127.0.0.1:${elsewhere.port}/v1/collect',
          {},
          (x) => x,
          headers: {'Authorization': 'Bearer smuggled'},
        );
        expect(elsewhere.seen.single.$2, isNull);
      }, RealHttp());
    },
  );
}
