import 'dart:async';

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/idempotency.dart';
import '../../../core/content/scope.dart';
import '../../../core/auth/auth.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/models.dart';
import '../../../core/content/text_spans.dart';

/// One logical question. Its key and its place in the answer stream survive retries, so a
/// repeated request is recognised by the server instead of saving a second turn.
class TutorAttempt {
  TutorAttempt({
    required this.question,
    required this.scope,
    String? turnKey,
    this.followUpTo,
    this.sessionId,
  }) : turnKey = turnKey ?? newIdempotencyKey('turn');

  final String question;
  final TutorScope scope;
  final String turnKey;
  final String? followUpTo;

  /// Set once the server accepted the turn; from then on only the stream is retried.
  String? sessionId;
  String? turnId;
  String? eventsPath;
  String? requestId;

  /// Sequence number of the last fully processed event (`Last-Event-ID`).
  int lastSequence = 0;

  /// Set just before the turn POST is handed to the network. From then on the server may
  /// have saved the question, even if no response arrives.
  bool turnDispatched = false;

  bool _stopped = false;
  CancelToken? _cancel;

  bool get stopped => _stopped;

  /// Starts a run (the first send or a retry) and returns its cancellation token.
  CancelToken begin() {
    _stopped = false;
    return _cancel = CancelToken();
  }

  /// The learner pressed Stop (or the account changed): aborts in-flight requests, and no
  /// request of this run is dispatched afterwards. It does not cancel anything the server
  /// already accepted; there is no cancel endpoint.
  void stop() {
    _stopped = true;
    _cancel?.cancel('stopped');
  }

  void _throwIfStopped() {
    if (_stopped) throw const ApiException(ApiErrorCode.cancelled);
  }
}

/// Events a turn produces, mapped from the contract stream.
sealed class TutorEvent {
  const TutorEvent();
}

class TutorStage extends TutorEvent {
  const TutorStage(this.stage);

  /// Contract `StatusData.stage`: retrieving, verifying, answering.
  final String stage;
}

/// Answer text received before the terminal event. Not yet a verified answer.
class TutorPartial extends TutorEvent {
  const TutorPartial(this.text);
  final String text;
}

class TutorCompleted extends TutorEvent {
  const TutorCompleted(this.answer, {required this.isMock});

  final TutorAnswer answer;

  /// From the event envelope: a mock answer is never presented as live AI output.
  final bool isMock;
}

abstract interface class TutorRepository {
  /// Runs or resumes [attempt]. Errors arrive as [ApiException] on the stream.
  Stream<TutorEvent> ask(TutorAttempt attempt);

  /// The answer to [attempt] as the server would show it now: its stored turn replayed
  /// under the permission and display terms in force today (expiry, audience, excerpt
  /// limits, attribution). Throws [ApiException] when it may no longer be shown (404) or
  /// cannot be confirmed. Null when there is no server to ask (the bundled demo).
  Future<TutorAnswer?> recheck(TutorAttempt attempt);
}

/// Deterministic demonstration tutor over the bundled demo book. Exact catalogue questions
/// get prepared extractive answers when all their sources lie in the scoped chapter;
/// everything else abstains. No model or network call.
class DemoTutorRepository implements TutorRepository {
  DemoTutorRepository(
    this._bundle, {
    this.step = const Duration(milliseconds: 450),
  });

  @override
  Future<TutorAnswer?> recheck(TutorAttempt attempt) async => null;

  final Future<DemoBundle> Function() _bundle;
  final Duration step;

