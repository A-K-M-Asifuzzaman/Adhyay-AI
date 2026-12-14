import 'package:adhyay/core/api/api_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'permanent API answers are not retried; transient ones keep the backoff',
    () {
      expect(
        providerRetry(0, const ApiException(ApiErrorCode.noSelection)),
        isNull,
      );
      expect(
        providerRetry(0, const ApiException(ApiErrorCode.notFound)),
        isNull,
      );
      expect(
        providerRetry(
          0,
          const ApiException(ApiErrorCode.network, retryable: true),
        ),
        isNull, // unreachable: the offline banner and /health probe take over
      );
      expect(
        providerRetry(
          0,
          const ApiException(
            ApiErrorCode.network,
            retryable: true,
            statusCode: 503,
          ),
        ),
        const Duration(milliseconds: 200),
      );
      expect(
        providerRetry(0, StateError('x')),
        isNull,
      ); // Errors: Riverpod's own rule
      expect(
        providerRetry(0, Exception('x')),
        const Duration(milliseconds: 200),
      );
    },
  );

  test(
    'a provider failing with "no class chosen" settles to an error at once',
    () async {
      final noBook = FutureProvider<int>(
        (ref) async => throw const ApiException(ApiErrorCode.noSelection),
      );
      final container = ProviderContainer(retry: providerRetry);
      addTearDown(container.dispose);
      container.listen(noBook, (_, _) {});
      await container.read(noBook.future).catchError((_) => 0);
      final state = container.read(noBook);
      expect(
        state.isLoading,
        isFalse,
        reason: 'no retry loop behind a skeleton',
      );
      expect(state.error, isA<ApiException>());
    },
  );

  test(
    'without the policy the same provider stays loading while it retries',
    () async {
      final noBook = FutureProvider<int>(
        (ref) async => throw const ApiException(ApiErrorCode.noSelection),
      );
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.listen(noBook, (_, _) {});
      await Future<void>.delayed(Duration.zero);
      expect(container.read(noBook).isLoading, isTrue);
    },
  );
}
