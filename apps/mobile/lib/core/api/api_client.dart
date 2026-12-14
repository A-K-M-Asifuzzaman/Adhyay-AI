import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth.dart';
import '../config/build_profile.dart';
import '../network/network_status.dart';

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

  /// Downloaded bytes did not hash to the digest the server published for them.
  static const integrity = 'client_integrity';

  /// Server-side turn cancellation (HTTP 409 `cancelled` from R-03).
  static const serverCancelled = 'cancelled';

  /// The learner stopped a running request.
  static const cancelled = 'client_cancelled';

  /// API mode with no class, medium and subject chosen yet.
  static const noSelection = 'client_no_selection';

  /// The book's rights do not allow keeping a copy on the device.
  static const rightsRestricted = 'client_rights_restricted';

  /// The device ran out of storage while saving.
  static const noSpace = 'client_no_space';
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

  /// No HTTP response arrived: the connection or name lookup failed, or the client gave
  /// up waiting. Only this may fall back to a downloaded copy. A response of any status
  /// never counts, whatever its error code says: a server-sent 504 `timeout` means the
  /// server is reachable, and 401, 403, 404 and 5xx are its answer.
  bool get serverUnreachable =>
      statusCode == null &&
      (code == ApiErrorCode.network || code == ApiErrorCode.timeout);

  /// Maps transport failures and v1 error envelopes to a typed exception.
  /// Server `message` text is deliberately not surfaced: the UI shows localized copy per code.
  factory ApiException.fromDio(DioException e) {
    if (e.error case final ApiException inner) return inner;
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
      DioExceptionType.cancel => const ApiException(ApiErrorCode.cancelled),
      // A connection dropped mid-request (a server going away, or `adb reverse` with
      // nothing listening behind it) is a network failure, not a malformed response.
      DioExceptionType.unknown
          when e.error is SocketException || e.error is HttpException =>
        const ApiException(ApiErrorCode.network, retryable: true),
      // An HTTP error without a v1 envelope still keeps its meaning.
      _ => ApiException(switch (response?.statusCode) {
        401 => ApiErrorCode.unauthenticated,
        403 => ApiErrorCode.forbidden,
        404 => ApiErrorCode.notFound,
        _ => ApiErrorCode.badResponse,
      }, statusCode: response?.statusCode),
    };
  }

  @override
  String toString() => 'ApiException($code, status: $statusCode)';
}

