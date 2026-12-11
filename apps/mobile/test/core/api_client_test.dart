import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:adhyay/core/api/api_client.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Contract fixtures shared with the backend (repo root `contracts/examples`).
final examples = Directory('../../contracts/examples');

Map<String, Object?> fixture(String name) =>
    jsonDecode(File('${examples.path}/$name').readAsStringSync())
        as Map<String, Object?>;

class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? _,
    Future<void>? _,
  ) => handler(options);

  @override
  void close({bool force = false}) {}
}

ApiClient clientReturning(Object body, int status) {
  final dio = Dio(BaseOptions(baseUrl: 'http://test'))
    ..httpClientAdapter = FakeAdapter(
      (_) async => ResponseBody.fromString(
        body is String ? body : jsonEncode(body),
        status,
        headers: {
          Headers.contentTypeHeader: [
            body is String ? 'text/html' : Headers.jsonContentType,
          ],
        },
      ),
    );
  return ApiClient(dio);
}

ApiClient clientThrowing(DioExceptionType type) {
  final dio = Dio(BaseOptions(baseUrl: 'http://test'))
    ..httpClientAdapter = FakeAdapter(
      (options) async =>
          throw DioException(requestOptions: options, type: type),
    );
  return ApiClient(dio);
}

const statusFor = {
  'unauthenticated': 401,
  'forbidden': 403,
  'not_found': 404,
  'conflict': 409,
  'version_mismatch': 409,
  'validation_error': 422,
  'quota_exceeded': 429,
  'internal_error': 500,
  'capability_disabled': 503,
  'dependency_unavailable': 503,
  'timeout': 504,
};

void main() {
  test('fixture directory is reachable from the Flutter package', () {
    expect(examples.existsSync(), isTrue, reason: 'run tests from apps/mobile');
  });

  group('every contract error fixture maps to a typed ApiException', () {
    final files = examples.listSync().whereType<File>().where(
      (f) => f.uri.pathSegments.last.startsWith('error-'),
    );
    for (final file in files) {
      final name = file.uri.pathSegments.last;
      test(name, () async {
        final body = fixture(name);
        final error = body['error'] as Map<String, Object?>;
        final status = statusFor[error['code']]!;
        await expectLater(
          clientReturning(body, status).get('/v1/me', (d) => d),
          throwsA(
            isA<ApiException>()
                .having((e) => e.code, 'code', error['code'])
                .having((e) => e.retryable, 'retryable', error['retryable'])
                .having((e) => e.statusCode, 'status', status)
                .having((e) => e.requestId, 'requestId', body['request_id']),
          ),
        );
      });
    }
  });

  test(
    'success envelope is decoded and mock data stays flagged as mock',
    () async {
      final envelope = await clientReturning(fixture('grades.json'), 200).get(
        '/v1/catalog/grades',
        (data) => ((data as Map)['items'] as List).length,
      );
      expect(envelope.data, 5);
      expect(envelope.isMock, isTrue);
      expect(envelope.requestId, '00000000-0000-4000-8000-000000000001');
    },
  );

  test('malformed success bodies are rejected, not guessed at', () async {
    for (final body in [
      <String, Object?>{},
      {'status': 'live', 'data': 1},
      'not json',
    ]) {
      await expectLater(
        clientReturning(body, 200).get('/x', (d) => d),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            ApiErrorCode.badResponse,
          ),
        ),
      );
    }
  });

  test('non-envelope server failures become bad_response', () async {
    await expectLater(
      clientReturning('<html>proxy error</html>', 502).get('/x', (d) => d),
      throwsA(
        isA<ApiException>()
            .having((e) => e.code, 'code', ApiErrorCode.badResponse)
            .having((e) => e.statusCode, 'status', 502),
      ),
    );
  });

  test('transport failures are retryable network/timeout errors', () async {
    await expectLater(
      clientThrowing(DioExceptionType.connectionError).health(),
      throwsA(
        isA<ApiException>().having((e) => e.code, 'code', ApiErrorCode.network),
      ),
    );
    for (final type in [
      DioExceptionType.connectionTimeout,
      DioExceptionType.receiveTimeout,
    ]) {
      await expectLater(
        clientThrowing(type).health(),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', ApiErrorCode.timeout)
              .having((e) => e.retryable, 'retryable', true),
        ),
      );
    }
  });

  test(
    'a connection dropped mid-request is a retryable network error',
    () async {
      for (final cause in [
        const HttpException(
          'Connection closed before full header was received',
        ),
        const SocketException('Connection reset by peer'),
      ]) {
        final dio = Dio(BaseOptions(baseUrl: 'http://test'))
          ..httpClientAdapter = FakeAdapter(
            (o) async => throw DioException(requestOptions: o, error: cause),
          );
        await expectLater(
          ApiClient(dio).get('/x', (d) => d),
          throwsA(
            isA<ApiException>()
                .having((e) => e.code, 'code', ApiErrorCode.network)
                .having((e) => e.retryable, 'retryable', isTrue),
          ),
        );
      }
    },
  );

  test('health reads the live service probe', () async {
    final health = await clientReturning({
      'status': 'ok',
      'service': 'adhyay-api',
      'contract_version': '1.0.0-draft.1',
    }, 200).health();
    expect(health.ok, isTrue);
    expect(health.contractVersion, '1.0.0-draft.1');
  });
}