  static String normalize(String q) => q
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'[\s?？।]+$'), '');

  @override
  Stream<TutorEvent> ask(TutorAttempt attempt) async* {
    final bundle = await _bundle();
    yield const TutorStage('retrieving');
    await Future<void>.delayed(step);
    yield const TutorStage('verifying');
    await Future<void>.delayed(step);
    final inScope = {
      for (final s in bundle.sections)
        if (s.chapterId == attempt.scope.chapter.id) ...s.sourcePageIds,
    };
    final key = normalize(attempt.question);
    TutorAnswer? answer;
    for (final entry in bundle.tutor['questions']! as List) {
      final item = asJson(entry);
      if (normalize(item['question']! as String) != key) continue;
      final prepared = TutorAnswer.fromJson(asJson(item['answer']));
      if (prepared.citations.every((c) => inScope.contains(c.sourcePageId))) {
        answer = prepared;
      }
    }
    answer ??= TutorAnswer.fromJson(asJson(bundle.tutor['not_found']));
    // Re-check every quote against its page; a mismatch is downgraded, never shown as matched.
    yield TutorCompleted(
      answer.withCitations([
        for (final c in answer.citations)
          switch (bundle.pages[c.sourcePageId]) {
            final page?
                when checkEvidence(
                      c,
                      page,
                      canonical: bundle.citations[c.id] ?? c,
                    ) ==
                    EvidenceMatch.matched =>
              c,
            _ => c.withStatus(Citation.unverified),
          },
      ]),
      isMock: true,
    );
  }

  /// Prepared questions to offer as suggestions.
  static List<String> suggestions(DemoBundle bundle, String chapterId) {
    final pages = {
      for (final section in bundle.sections)
        if (section.chapterId == chapterId) ...section.sourcePageIds,
    };
    final examples = (bundle.tutor['questions'] as List).map(asJson);
    if (!examples.any((entry) {
      final answer = TutorAnswer.fromJson(asJson(entry['answer']));
      return answer.citations.isNotEmpty &&
          answer.citations.every(
            (citation) => pages.contains(citation.sourcePageId),
          );
    })) {
      return const [];
    }
    return (bundle.tutor['suggestions'] as List? ?? const []).cast<String>();
  }
}

/// Contract tutor flow: create (or reuse) a session for the scope, post the turn, then read
/// its saved events. Both POSTs carry an `Idempotency-Key` that is kept for the logical
/// action, so retrying after a lost response recovers the original result. Once a turn is
/// accepted it is never posted again: a broken stream resumes from `Last-Event-ID`.
class ApiTutorRepository implements TutorRepository {
  ApiTutorRepository(this._api);

  final ApiClient _api;

  /// Per scope: the session-create key (kept until it succeeds) and the session id.
  final _sessions = <TutorScope, ({String key, String? id})>{};

  Future<String> _session(TutorScope scope, CancelToken cancel) async {
    final known = _sessions[scope] ??= (
      key: newIdempotencyKey('session'),
      id: null,
    );
    if (known.id case final id?) return id;
    final created = await _api.post(
      '/v1/tutor/sessions',
      {'scope': scope.toJson(), 'mode': 'explain'},
      (data) => asJson(data)['id']! as String,
      headers: {'Idempotency-Key': known.key},
      cancelToken: cancel,
    );
    _sessions[scope] = (key: known.key, id: created.data);
    return created.data;
  }

  Future<void> _accept(TutorAttempt a, CancelToken cancel) async {
    a._throwIfStopped();
    a.sessionId ??= await _session(a.scope, cancel);
    // Stopped while the session was being created: the question is never sent.
    a._throwIfStopped();
    a.turnDispatched = true;
    final ApiEnvelope<Map<String, Object?>> accepted;
    try {
      accepted = await _api.post(
        '/v1/tutor/sessions/${Uri.encodeComponent(a.sessionId!)}/turns',
        {
          'question': a.question,
          'language': a.scope.language,
          'allow_broader_scope': false,
          'follow_up_to': ?a.followUpTo,
        },
        (data) => asJson(data),
        headers: {'Idempotency-Key': a.turnKey},
        cancelToken: cancel,
      );
    } on ApiException catch (e) {
      // The session is gone (for example a reset server): start a new one on retry.
      if (e.code == ApiErrorCode.notFound && a.followUpTo == null) {
        _sessions.remove(a.scope);
        a.sessionId = null;
      }
      rethrow;
    }
    final id = accepted.data['id'];
    if (id is! String) throw const ApiException(ApiErrorCode.badResponse);
    final path =
        accepted.data['events_path'] as String? ??
        '/v1/tutor/turns/${Uri.encodeComponent(id)}/events';
    if (!path.startsWith('/v1/tutor/turns/')) {
      throw const ApiException(ApiErrorCode.badResponse);
    }
    a
      ..turnId = id
      ..eventsPath = path
      ..requestId = accepted.requestId;
  }

