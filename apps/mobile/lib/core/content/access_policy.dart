import 'dart:async';

import '../api/api_client.dart';

/// How long online content may stay on screen without the server confirming access again,
/// while the app is in the foreground: the access check runs at least this often. Opening
/// a section or page, and returning to the app, check at once. It is not instant revocation:
/// revoked content can stay on an open screen for up to [accessFreshness] plus
/// [accessDeadline]. Set at build time with `--dart-define=ADHYAY_ACCESS_FRESHNESS_SECONDS`
/// (30 to 300); 120 by default. A rights holder's own condition, where stated, decides.
const accessFreshness = Duration(
  seconds: _freshnessSeconds < 30
      ? 30
      : _freshnessSeconds > 300
      ? 300
      : _freshnessSeconds,
);
const _freshnessSeconds = int.fromEnvironment(
  'ADHYAY_ACCESS_FRESHNESS_SECONDS',
  defaultValue: 120,
);

/// The longest one authorization request may take, end to end. Dio's own timeouts bound
/// connecting and each received chunk, but a server that keeps a response trickling could
/// hold a request (and the content on screen) open indefinitely; past this deadline the
/// request counts as unreachable, so the check never silently extends.
const accessDeadline = Duration(seconds: 10);

/// [request] within [accessDeadline]; past it, an [ApiException] with no response
/// (unreachable). A late reply is ignored by every caller.
Future<T> withinAccessDeadline<T>(Future<T> request) => request.timeout(
  accessDeadline,
  onTimeout: () =>
      throw const ApiException(ApiErrorCode.timeout, retryable: true),
);
