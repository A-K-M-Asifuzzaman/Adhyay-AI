import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../content/access_refresh.dart';
import '../progress/reading_recorder.dart';

/// Whether the Adhyay server can be reached (true) or not (false). The app has no OS
/// connectivity plugin, and a Wi-Fi icon would not say whether the server answers anyway,
/// so this is learnt from real requests ([NetworkObserver]): any HTTP response means
/// reachable; a request that got no response at all ([ApiException.serverUnreachable])
/// means not. While unreachable, `/health` is asked every [networkProbeIntervalProvider];
/// the first answer brings the app back, which sends queued reading events and checks
/// access again (catalogue reloaded, downloads reconciled with the server).
class NetworkStatus extends Notifier<bool> {
  Timer? _probe;
  bool _probing = false;

  @override
  bool build() {
    ref.onDispose(() => _probe?.cancel());
    return true;
  }

  /// The server answered a request.
  void reached() {
    if (state) return;
    _probe?.cancel();
    _probe = null;
    state = true;
    // Offline progress goes out first; the server stores each event id once, so a
    // flush racing another one cannot duplicate anything.
    unawaited(ref.read(readingRecorderProvider).flush());
    // Discarded meanwhile (sign-out, another account, the container closed): the refresh
    // belongs to nobody any more and stops at its next read.
    unawaited(
      refreshAccessWith(
        ref.read,
      ).catchError((Object _) {}, test: (_) => !ref.mounted),
    );
  }

  /// A request got no response at all.
  void unreachable() {
    if (!state) return;
    state = false;
    _probe = Timer.periodic(
      ref.read(networkProbeIntervalProvider),
      (_) => unawaited(_check()),
    );
  }

  /// The probe's own outcome reaches [reached] through [NetworkObserver].
  Future<void> _check() async {
    if (_probing) return;
    _probing = true;
    try {
      await ref.read(apiClientProvider).health();
    } on Object {
      // Still unreachable (or not configured): the next tick asks again.
    } finally {
      _probing = false;
    }
  }
}

final networkStatusProvider = NotifierProvider<NetworkStatus, bool>(
  NetworkStatus.new,
);

/// How often an unreachable server is asked again. Overridden in tests.
final networkProbeIntervalProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 5),
);

/// Reports every request's outcome to [NetworkStatus]. [status] is null once the client
/// it belongs to was discarded (sign-out, another account), when nothing is reported.
class NetworkObserver extends Interceptor {
  NetworkObserver(this.status);

  final NetworkStatus? Function() status;

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    status()?.reached();
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (err.response != null) {
      status()?.reached();
    } else if (ApiException.fromDio(err).serverUnreachable) {
      status()?.unreachable();
    }
    handler.next(err);
  }
}
