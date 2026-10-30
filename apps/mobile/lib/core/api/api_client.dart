import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Contract error codes (contracts/openapi.yaml `ErrorCode`) plus client-side failures.
abstract final class ApiErrorCode {
  static const unauthenticated = 'unauthenticated';
  static const forbidden = 'forbidden';
  static const notFound = 'not_found';
  static const conflict = 'conflict';
  static const validationError = 'validation_error';
  static const quotaExceeded = 'quota_exceeded';
  static const capabilityDisabled = 'capability_disabled';
  static const dependencyUnavailable = 'dependency_unavailable';
  static const timeout = 'timeout';
  static const versionMismatch = 'version_mismatch';
  static const internalError = 'internal_error';

  // Client-side only: never sent by the server.
  static const network = 'client_network';
  static const badResponse = 'client_bad_response';
  static const notConfigured = 'client_not_configured';
}

class ApiException implements Exception {
  const ApiException(
    this.code, {
    this.retryable = false,
    this.statusCode,
    this.requestId,
  });

  final String code;
  final bool retryable;
  final int? statusCode;

  /// Server request ID, shown to users only as a support reference.
  final String? requestId;

  /// Maps transport failures and v1 error envelopes to a typed exception.
  /// Server `message` text is deliberately not surfaced: the UI shows localized copy per code.
  factory ApiException.fromDio(DioException e) {
    final response = e.response;
    final body = response?.data;
    if (body is Map && body['error'] is Map) {
      final error = body['error'] as Map;
      final code = error['code'];
      if (code is String) {
        return ApiException(
          code,
          retryable: error['retryable'] == true,
          statusCode: response?.statusCode,
          requestId: body['request_id'] as String?,
        );
      }
    }
    return switch (e.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout => const ApiException(
        ApiErrorCode.timeout,
        retryable: true,
      ),
      DioExceptionType.connectionError => const ApiException(
        ApiErrorCode.network,
        retryable: true,
      ),
      _ => ApiException(
        ApiErrorCode.badResponse,
        statusCode: response?.statusCode,
      ),
    };
  }

  @override
  String toString() => 'ApiException($code, status: $statusCode)';
}

/// A decoded v1 success envelope. `isMock` must be shown to the user, never hidden.
@immutable
class ApiEnvelope<T> {
  const ApiEnvelope({
    required this.status,
    required this.requestId,
    required this.data,
  });

  final String status;
  final String requestId;
  final T data;

  bool get isMock => status == 'mock';

  static ApiEnvelope<T> parse<T>(
    Object? json,
    T Function(Object? data) parseData,
  ) {
    if (json is! Map ||
        json['status'] is! String ||
        json['request_id'] is! String ||
        !json.containsKey('data')) {
      throw const ApiException(ApiErrorCode.badResponse);
    }
    return ApiEnvelope(
      status: json['status'] as String,
      requestId: json['request_id'] as String,
      data: parseData(json['data']),
    );
  }
}

@immutable
class ServiceHealth {
  const ServiceHealth({required this.ok, required this.contractVersion});

  final bool ok;
  final String contractVersion;
}

class ApiClient {
  ApiClient(this._dio);

  final Dio _dio;

  Future<ApiEnvelope<T>> get<T>(
    String path,
    T Function(Object? data) parseData,
  ) async {
    try {
      final response = await _dio.get<Object?>(path);
      return ApiEnvelope.parse(response.data, parseData);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<ApiEnvelope<T>> post<T>(
    String path,
    Object body,
    T Function(Object? data) parseData, {
    Map<String, String> headers = const {},
  }) async {
    try {
      final response = await _dio.post<Object?>(
        path,
        data: body,
        options: Options(headers: headers),
      );
      return ApiEnvelope.parse(response.data, parseData);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// Raw bytes, e.g. a book's source PDF.
  Future<Uint8List> getBytes(
    String path, {
    Map<String, Object?> query = const {},
  }) async {
    try {
      final response = await _dio.get<List<int>>(
        path,
        queryParameters: query,
        options: Options(
          responseType: ResponseType.bytes,
          headers: {'Accept': 'application/pdf'},
        ),
      );
      return Uint8List.fromList(response.data ?? const []);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// Server-sent events from [path]. Each yielded map is the contract event object; when the
  /// `data:` payload lacks an `event` field, the SSE `event:` line supplies it.
  Stream<Map<String, Object?>> events(String path) async* {
    final Response<ResponseBody> response;
    try {
      response = await _dio.get<ResponseBody>(
        path,
        options: Options(
          responseType: ResponseType.stream,
          headers: {'Accept': 'text/event-stream'},
        ),
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
    String? name;
    final data = StringBuffer();
    final lines = response.data!.stream
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    await for (final line in lines) {
      if (line.isEmpty) {
        if (data.isNotEmpty) {
          final decoded = jsonDecode(data.toString());
          if (decoded is! Map) {
            throw const ApiException(ApiErrorCode.badResponse);
          }
          yield {'event': ?name, ...decoded.cast<String, Object?>()};
        }
        name = null;
        data.clear();
      } else if (line.startsWith('event:')) {
        name = line.substring(6).trim();
      } else if (line.startsWith('data:')) {
        if (data.isNotEmpty) data.write('\n');
        data.write(line.substring(5).trimLeft());
      }
    }
  }

  /// Operational liveness probe (`GET /health`), outside the versioned v1 contract.
  Future<ServiceHealth> health() async {
    try {
      final response = await _dio.get<Object?>('/health');
      final body = response.data;
      if (body is! Map || body['contract_version'] is! String) {
        throw const ApiException(ApiErrorCode.badResponse);
      }
      return ServiceHealth(
        ok: body['status'] == 'ok',
        contractVersion: body['contract_version'] as String,
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }
}

const _configuredBaseUrl = String.fromEnvironment('ADHYAY_API_BASE_URL');

/// API origin. Debug builds default to the local dev server (Android emulators reach the host
/// at 10.0.2.2). Release builds require an explicit HTTPS origin and otherwise have none.
final apiBaseUrlProvider = Provider<String?>((ref) {
  if (_configuredBaseUrl.isNotEmpty) {
    return kReleaseMode && !_configuredBaseUrl.startsWith('https://')
        ? null
        : _configuredBaseUrl;
  }
  if (kReleaseMode) return null;
  return defaultTargetPlatform == TargetPlatform.android
      ? 'http://10.0.2.2:8000'
      : 'http://127.0.0.1:8000';
});

final apiClientProvider = Provider<ApiClient>((ref) {
  final baseUrl = ref.watch(apiBaseUrlProvider);
  if (baseUrl == null) throw const ApiException(ApiErrorCode.notConfigured);
  return ApiClient(
    Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 15),
        headers: {'Accept': 'application/json'},
      ),
    ),
  );
});

final serviceHealthProvider = FutureProvider.autoDispose<ServiceHealth>(
  (ref) => ref.watch(apiClientProvider).health(),
);
