import 'dart:async';

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/idempotency.dart';
import '../../../core/auth/auth.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/models.dart';
import '../../../core/content/scope.dart';
import '../../../core/content/text_spans.dart';

/// Server-advertised AI Teacher learning mode (`GET /v1/capabilities` → `data.tutor_modes`).
@immutable
class TutorModeCapability {
  const TutorModeCapability({required this.id, required this.available});

  factory TutorModeCapability.fromJson(Map<String, Object?> json) =>
      TutorModeCapability(
        id: json['id']! as String,
        available: json['available'] == true,
      );

  final String id;
  final bool available;
}

/// Summary row from `GET /v1/tutor/sessions`.
@immutable
class TutorSessionSummary {
  const TutorSessionSummary({
    required this.id,
    required this.title,
    required this.mode,
    required this.bookId,
    required this.revisionId,
    required this.chapterIds,
    required this.grade,
    required this.medium,
    required this.createdAt,
    required this.updatedAt,
    required this.turnCount,
    required this.available,
  });

  factory TutorSessionSummary.fromJson(Map<String, Object?> json) =>
      TutorSessionSummary(
        id: json['id']! as String,
        title: json['title'] as String? ?? '',
        mode: json['mode'] as String? ?? 'explain',
        bookId: json['book_id'] as String? ?? '',
        revisionId: json['revision_id'] as String? ?? '',
        chapterIds: [
          for (final id in (json['chapter_ids'] as List? ?? const []))
            id as String,
        ],
        grade: (json['grade'] as num?)?.toInt() ?? 0,
        medium: json['medium'] as String? ?? 'bangla',
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
        updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? ''),
        turnCount: (json['turn_count'] as num?)?.toInt() ?? 0,
        available: json['available'] != false,
      );

  final String id;
  final String title;
  final String mode;
  final String bookId;
  final String revisionId;
  final List<String> chapterIds;
  final int grade;
  final String medium;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final int turnCount;
  final bool available;
}

/// Stored scope returned by `GET /v1/tutor/sessions/{id}`.
@immutable
class TutorSessionScope {
  const TutorSessionScope({
    required this.grade,
    required this.medium,
    required this.editionId,
    required this.bookId,
    required this.revisionId,
    required this.chapterIds,
  });

  factory TutorSessionScope.fromJson(Map<String, Object?> json) =>
      TutorSessionScope(
        grade: (json['grade'] as num?)?.toInt() ?? 0,
        medium: json['medium'] as String? ?? 'bangla',
        editionId: json['edition_id'] as String? ?? '',
        bookId: json['book_id'] as String? ?? '',
        revisionId: json['revision_id'] as String? ?? '',
        chapterIds: [
          for (final id in (json['chapter_ids'] as List? ?? const []))
            id as String,
        ],
      );

  final int grade;
  final String medium;
  final String editionId;
  final String bookId;
  final String revisionId;
  final List<String> chapterIds;
}

/// Detailed session response from `GET /v1/tutor/sessions/{id}`.
@immutable
class TutorSessionDetail {
  const TutorSessionDetail({required this.summary, required this.scope});

  factory TutorSessionDetail.fromJson(Map<String, Object?> json) =>
      TutorSessionDetail(
        summary: TutorSessionSummary.fromJson(json),
        scope: json['scope'] is Map
            ? TutorSessionScope.fromJson(asJson(json['scope']))
            : TutorSessionScope(
                grade: (json['grade'] as num?)?.toInt() ?? 0,
                medium: json['medium'] as String? ?? 'bangla',
                editionId: '',
                bookId: json['book_id'] as String? ?? '',
                revisionId: json['revision_id'] as String? ?? '',
                chapterIds: [
                  for (final id in (json['chapter_ids'] as List? ?? const []))
                    id as String,
                ],
              ),
      );

  final TutorSessionSummary summary;
  final TutorSessionScope scope;
}

/// Per-answer learner feedback (`POST /v1/feedback`, `DELETE /v1/feedback/{id}`).
@immutable
class TutorFeedback {
  const TutorFeedback({
    required this.id,
    required this.turnId,
    required this.rating,
    this.comment,
    this.updatedAt,
  });

  factory TutorFeedback.fromJson(Map<String, Object?> json) => TutorFeedback(
    id: json['id']! as String,
    turnId: json['turn_id'] as String? ?? '',
    rating: json['rating'] as String? ?? '',
    comment: json['comment'] as String?,
    updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? ''),
  );

  /// Exact R-03 contract rating enum values.
  static const ratings = [
    'helpful',
    'unhelpful',
    'incorrect_explanation',
    'incorrect_citation',
    'too_difficult',
    'too_simple',
  ];

  final String id;
  final String turnId;
  final String rating;
  final String? comment;
  final DateTime? updatedAt;
}