  /// Each call is a new run of the same attempt, begun synchronously here so that a Stop
  /// arriving any time after this call is never undone. Whoever stops listening stops the
  /// attempt: an async* body cancelled while it awaits would otherwise run on to its next
  /// yield, posting the question on the way.
  @override
  Stream<TutorEvent> ask(TutorAttempt a) {
    final cancel = a.begin();
    final out = StreamController<TutorEvent>();
    StreamSubscription<TutorEvent>? inner;
    out
      ..onListen = () {
        inner = _run(
          a,
          cancel,
        ).listen(out.add, onError: out.addError, onDone: out.close);
      }
      // Synchronous on cancel, before the run can take another step. (addStream would
      // call this only after the generator had finished, i.e. after the POST.)
      ..onCancel = () {
        a.stop();
        // The aborted run's own error is the expected result of stopping.
        return inner?.cancel().catchError((Object _) {});
      };
    return out.stream;
  }

  /// Completes as soon as the replay's final event arrives. The stream is then cancelled
  /// without waiting for the connection to close: a slow close must never make a
  /// permitted answer miss its access deadline.
  @override
  Future<TutorAnswer?> recheck(TutorAttempt a) {
    final path = a.eventsPath;
    if (path == null) return Future.value();
    final done = Completer<TutorAnswer?>();
    late final StreamSubscription<Map<String, Object?>> events;
    void finish(Object result) {
      if (done.isCompleted) return;
      result is TutorAnswer
          ? done.complete(result)
          : done.completeError(result);
      events.cancel().ignore();
    }

    var expected = 1;
    events = _api
        .events(path)
        .listen(
          (event) {
            if (event['sequence'] != expected++ ||
                event['turn_id'] != a.turnId ||
                event['event'] == 'error') {
              finish(const ApiException(ApiErrorCode.badResponse));
            } else if (event['event'] == 'complete') {
              try {
                finish(TutorAnswer.fromJson(asJson(event['data'])));
              } on Object {
                finish(const ApiException(ApiErrorCode.badResponse));
              }
            }
          },
          onError: (Object e) => finish(e),
          // Ended without its final event: unconfirmed.
          onDone: () =>
              finish(const ApiException(ApiErrorCode.network, retryable: true)),
        );
    return done.future;
  }

  Stream<TutorEvent> _run(TutorAttempt a, CancelToken cancel) async* {
    if (a.eventsPath == null) await _accept(a, cancel);
    a._throwIfStopped();
    var partial = '';
    await for (final event in _api.events(
      a.eventsPath!,
      lastEventId: a.lastSequence,
      cancelToken: cancel,
    )) {
      a._throwIfStopped();
      final sequence = event['sequence'];
      if (sequence is! int) throw const ApiException(ApiErrorCode.badResponse);
      if (sequence <= a.lastSequence) continue; // A replayed duplicate.
      if (sequence != a.lastSequence + 1 ||
          event['turn_id'] != a.turnId ||
          event['request_id'] != a.requestId) {
        throw const ApiException(ApiErrorCode.badResponse);
      }
      final data = asJson(event['data'] ?? const <String, Object?>{});
      final mapped = switch (event['event']) {
        'status' => TutorStage(data['stage']! as String),
        'delta' => TutorPartial(partial += data['text'] as String? ?? ''),
        'complete' => TutorCompleted(
          TutorAnswer.fromJson(data),
          isMock: event['status'] != 'live',
        ),
        'error' => throw ApiException(
          data['code'] as String? ?? ApiErrorCode.internalError,
          retryable: data['retryable'] == true,
        ),
        _ =>
          null, // start, citation: nothing to show until the answer completes.
      };
      a.lastSequence = sequence;
      if (mapped != null) yield mapped;
      if (mapped is TutorCompleted) return;
    }
    // The stream ended before its terminal event: resumable, never a finished answer.
    throw const ApiException(ApiErrorCode.network, retryable: true);
  }
}

/// One repository (and session cache) per learner: a new sign-in starts empty.
final tutorRepositoryProvider = Provider<TutorRepository>((ref) {
  ref.watch(sessionOwnerProvider);
  if (ref.watch(usesApiProvider)) {
    return ApiTutorRepository(ref.watch(apiClientProvider));
  }
  return DemoTutorRepository(() => ref.read(demoBundleProvider.future));
});

final tutorSuggestionsProvider = FutureProvider.autoDispose
    .family<List<String>, String>((ref, chapterId) async {
      if (ref.watch(usesApiProvider)) return const [];
      return DemoTutorRepository.suggestions(
        await ref.watch(demoBundleProvider.future),
        chapterId,
      );
    });
