// The rights-enforcement matrix: how each failure is classified, and whether a downloaded
// copy may be read because of it. Only "no HTTP response at all" may fall back to the copy;
// every response from the server is its answer. Self-authored demonstration book only.
import 'dart:io';

import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/content/offline_library.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../core/backend_contract_test.dart' show json;
import '../features/offline_reading_test.dart' show Catalogue, download, aware;

late Directory tmp;

Future<ResponseBody> Function(RequestOptions) status(
  int code,
  String? envelope,
) =>
    (o) async => envelope == null
    ? ResponseBody.fromString(
        '<html>$code</html>',
        code,
        headers: {
          Headers.contentTypeHeader: ['text/html'],
        },
      )
    : json({
        'status': 'error',
        'request_id': 'r',
        'error': {'code': envelope, 'retryable': code >= 500},
      }, code);

Future<ResponseBody> Function(RequestOptions) thrown(
  DioExceptionType type, [
  Object? error,
]) =>
    (o) async =>
        throw DioException(requestOptions: o, type: type, error: error);

void main() {
  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('adhyay-rights-');
  });
  tearDown(() async {
    if (tmp.existsSync()) await tmp.delete(recursive: true);
  });

  final cases = <(String, Future<ResponseBody> Function(RequestOptions), bool)>[
    ('401 unauthenticated', status(401, 'unauthenticated'), false),
    ('403 forbidden', status(403, 'forbidden'), false),
    ('500 internal_error', status(500, 'internal_error'), false),
    ('500 without an envelope', status(500, null), false),
    (
      '503 dependency_unavailable',
      status(503, 'dependency_unavailable'),
      false,
    ),
    ('504 timeout sent by the server', status(504, 'timeout'), false),
    ('504 from a proxy, no envelope', status(504, null), false),
    ('connection refused', thrown(DioExceptionType.connectionError), true),
    (
      'name lookup failed (DNS)',
      thrown(
        DioExceptionType.unknown,
        const SocketException('Failed host lookup: api.example.test'),
      ),
      true,
    ),
    (
      'client-side receive timeout',
      thrown(DioExceptionType.receiveTimeout),
      true,
    ),
    (
      'client-side connect timeout',
      thrown(DioExceptionType.connectionTimeout),
      true,
    ),
  ];

  group('classification and the downloaded copy', () {
    for (final (name, failure, unreachable) in cases) {
      test(
        '$name: ${unreachable ? 'copy may be read' : 'copy never read'}',
        () async {
          final library = OfflineLibrary(tmp);
          final server = Catalogue();
          await download(library, server);
          server.failure = failure;
          final repo = aware(server, library);
          Object? error;
          try {
            final page = await repo.page('demo-r1-page-0', 'demo-water-r1');
            expect(
              unreachable,
              isTrue,
              reason: 'served ${page.id} from the copy',
            );
          } on ApiException catch (e) {
            error = e;
          }
          if (unreachable) {
            expect(
              error,
              isNull,
              reason: 'offline policy: the downloaded copy is read',
            );
          } else {
            final e = error! as ApiException;
            expect(e.serverUnreachable, isFalse);
            expect(e.statusCode, isNotNull, reason: 'a response arrived');
          }
        },
      );
    }
  });

  test(
    '404 is the server\'s answer: no fallback, and the copy is withdrawn',
    () async {
      final library = OfflineLibrary(tmp);
      final server = Catalogue();
      await download(library, server);
      server.failure = status(404, 'not_found');
      await expectLater(
        aware(server, library).page('demo-r1-page-0', 'demo-water-r1'),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'not_found')),
      );
      expect(await library.entries(), isEmpty);
    },
  );

  test('a server-sent timeout code never counts as unreachable', () {
    const fromServer = ApiException(ApiErrorCode.timeout, statusCode: 504);
    const fromClient = ApiException(ApiErrorCode.timeout);
    expect(fromServer.serverUnreachable, isFalse);
    expect(fromClient.serverUnreachable, isTrue);
  });
}