/// Stored turn returned by `GET /v1/tutor/sessions/{id}/turns`.
@immutable
class TutorTurnRecord {
  const TutorTurnRecord({
    required this.id,
    required this.question,
    required this.language,
    required this.mode,
    required this.answer,
    this.followUpTo,
    this.createdAt,
    this.feedback,
  });

  factory TutorTurnRecord.fromJson(Map<String, Object?> json) =>
      TutorTurnRecord(
        id: json['id']! as String,
        // Null for erased text (contract `ConversationTurn.question`).
        question: json['question'] as String? ?? '',
        language: json['language'] as String? ?? 'en',
        mode: json['mode'] as String? ?? 'explain',
        followUpTo: json['follow_up_to'] as String?,
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
        answer: TutorAnswer.fromJson(asJson(json['answer'])),
        feedback: json['feedback'] is Map
            ? TutorFeedback.fromJson(asJson(json['feedback']))
            : null,
      );

  final String id;
  final String question;
  final String language;
  final String mode;
  final String? followUpTo;
  final DateTime? createdAt;
  final TutorAnswer answer;
  final TutorFeedback? feedback;

  TutorTurnRecord copyWith({
    TutorFeedback? feedback,
    bool clearFeedback = false,
  }) => TutorTurnRecord(
    id: id,
    question: question,
    language: language,
    mode: mode,
    followUpTo: followUpTo,
    createdAt: createdAt,
    answer: answer,
    feedback: clearFeedback ? null : feedback ?? this.feedback,
  );
}

/// One logical question. Its key and its place in the answer stream survive retries, so a
/// repeated request is recognised by the server instead of saving a second turn.
class TutorAttempt {
  TutorAttempt({
    required this.question,
    required this.scope,
    String? turnKey,
    this.followUpTo,
    this.sessionId,
    this.mode = 'explain',
    this.newConversation = false,
  }) : turnKey = turnKey ?? newIdempotencyKey('turn');

  final String question;
  final TutorScope scope;
  final String turnKey;
  final String? followUpTo;

  /// Mode requested by the learner (`explain`, `guide_me`, `test_me`, ...).
  final String mode;

  /// The learner chose "New conversation": a new server session is created for this scope
  /// instead of continuing the one already open for it.
  final bool newConversation;

  /// Mode reported by the server in `POST .../turns` (`data.mode`), which may differ on
  /// contextual follow-ups (e.g. "explain that more simply" → `explain_simply`).
  String? appliedMode;

  /// Set once the server accepted the turn; from then on only the stream is retried.
  String? sessionId;
  String? turnId;
  String? eventsPath;
  String? requestId;

  /// Result of `POST /v1/tutor/sessions/{id}/cancel` (`cancelled` or `not_running`), if any.
  String? serverCancelState;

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
  /// request of this run is dispatched afterwards.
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

  /// Advertised learning modes from `GET /v1/capabilities`.
  Future<List<TutorModeCapability>> capabilities();

  /// Requests server-side cancellation for an in-flight turn (`POST .../cancel`).
  /// Returns `'cancelled'`, `'not_running'`, or null when unsupported.
  Future<String?> cancelTurn(String sessionId, String idempotencyKey);

  /// Paginated learner conversation list (`GET /v1/tutor/sessions`).
  Future<({List<TutorSessionSummary> items, String? nextCursor})> listSessions({
    int limit = 20,
    String? cursor,
  });

  /// Detailed session metadata including stored scope (`GET /v1/tutor/sessions/{id}`).
  Future<TutorSessionDetail> getSession(String sessionId);

  /// Paginated turns of a session, oldest first (`GET /v1/tutor/sessions/{id}/turns`).
  Future<({List<TutorTurnRecord> items, String? nextCursor})> listTurns(
    String sessionId, {
    int limit = 20,
    String? cursor,
  });

  /// Renames a conversation (`PATCH /v1/tutor/sessions/{id}`).
  Future<TutorSessionSummary> renameSession(String sessionId, String title);

  /// Irreversibly deletes a conversation (`DELETE /v1/tutor/sessions/{id}`).
  Future<void> deleteSession(String sessionId);

  /// Upserts one learner rating per answer (`POST /v1/feedback`).
  Future<TutorFeedback> submitFeedback({
    required String turnId,
    required String rating,
    String? comment,
  });

