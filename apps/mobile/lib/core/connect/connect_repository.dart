import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../auth/auth.dart';
import '../content/content_repository.dart';
import '../content/models.dart';

/// Adhyay Connect (SMS/USSD over AppLink) exactly as the server reports it. A phone is only
/// "connected" once the network has actually accepted a message (lastAcceptance).
@immutable
class ConnectPhone {
  const ConnectPhone(this.phone, this.optedIn, this.dailyQuiz);
  final String phone;
  final bool optedIn, dailyQuiz;
}

@immutable
class ConnectStatus {
  const ConnectStatus({
    required this.receiving,
    required this.sending,
    required this.shortCode,
    required this.keyword,
    required this.ussdCode,
    required this.lastAcceptance,
    required this.lastInbound,
    required this.commands,
    required this.phones,
  });

  factory ConnectStatus.fromJson(Map<String, Object?> j) => ConnectStatus(
    receiving: j['receiving_configured']! as bool,
    sending: j['sending_enabled']! as bool,
    shortCode: j['short_code'] as String?,
    keyword: j['keyword'] as String?,
    ussdCode: j['ussd_code'] as String?,
    lastAcceptance: switch (j['last_provider_acceptance']) {
      final String at => DateTime.parse(at),
      _ => null,
    },
    lastInbound: switch (j['last_inbound_message']) {
      final String at => DateTime.parse(at),
      _ => null,
    },
    commands: (j['commands']! as List).cast<String>(),
    phones: [
      for (final p in j['phones']! as List)
        ConnectPhone(
          asJson(p)['phone']! as String,
          asJson(p)['opted_in']! as bool,
          asJson(p)['daily_quiz']! as bool,
        ),
    ],
  );

  final bool receiving, sending;
  final String? shortCode, keyword, ussdCode;
  final DateTime? lastAcceptance, lastInbound;
  final List<String> commands;
  final List<ConnectPhone> phones;
}

@immutable
class ConnectEvent {
  const ConnectEvent(
    this.channel,
    this.incoming,
    this.command,
    this.outcome,
    this.delivery,
    this.at,
  );
  final String channel, outcome;
  final bool incoming;
  final String? command, delivery;
  final DateTime at;
}

class ConnectRepository {
  ConnectRepository(this._api);
  final ApiClient _api;

  Future<ConnectStatus> status() async => (await _api.get(
    '/v1/connect/status',
    (d) => ConnectStatus.fromJson(asJson(d)),
  )).data;

  Future<({String code, String smsText, String? shortCode})> linkCode() async =>
      (await _api.post('/v1/connect/link-code', const <String, Object?>{}, (d) {
        final j = asJson(d);
        return (
          code: j['code']! as String,
          smsText: j['sms_text']! as String,
          shortCode: j['short_code'] as String?,
        );
      })).data;

  Future<ConnectStatus> preferences({
    bool? dailyQuiz,
    bool stop = false,
    bool unlink = false,
  }) async => (await _api.patch('/v1/connect/preferences', {
    'daily_quiz': ?dailyQuiz,
    if (stop) 'opted_in': false,
    if (unlink) 'unlink': true,
  }, (d) => ConnectStatus.fromJson(asJson(d)))).data;

  Future<List<ConnectEvent>> history() async => (await _api.get(
    '/v1/connect/history',
    (d) => [
      for (final e in asJson(d)['items']! as List)
        ConnectEvent(
          asJson(e)['channel']! as String,
          asJson(e)['direction'] == 'in',
          asJson(e)['command'] as String?,
          asJson(e)['outcome']! as String,
          asJson(e)['delivery_status'] as String?,
          DateTime.parse(asJson(e)['at']! as String),
        ),
    ],
  )).data;
}

final connectRepositoryProvider = Provider<ConnectRepository?>((ref) {
  ref.watch(sessionOwnerProvider);
  if (!ref.watch(usesApiProvider)) return null;
  return ConnectRepository(ref.watch(apiClientProvider));
});

final connectStatusProvider = FutureProvider.autoDispose<ConnectStatus?>((
  ref,
) async {
  return ref.watch(connectRepositoryProvider)?.status();
});

final connectHistoryProvider = FutureProvider.autoDispose<List<ConnectEvent>>((
  ref,
) async {
  return await ref.watch(connectRepositoryProvider)?.history() ?? const [];
});