/// Riverpod's automatic retry for failed providers (`ProviderScope.retry`). While a provider
/// retries, Riverpod shows it as loading, so a permanent answer such as "no class chosen
/// yet", "not found" or "forbidden" kept a new learner's Home on a skeleton for 79–110 s
/// (two providers, each retried 10 times). Only retryable failures (network, timeout, a
/// server error marked retryable) and non-API errors keep the default backoff.
/// An unreachable server is not retried either: the offline banner shows at once and
/// [NetworkStatus] brings the app back when `/health` answers.
Duration? providerRetry(int retryCount, Object error) =>
    error is ApiException && (!error.retryable || error.serverUnreachable)
    ? null
    : ProviderContainer.defaultRetry(retryCount, error);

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
    CancelToken? cancelToken,
    Duration? receiveTimeout,
  }) async {
    try {
      final response = await _dio.post<Object?>(
        path,
        data: body,
        options: Options(headers: headers, receiveTimeout: receiveTimeout),
        cancelToken: cancelToken,
      );
      return ApiEnvelope.parse(response.data, parseData);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<ApiEnvelope<T>> patch<T>(
    String path,
    Object body,
    T Function(Object? data) parseData,
  ) async {
    try {
      final response = await _dio.patch<Object?>(path, data: body);
      return ApiEnvelope.parse(response.data, parseData);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<ApiEnvelope<T>> delete<T>(
    String path,
    T Function(Object? data) parseData,
  ) async {
    try {
      final response = await _dio.delete<Object?>(path);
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
      throw await _decoded(e);
    }
  }

  /// Byte and stream requests receive error bodies undecoded; decode the v1 envelope so a
  /// 401 on a PDF or event stream keeps its code instead of becoming a bad response.
  static Future<ApiException> _decoded(DioException e) async {
    final response = e.response;
    final body = response?.data;
    if (response != null && (body is ResponseBody || body is List<int>)) {
      try {
        final bytes = body is ResponseBody
            ? await body.stream.fold<List<int>>([], (all, c) => all..addAll(c))
            : body as List<int>;
        response.data = jsonDecode(utf8.decode(bytes));
      } on Object {
        // Not JSON: fall through to the status-code mapping.
      }
    }
    return ApiException.fromDio(e);
  }

  /// Server-sent events from [path]. Each yielded map is the contract event object; when the
  /// `data:` payload lacks an `event` field, the SSE `event:` line supplies it.
  /// [lastEventId] resumes after the last fully processed frame (`Last-Event-ID`).
  Stream<Map<String, Object?>> events(
    String path, {
    int lastEventId = 0,
    CancelToken? cancelToken,
  }) async* {
    final Response<ResponseBody> response;
    try {
      response = await _dio.get<ResponseBody>(
        path,
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          headers: {
            'Accept': 'text/event-stream',
            if (lastEventId > 0) 'Last-Event-ID': '$lastEventId',
          },
        ),
      );
    } on DioException catch (e) {
      throw await _decoded(e);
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

/// Attaches the signed-in learner's ID token to versioned API requests (`/v1/…`) on the
/// API origin only, and to nothing else.
///
/// One interceptor serves exactly one account, [owner]. Every token must have been issued
/// for that UID, and the signed-in account is checked again after each token await, before
/// a retry and when a response arrives, so an operation started for one learner can never
/// be authorised or completed for another; it fails as unauthenticated instead. On a 401 it
/// refreshes once and repeats the request once; concurrent 401s within the account share
/// that refresh. Tokens are never logged or put in errors.
class AuthInterceptor extends Interceptor {
  AuthInterceptor(
    this._dio, {
    required this.owner,
    required this._currentOwner,
    required this._token,
  });

  final Dio _dio;

  /// The account this client acts for; null when nobody is signed in.
  final String? owner;
  final String? Function() _currentOwner;
  final Future<IdToken> Function({bool forceRefresh}) _token;
  Future<String>? _refreshing;
  String? _fresh;
  static const _retried = 'adhyay.auth_retried';

  bool _authenticated(RequestOptions o) =>
      o.uri.origin == Uri.parse(_dio.options.baseUrl).origin &&
      o.uri.path.startsWith('/v1/');

  bool get _stillOwner => owner != null && _currentOwner() == owner;

  /// A token for [owner], or unauthenticated if the account is (or became) anyone else.
  Future<String> _tokenFor({bool forceRefresh = false}) async {
    if (!_stillOwner) throw const ApiException(ApiErrorCode.unauthenticated);
    final issued = await _token(forceRefresh: forceRefresh);
    if (issued.uid != owner || !_stillOwner) {
      throw const ApiException(ApiErrorCode.unauthenticated);
    }
    return issued.token;
  }

  DioException _unauthenticated(RequestOptions o) => DioException(
    requestOptions: o,
    error: const ApiException(ApiErrorCode.unauthenticated),
  );

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!_authenticated(options)) {
      options.headers.remove('Authorization');
      return handler.next(options);
    }
    // A repeat after refresh already carries the fresh token for this account.
    if (options.extra[_retried] == true) {
      return _stillOwner
          ? handler.next(options)
          : handler.reject(_unauthenticated(options));
    }
    try {
      final token = await _tokenFor();
      // Stopped while the token was being fetched: never dispatch.
      if (options.cancelToken?.isCancelled ?? false) {
        return handler.reject(
          DioException.requestCancelled(
            requestOptions: options,
            reason: options.cancelToken!.cancelError?.error,
          ),
        );
      }
      options.headers['Authorization'] = 'Bearer $token';
      // A redirect would carry the bearer onward (Dart forwards it to the same host and its
      // subdomains). Enforced here, with the token, whatever the Dio configuration.
      options
        ..followRedirects = false
        ..maxRedirects = 0;
      handler.next(options);
    } on ApiException catch (e) {
      handler.reject(DioException(requestOptions: options, error: e));
    }
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    // A response for an account that is no longer signed in is dropped, never delivered.
    if (_authenticated(response.requestOptions) && !_stillOwner) {
      return handler.reject(_unauthenticated(response.requestOptions));
    }
    handler.next(response);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final o = err.requestOptions;
    if (err.response?.statusCode != 401 ||
        o.extra[_retried] == true ||
        !_authenticated(o)) {
      return handler.next(err);
    }
    try {
      // A request sent before the latest refresh only needs that newer token (both belong
      // to [owner]: this interceptor never holds another account's token).
      final fresh = _fresh;
      final token =
          fresh != null && o.headers['Authorization'] != 'Bearer $fresh'
          ? fresh
          : await (_refreshing ??= _tokenFor(
              forceRefresh: true,
            ).then((t) => _fresh = t).whenComplete(() => _refreshing = null));
      if (!_stillOwner) return handler.next(_unauthenticated(o));
      o.extra[_retried] = true;
      o.headers['Authorization'] = 'Bearer $token';
      handler.resolve(await _dio.fetch<Object?>(o));
    } on DioException catch (e) {
      handler.next(e);
    } on ApiException {
      handler.next(err);
    }
  }
}

const _configuredBaseUrl = String.fromEnvironment('ADHYAY_API_BASE_URL');

/// How long the app waits for an AI Teacher turn (D-03). The server bounds each turn's work by
/// its own budget (ADHYAY_TUTOR_TURN_TIMEOUT_SECONDS, default 15 s) and answers a retryable
/// 504; admission queueing (up to 6 s) comes before that budget. Waiting longer than both
/// normally lets the server's answer arrive. If the app gives up first, a retry with the same
/// turn key replays the stored answer or asks again, so nothing is duplicated. A demo that
/// raises the server budget raises this too (for example 30 and 40).
const _turnTimeoutSeconds = int.fromEnvironment(
  'ADHYAY_TURN_TIMEOUT_SECONDS',
  defaultValue: 25,
);
final Duration turnReceiveTimeout = Duration(
  seconds: _turnTimeoutSeconds.clamp(10, 60),
);

/// API origin. Debug builds default to the local dev server on loopback; Android emulators
/// reach it through `adb reverse tcp:8000 tcp:8000`, because the development backend only
/// accepts loopback peers. Normal release builds require an explicit HTTPS origin; only the
/// academic-demo build may use plain HTTP, and only to loopback (build_profile.dart).
final apiBaseUrlProvider = Provider<String?>(
  (ref) => resolveApiBaseUrl(
    _configuredBaseUrl,
    release: kReleaseMode,
    academicDemo: academicDemoBuild,
  ),
);

/// The HTTP transport; null uses Dio's platform adapter. Tests substitute an in-process one.
final httpAdapterProvider = Provider<HttpClientAdapter?>((ref) => null);

/// One client per signed-in account. When the account changes, the old client is closed,
/// which aborts its in-flight requests, and a new one with no token state is built.
final apiClientProvider = Provider<ApiClient>((ref) {
  final baseUrl = ref.watch(apiBaseUrlProvider);
  if (baseUrl == null) throw const ApiException(ApiErrorCode.notConfigured);
  final dio = Dio(
    BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 15),
      headers: {'Accept': 'application/json'},
      // A redirect would carry the bearer wherever it points (Dart forwards it to the same
      // host and subdomains). Canonical API paths never redirect; anything else (e.g.
      // FastAPI's 307 for a trailing slash) is an error here, never followed.
      followRedirects: false,
      maxRedirects: 0,
    ),
  );
  if (ref.watch(httpAdapterProvider) case final adapter?) {
    dio.httpClientAdapter = adapter;
  }
  // First, so it sees every raw outcome (before a 401 is retried) for the offline banner.
  dio.interceptors.add(
    NetworkObserver(
      () => ref.mounted ? ref.read(networkStatusProvider.notifier) : null,
    ),
  );
  final auth = ref.watch(authGatewayProvider);
  // Without sign-in, authenticated requests fail as unauthenticated instead of going out bare.
  dio.interceptors.add(
    AuthInterceptor(
      dio,
      owner: ref.watch(authUserProvider).value?.uid,
      currentOwner: () => auth?.currentUid,
      token: ({bool forceRefresh = false}) async => auth == null
          ? throw const ApiException(ApiErrorCode.unauthenticated)
          : auth.idToken(forceRefresh: forceRefresh),
    ),
  );
  ref.onDispose(() => dio.close(force: true));
  return ApiClient(dio);
});

final serviceHealthProvider = FutureProvider.autoDispose<ServiceHealth>(
  (ref) => ref.watch(apiClientProvider).health(),
);