  /// Removes a learner rating (`DELETE /v1/feedback/{id}`).
  Future<void> deleteFeedback(String feedbackId);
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

  @override
  Future<List<TutorModeCapability>> capabilities() async => const [
    TutorModeCapability(id: 'explain', available: true),
  ];

  @override
  Future<String?> cancelTurn(String sessionId, String idempotencyKey) async =>
      null;

  @override
  Future<({List<TutorSessionSummary> items, String? nextCursor})> listSessions({
    int limit = 20,
    String? cursor,
  }) async => (items: const <TutorSessionSummary>[], nextCursor: null);

  @override
  Future<TutorSessionDetail> getSession(String sessionId) =>
      Future.error(const ApiException(ApiErrorCode.notFound));

  @override
  Future<({List<TutorTurnRecord> items, String? nextCursor})> listTurns(
    String sessionId, {
    int limit = 20,
    String? cursor,
  }) async => (items: const <TutorTurnRecord>[], nextCursor: null);

  @override
  Future<TutorSessionSummary> renameSession(String sessionId, String title) =>
      Future.error(const ApiException(ApiErrorCode.notFound));

  @override
  Future<void> deleteSession(String sessionId) =>
      Future.error(const ApiException(ApiErrorCode.notFound));

  @override
  Future<TutorFeedback> submitFeedback({
    required String turnId,
    required String rating,
    String? comment,
  }) => Future.error(const ApiException(ApiErrorCode.capabilityDisabled));

  @override
  Future<void> deleteFeedback(String feedbackId) =>
      Future.error(const ApiException(ApiErrorCode.capabilityDisabled));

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
        // No chapter: the whole book.
        if (s.chapterId == (attempt.scope.chapter?.id ?? s.chapterId))
          ...s.sourcePageIds,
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

  /// Per scope: the session-create key and the mode it was first sent with (both kept until
  /// the create succeeds, so a retry is the same request) and the session id.
  final _sessions = <TutorScope, ({String key, String mode, String? id})>{};

  Future<String> _session(TutorAttempt a, CancelToken cancel) async {
    final scope = a.scope;
    // A new conversation forgets the open session; its create key is kept until it succeeds.
    if (a.newConversation && _sessions[scope]?.id != null) {
      _sessions.remove(scope);
    }
    final known = _sessions[scope] ??= (
      key: newIdempotencyKey('session'),
      mode: a.mode,
      id: null,
    );
    if (known.id case final id?) return id;
    // The stored mode, never this attempt's: the same key with another body is a 409 on
    // every retry. Each turn carries its own mode, so the session's mode does not matter.
    final created = await _api.post(
      '/v1/tutor/sessions',
      {'scope': scope.toJson(), 'mode': known.mode},
      (data) => asJson(data)['id']! as String,
      headers: {'Idempotency-Key': known.key},
      cancelToken: cancel,
    );
    _sessions[scope] = (key: known.key, mode: known.mode, id: created.data);
    return created.data;
  }

  Future<void> _accept(TutorAttempt a, CancelToken cancel) async {
    a._throwIfStopped();
    a.sessionId ??= await _session(a, cancel);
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
          // Always sent: a reused session may have been opened in another mode.
          'mode': a.mode,
          'follow_up_to': ?a.followUpTo,
        },
        (data) => asJson(data),
        headers: {'Idempotency-Key': a.turnKey},
        cancelToken: cancel,
        receiveTimeout: turnReceiveTimeout,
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
      ..appliedMode = accepted.data['mode'] as String? ?? a.mode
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

  @override
  Future<List<TutorModeCapability>> capabilities() async {
    try {
      final res = await _api.get('/v1/capabilities', (data) {
        final list = asJson(data)['tutor_modes'] as List? ?? const [];
        return [
          for (final item in list) TutorModeCapability.fromJson(asJson(item)),
        ];
      });
      return res.data;
    } on ApiException {
      return const [TutorModeCapability(id: 'explain', available: true)];
    }
  }

  @override
  Future<String?> cancelTurn(String sessionId, String idempotencyKey) async {
    try {
      final res = await _api.post(
        '/v1/tutor/sessions/${Uri.encodeComponent(sessionId)}/cancel',
        {'idempotency_key': idempotencyKey},
        (data) => asJson(data)['state'] as String?,
      );
      return res.data;
    } on ApiException {
      return null;
    }
  }

  @override
  Future<({List<TutorSessionSummary> items, String? nextCursor})> listSessions({
    int limit = 20,
    String? cursor,
  }) async {
    final query = StringBuffer('/v1/tutor/sessions?limit=$limit');
    if (cursor != null && cursor.isNotEmpty) {
      query.write('&cursor=${Uri.encodeQueryComponent(cursor)}');
    }
    final res = await _api.get(query.toString(), (data) {
      final map = asJson(data);
      final raw = map['items'] as List? ?? const [];
      return (
        items: [
          for (final item in raw) TutorSessionSummary.fromJson(asJson(item)),
        ],
        nextCursor: map['next_cursor'] as String?,
      );
    });
    return res.data;
  }

  @override
  Future<TutorSessionDetail> getSession(String sessionId) async {
    final res = await _api.get(
      '/v1/tutor/sessions/${Uri.encodeComponent(sessionId)}',
      (data) => TutorSessionDetail.fromJson(asJson(data)),
    );
    return res.data;
  }

  @override
  Future<({List<TutorTurnRecord> items, String? nextCursor})> listTurns(
    String sessionId, {
    int limit = 20,
    String? cursor,
  }) async {
    final query = StringBuffer(
      '/v1/tutor/sessions/${Uri.encodeComponent(sessionId)}/turns?limit=$limit',
    );
    if (cursor != null && cursor.isNotEmpty) {
      query.write('&cursor=${Uri.encodeQueryComponent(cursor)}');
    }
    final res = await _api.get(query.toString(), (data) {
      final map = asJson(data);
      final raw = map['items'] as List? ?? const [];
      return (
        items: [for (final item in raw) TutorTurnRecord.fromJson(asJson(item))],
        nextCursor: map['next_cursor'] as String?,
      );
    });
    return res.data;
  }

  @override
  Future<TutorSessionSummary> renameSession(
    String sessionId,
    String title,
  ) async {
    final res = await _api.patch(
      '/v1/tutor/sessions/${Uri.encodeComponent(sessionId)}',
      {'title': title.trim()},
      (data) => TutorSessionSummary.fromJson(asJson(data)),
    );
    return res.data;
  }

  @override
  Future<void> deleteSession(String sessionId) async {
    await _api.delete(
      '/v1/tutor/sessions/${Uri.encodeComponent(sessionId)}',
      (data) => asJson(data),
    );
    _sessions.removeWhere((_, entry) => entry.id == sessionId);
  }

  @override
  Future<TutorFeedback> submitFeedback({
    required String turnId,
    required String rating,
    String? comment,
  }) async {
    final cleanComment = comment?.trim();
    final res = await _api.post(
      '/v1/feedback',
      {
        'turn_id': turnId,
        'rating': rating,
        if (cleanComment != null && cleanComment.isNotEmpty)
          'comment': cleanComment,
      },
      (data) => TutorFeedback.fromJson(asJson(data)),
      // A fresh key per request: the server upserts by (learner, turn), and a reused key
      // with a changed rating would be refused as a conflicting replay.
      headers: {'Idempotency-Key': newIdempotencyKey('feedback')},
    );
    return res.data;
  }

  @override
  Future<void> deleteFeedback(String feedbackId) async {
    await _api.delete(
      '/v1/feedback/${Uri.encodeComponent(feedbackId)}',
      (data) => asJson(data),
    );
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

/// The modes this app can present (`explain` plus the R-02 learning modes). Anything else
/// the server lists, such as the legacy session modes, is never offered.
const tutorModeIds = [
  'explain',
  'explain_simply',
  'deep_dive',
  'step_by_step',
  'guide_me',
  'summarize',
  'test_me',
  'correct_understanding',
];

/// Server-advertised available tutor modes (`GET /v1/capabilities`).
/// Exposes ONLY known modes with `available == true`; falls back to `['explain']` in demo
/// mode or when the endpoint is unavailable.
final tutorCapabilitiesProvider =
    FutureProvider.autoDispose<List<TutorModeCapability>>((ref) async {
      ref.watch(sessionOwnerProvider);
      if (!ref.watch(usesApiProvider)) {
        return const [TutorModeCapability(id: 'explain', available: true)];
      }
      final modes = await ref.watch(tutorRepositoryProvider).capabilities();
      final available = [
        for (final m in modes)
          if (m.available && tutorModeIds.contains(m.id)) m,
      ];
      return available.isEmpty
          ? const [TutorModeCapability(id: 'explain', available: true)]
          : available;
    });

final tutorSuggestionsProvider = FutureProvider.autoDispose
    .family<List<String>, String>((ref, chapterId) async {
      if (ref.watch(usesApiProvider)) return const [];
      return DemoTutorRepository.suggestions(
        await ref.watch(demoBundleProvider.future),
        chapterId,
      );
    });
