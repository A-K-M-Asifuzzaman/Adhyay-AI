import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/auth/auth.dart';
import '../../../core/content/access_policy.dart';
import '../../../core/content/cited_sources.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/models.dart';
import '../../../core/content/scope.dart';
import '../data/tutor_repository.dart';

/// Quotes text from an external rights holder (anything not self-authored demonstration
/// content; a citation that does not say counts as external).
bool quotesExternal(TutorAnswer answer) =>
    answer.citations.any((c) => c.sourceKind != 'synthetic_fixture');

sealed class TurnState {
  const TurnState();
}

class TurnIdle extends TurnState {
  const TurnIdle();
}

class TurnSending extends TurnState {
  const TurnSending(this.attempt, this.stage, {this.partial});
  final TutorAttempt attempt;
  final String? stage;

  /// Answer text streamed so far; shown only as an unchecked draft.
  final String? partial;
  String get question => attempt.question;
}

class TurnAnswered extends TurnState {
  const TurnAnswered(
    this.question,
    this.answer, {
    required this.isMock,
    this.book,
    this.attempt,
    this.verifiedAt,
    this.mode,
    this.feedback,
  });
  final String question;
  final TutorAnswer answer;
  final bool isMock;

  /// The turn it came from, so the server can be asked whether it may still be shown.
  final TutorAttempt? attempt;

  /// When the server last served or confirmed this answer.
  final DateTime? verifiedAt;

  /// Actual mode reported by the backend (`Answer.study.mode` or `data.mode`).
  final String? mode;

  /// Existing learner feedback for this answer, if any.
  final TutorFeedback? feedback;

  /// Quotes text from an external rights holder (anything not self-authored demonstration
  /// content; a citation that does not say counts as external).
  bool get protected => quotesExternal(answer);

  /// The book revision the answer was asked about. It stays the answer's context even if
  /// the learner later chooses another class, so its citations are never reinterpreted.
  final Book? book;

  TurnAnswered copyWith({
    TutorAnswer? answer,
    DateTime? verifiedAt,
    TutorFeedback? feedback,
    bool clearFeedback = false,
  }) => TurnAnswered(
    question,
    answer ?? this.answer,
    isMock: isMock,
    book: book,
    attempt: attempt,
    verifiedAt: verifiedAt ?? this.verifiedAt,
    mode: mode,
    feedback: clearFeedback ? null : feedback ?? this.feedback,
  );
}

/// The attempt is kept so Retry repeats the same logical question (same key, same stream).
class TurnFailed extends TurnState {
  const TurnFailed(this.attempt, this.error);
  final TutorAttempt attempt;
  final Object error;
  String get question => attempt.question;
}

@immutable
class TeacherState {
  const TeacherState({
    this.draft = '',
    this.scope,
    this.turn = const TurnIdle(),
    this.checkingAnswer = false,
    this.answerUnavailable = false,
    this.followUp,
    this.selectedMode = 'explain',
    this.activeSessionId,
    this.activeSessionTitle,
    this.historyTurns = const [],
    this.restoringSession = false,
    this.restoreError,
  });

  /// Unsent text in the composer. Held in memory only: it survives tab switches but is
  /// never written to disk, and it is discarded with the account that typed it.
  final String draft;
  final TutorScope? scope;
  final TurnState turn;
  final bool checkingAnswer;
  final bool answerUnavailable;
  final TutorAttempt? followUp;

  /// Currently chosen server-advertised learning mode (`explain`, `guide_me`, `test_me`, ...).
  final String selectedMode;

  /// Active server session ID (from a live turn or a restored conversation).
  final String? activeSessionId;
  final String? activeSessionTitle;

  /// Prior turns in the active or restored conversation (oldest first).
  final List<TutorTurnRecord> historyTurns;

  final bool restoringSession;
  final Object? restoreError;

  TeacherState copyWith({
    String? draft,
    TutorScope? scope,
    TurnState? turn,
    bool? checkingAnswer,
    bool? answerUnavailable,
    TutorAttempt? followUp,
    bool clearFollowUp = false,
    String? selectedMode,
    String? activeSessionId,
    bool clearActiveSession = false,
    String? activeSessionTitle,
    List<TutorTurnRecord>? historyTurns,
    bool? restoringSession,
    Object? restoreError,
    bool clearRestoreError = false,
  }) => TeacherState(
    draft: draft ?? this.draft,
    scope: scope ?? this.scope,
    followUp: clearFollowUp ? null : followUp ?? this.followUp,
    turn: turn ?? this.turn,
    checkingAnswer: checkingAnswer ?? (turn == null && this.checkingAnswer),
    answerUnavailable:
        answerUnavailable ?? (turn == null && this.answerUnavailable),
    selectedMode: selectedMode ?? this.selectedMode,
    activeSessionId: clearActiveSession
        ? null
        : activeSessionId ?? this.activeSessionId,
    activeSessionTitle: clearActiveSession
        ? null
        : activeSessionTitle ?? this.activeSessionTitle,
    historyTurns: historyTurns ?? this.historyTurns,
    restoringSession: restoringSession ?? this.restoringSession,
    restoreError: clearRestoreError ? null : restoreError ?? this.restoreError,
  );
}

/// Rebuilt from empty whenever the signed-in learner changes; the previous learner's
/// stream is cancelled with it.
class TeacherController extends Notifier<TeacherState> {
  /// Cancelling an aborted run reports its abort error through the future cancel()
  /// returns; that is expected, so those futures are ignored.
  StreamSubscription<TutorEvent>? _subscription;
  TutorAttempt? _active;

  /// Set by [newConversation]; the next question asks for a new server session.
  bool _freshSession = false;

  /// The restore in progress; anything that replaces the thread clears it, so a late
  /// restore result is dropped.
  Object? _restoring;
  Object? _accessCheck;

  @override
  TeacherState build() {
    ref.watch(sessionOwnerProvider);
    // A new learner: stop the previous learner's question so none of it is sent or shown.
    ref.onDispose(() {
      _accessCheck = null;
      _active?.stop();
      _subscription?.cancel().ignore();
    });
    // The server refused the answer's book: its text and quotes come off the screen.
    ref.listen(refusedRevisionsProvider, (_, refused) {
      if (state.turn case TurnSending(
        :final attempt,
      ) when refused.contains(attempt.scope.book.revisionId)) {
        cancel();
        _withdraw();
      }
      bool refusedIn(TutorAnswer answer, Book? book) => {
        book?.revisionId,
        for (final c in answer.citations) c.revisionId,
      }.any(refused.contains);
      if (state.turn case TurnAnswered(
        :final answer,
        :final book,
      ) when refusedIn(answer, book)) {
        _withdraw();
      }
      // Earlier turns of the thread quote the same pages: they come off too.
      if (state.historyTurns.any((t) => refusedIn(t.answer, null))) {
        state = state.copyWith(historyTurns: const [], answerUnavailable: true);
      }
    });
    // Access is checked again (resume, the freshness interval, a refusal): the answer on
    // screen is confirmed with the server, updated to today's terms, or taken down.
    ref.listen(catalogueEpochProvider, (_, _) => unawaited(reverify()));
    // Asked about from Home or the reader: that chapter becomes the scope.
    ref.listen(askAboutProvider, (_, selected) {
      if (selected != null) {
        setScope(selected.scope);
        if (selected.draft case final question?) setDraft(question);
      }
    });
    // The current answer's citations, for the source page. Only real turn changes (from
    // streams and taps, never during a build); a new controller starts with none.
    // Guide Me (`on_request`) and Test Me (`after_attempt`) withhold citations until
    // revealed so opening a source page never leaks a hidden answer.
    listenSelf((previous, next) {
      if (previous == null || identical(previous.turn, next.turn)) return;
      final citedSources = ref.read(citedSourcesProvider.notifier);
      switch (next.turn) {
        case TurnAnswered(:final answer, :final book) when !answer.hidesAnswer:
          citedSources.show(answer, book);
        default:
          citedSources.show(null, null);
      }
    });
    final selected = ref.read(askAboutProvider);
    return TeacherState(scope: selected?.scope, draft: selected?.draft ?? '');
  }

  void setDraft(String text) {
    if (text != state.draft) state = state.copyWith(draft: text);
  }

  void setMode(String mode) {
    if (mode != state.selectedMode) {
      state = state.copyWith(selectedMode: mode);
    }
  }

  void setScope(TutorScope scope) =>
      state = state.copyWith(scope: scope, clearFollowUp: true);

  /// Starts a fresh conversation: the next question opens a new server session.
  void newConversation() {
    cancel();
    _active = null;
    _freshSession = true;
    _restoring = null;
    state = state.copyWith(
      turn: const TurnIdle(),
      clearFollowUp: true,
      clearActiveSession: true,
      historyTurns: const [],
      restoringSession: false,
      clearRestoreError: true,
      answerUnavailable: false,
      checkingAnswer: false,
    );
  }

  void prepareFollowUp(TutorScope scope) {
    if (state.turn case TurnAnswered(:final attempt?)
        when attempt.scope == scope &&
            attempt.turnId != null &&
            attempt.sessionId != null &&
            !state.checkingAnswer) {
      state = state.copyWith(followUp: attempt);
    }
  }

  void clearFollowUp() => state = state.copyWith(clearFollowUp: true);

  /// Sends the draft (or [overrideText]) as a new question or follow-up. Ignored while a
  /// turn is running, so a double tap cannot start a second one.
  void send(
    TutorScope scope, {
    String? overrideText,
    String? overrideMode,
    bool forceFollowUp = false,
  }) {
    final question = (overrideText ?? state.draft).trim();
    if (question.isEmpty || state.turn is TurnSending) return;

    final currentTurn = state.turn;
    final previous = state.followUp;
    TutorAttempt? followUp;
    if (currentTurn is TurnAnswered && !state.checkingAnswer) {
      final answeredAttempt = currentTurn.attempt;
      final continuable =
          answeredAttempt != null &&
          answeredAttempt.turnId != null &&
          answeredAttempt.sessionId != null;
      final reveal = currentTurn.answer.study?.reveal;
      // Under hidden Guide Me hints only the hint and reveal buttons continue the thread:
      // the server treats any other follow-up as "hints used up" and reveals the excerpt.
      final hintsHidden =
          currentTurn.answer.hidesAnswer && reveal != 'after_attempt';
      final explicitFollowUp =
          identical(answeredAttempt, previous) && previous?.scope == scope;
      // A typed answer to a Test Me question is graded as a reply to it.
      final testMeReply =
          continuable &&
          answeredAttempt.scope == scope &&
          reveal == 'after_attempt';
      if (forceFollowUp && continuable) {
        followUp = answeredAttempt;
      } else if (hintsHidden) {
        followUp = null;
      } else if (explicitFollowUp) {
        followUp = previous;
      } else if (testMeReply) {
        followUp = answeredAttempt;
      }
    }
    // A follow-up stays in its conversation's scope, whatever is selected now.
    final askScope = followUp?.scope ?? scope;

    // Preserve previous answered turn in the in-session thread when continuing the same session.
    var nextHistory = state.historyTurns;
    if (followUp != null &&
        currentTurn is TurnAnswered &&
        currentTurn.attempt?.turnId != null) {
      final prevId = currentTurn.attempt!.turnId!;
      if (!nextHistory.any((t) => t.id == prevId)) {
        nextHistory = [
          ...nextHistory,
          TutorTurnRecord(
            id: prevId,
            question: currentTurn.question,
            language: currentTurn.attempt!.scope.language,
            mode:
                currentTurn.mode ??
                currentTurn.answer.study?.mode ??
                currentTurn.attempt!.appliedMode ??
                currentTurn.attempt!.mode,
            followUpTo: currentTurn.attempt!.followUpTo,
            answer: currentTurn.answer,
            feedback: currentTurn.feedback,
          ),
        ];
      }
    } else if (followUp == null) {
      nextHistory = const [];
    }

    // A reply to a hidden Guide Me / Test Me answer stays in that answer's mode.
    final hiddenMode = followUp != null && currentTurn is TurnAnswered
        ? (currentTurn.answer.hidesAnswer
              ? currentTurn.answer.study?.mode
              : null)
        : null;
    final mode = overrideMode ?? hiddenMode ?? _offered(state.selectedMode);
    final fresh = _freshSession && followUp == null;
    _freshSession = false;
    _restoring = null;
    state = state.copyWith(
      draft: overrideText == null ? '' : state.draft,
      scope: askScope,
      clearFollowUp: true,
      clearRestoreError: true,
      restoringSession: false,
      historyTurns: nextHistory,
      clearActiveSession: followUp == null,
    );
    _run(
      TutorAttempt(
        question: question,
        scope: askScope,
        followUpTo: followUp?.turnId,
        sessionId: followUp?.sessionId,
        mode: mode,
        newConversation: fresh,
      ),
    );
  }

  /// [mode] if the server currently offers it (as far as is known), else `explain`.
  String _offered(String mode) {
    // Never fetches: only what the selector already loaded is consulted.
    if (!ref.read(tutorCapabilitiesProvider.exists)) return mode;
    final offered = ref.read(tutorCapabilitiesProvider).asData?.value;
    if (offered == null || offered.any((m) => m.id == mode)) return mode;
    return 'explain';
  }

  /// Repeats the failed question with its original identity.
  void retry() {
    if (state.turn case TurnFailed(:final attempt)) _run(attempt);
  }

  /// Stops the question. Before dispatch nothing reaches the server; while a turn POST is
  /// in-flight on the server (`turnDispatched && eventsPath == null`), invokes R-03
  /// `POST /v1/tutor/sessions/{id}/cancel` with the turn's exact `Idempotency-Key`.
  void cancel() {
    if (state.turn case TurnSending(:final attempt)) {
      attempt.stop();
      _subscription?.cancel().ignore();
      _subscription = null;
      if (attempt.turnDispatched &&
          attempt.eventsPath == null &&
          attempt.sessionId != null) {
        unawaited(_cancelOnServer(attempt));
      }
      state = state.copyWith(
        turn: TurnFailed(attempt, const ApiException(ApiErrorCode.cancelled)),
      );
    }
  }

  Future<void> _cancelOnServer(TutorAttempt attempt) async {
    final sessionId = attempt.sessionId;
    if (sessionId == null) return;
    final result = await ref
        .read(tutorRepositoryProvider)
        .cancelTurn(sessionId, attempt.turnKey);
    if (!ref.mounted || result == null) return;
    attempt.serverCancelState = result;
    if (state.turn case TurnFailed(
      attempt: final current,
    ) when identical(current, attempt)) {
      state = state.copyWith(
        turn: TurnFailed(
          attempt,
          ApiException(
            result == 'cancelled'
                ? ApiErrorCode.serverCancelled
                : ApiErrorCode.cancelled,
          ),
        ),
      );
    }
  }

  /// Restores an earlier server conversation (`GET /v1/tutor/sessions/{id}` and every page
  /// of `.../turns`). The answers are the server's, re-verified under today's terms. When
  /// the conversation is about the book open now, it can be continued with follow-ups;
  /// otherwise it is shown read-only (the learner's chosen book is never switched).
  Future<void> restoreSession(String sessionId) async {
    cancel();
    _active = null;
    final token = _restoring = Object();
    state = state.copyWith(
      restoringSession: true,
      clearRestoreError: true,
      activeSessionId: sessionId,
    );
    try {
      final repo = ref.read(tutorRepositoryProvider);
      final detail = await repo.getSession(sessionId);
      final turns = <TutorTurnRecord>[];
      String? cursor;
      do {
        final page = await repo.listTurns(sessionId, limit: 50, cursor: cursor);
        turns.addAll(page.items);
        cursor = page.nextCursor;
      } while (cursor != null && ref.mounted && identical(_restoring, token));
      if (!ref.mounted || !identical(_restoring, token)) return;

      final stored = detail.scope;
      final outline = ref.read(currentOutlineProvider).asData?.value;
      TutorScope? scope;
      if (outline != null &&
          outline.book.id == stored.bookId &&
          (stored.revisionId.isEmpty ||
              outline.book.revisionId == stored.revisionId)) {
        final grade = stored.grade > 0
            ? stored.grade
            : outline.book.grades.first;
        // No chapters stored: a whole-book conversation (contract 4.1).
        if (stored.chapterIds.isEmpty) {
          scope = TutorScope(book: outline.book, grade: grade);
        }
        for (final (chapter, _) in outline.chapters) {
          if (stored.chapterIds.contains(chapter.id)) {
            scope = TutorScope(
              book: outline.book,
              chapter: chapter,
              grade: grade,
            );
            break;
          }
        }
      }

      final latest = turns.isEmpty ? null : turns.last;
      final attempt = latest == null || scope == null
          ? null
          : (TutorAttempt(
                question: latest.question,
                scope: scope,
                followUpTo: latest.followUpTo,
                sessionId: detail.summary.id,
                mode: latest.mode,
              )
              ..turnId = latest.id
              ..appliedMode = latest.mode
              ..eventsPath =
                  '/v1/tutor/turns/${Uri.encodeComponent(latest.id)}/events');
      state = state.copyWith(
        scope: scope,
        selectedMode: latest?.mode ?? detail.summary.mode,
        activeSessionId: detail.summary.id,
        activeSessionTitle: detail.summary.title,
        historyTurns: turns.isEmpty
            ? const []
            : turns.sublist(0, turns.length - 1),
        turn: latest == null
            ? const TurnIdle()
            : TurnAnswered(
                latest.question,
                latest.answer,
                // A stored answer has no stream status; its usage names the producer.
                isMock: latest.answer.notLive,
                book: scope?.book,
                attempt: attempt,
                verifiedAt: DateTime.now(),
                mode: latest.answer.study?.mode ?? latest.mode,
                feedback: latest.feedback,
              ),
        restoringSession: false,
        clearFollowUp: true,
        answerUnavailable: false,
      );
      _restoring = null;
    } on Object catch (error) {
      if (!ref.mounted || !identical(_restoring, token)) return;
      _restoring = null;
      state = state.copyWith(restoringSession: false, restoreError: error);
    }
  }

  /// Tries the failed restore again.
  void retryRestore() {
    if (state.activeSessionId case final id? when state.restoreError != null) {
      unawaited(restoreSession(id));
    }
  }

  /// Submits or updates learner feedback on a turn (`POST /v1/feedback`).
  Future<TutorFeedback> saveFeedback(
    String turnId,
    String rating, {
    String? comment,
  }) async {
    final saved = await ref
        .read(tutorRepositoryProvider)
        .submitFeedback(turnId: turnId, rating: rating, comment: comment);
    if (!ref.mounted) return saved;
    _applyFeedback(turnId, saved);
    return saved;
  }

  /// Deletes learner feedback (`DELETE /v1/feedback/{id}`).
  Future<void> removeFeedback(String turnId, String feedbackId) async {
    await ref.read(tutorRepositoryProvider).deleteFeedback(feedbackId);
    if (!ref.mounted) return;
    _applyFeedback(turnId, null);
  }

  void _applyFeedback(String turnId, TutorFeedback? feedback) {
    final updatedHistory = [
      for (final t in state.historyTurns)
        if (t.id == turnId)
          t.copyWith(feedback: feedback, clearFeedback: feedback == null)
        else
          t,
    ];
    final current = state.turn;
    final updatedTurn =
        current is TurnAnswered && current.attempt?.turnId == turnId
        ? current.copyWith(feedback: feedback, clearFeedback: feedback == null)
        : current;
    state = state.copyWith(historyTurns: updatedHistory, turn: updatedTurn);
  }

  /// Updates cached session title if the active session was renamed in the history sheet.
  void notifySessionRenamed(String sessionId, String title) {
    if (state.activeSessionId == sessionId) {
      state = state.copyWith(activeSessionTitle: title);
    }
  }

  /// Clears active conversation if it was deleted in the history sheet.
  void notifySessionDeleted(String sessionId) {
    if (state.activeSessionId == sessionId) {
      newConversation();
    }
  }

  /// Asks the server whether the answer on screen may still be shown, as it shows it now.
  /// A refusal or a server error takes it down. A server that cannot be reached takes down
  /// an answer quoting an external holder's text (offline permission for a book never
  /// covers AI answers about it); self-authored demonstration answers stay. A reply that
  /// arrives after the answer was replaced or taken down changes nothing.
  Future<void> reverify() async {
    final turn = state.turn;
    if (turn is! TurnAnswered || turn.attempt == null) {
      // Nothing here can be re-checked (a failed follow-up, a read-only restored thread):
      // external quotes on screen come off, fail closed.
      if (turn is TurnAnswered && turn.protected) {
        _withdraw();
      } else if (state.historyTurns.any((t) => quotesExternal(t.answer))) {
        state = state.copyWith(historyTurns: const []);
      }
      return;
    }
    final check = _accessCheck = Object();
    if (turn.protected) state = state.copyWith(checkingAnswer: true);
    TutorAnswer? fresh;
    Object? failure;
    try {
      fresh = await withinAccessDeadline(
        ref.read(tutorRepositoryProvider).recheck(turn.attempt!),
      );
    } on ApiException catch (e) {
      failure = e;
    }
    if (!ref.mounted ||
        !identical(_accessCheck, check) ||
        !identical(state.turn, turn)) {
      return;
    }
    if (failure case ApiException(:final serverUnreachable)) {
      if (serverUnreachable && !turn.protected) return;
      _withdraw();
      return;
    }
    if (fresh == null) {
      if (turn.protected) _withdraw();
      return;
    }
    state = state.copyWith(
      turn: TurnAnswered(
        turn.question,
        fresh,
        isMock: turn.isMock,
        book: turn.book,
        attempt: turn.attempt,
        verifiedAt: DateTime.now(),
        mode: fresh.study?.mode ?? turn.mode,
        feedback: turn.feedback,
      ),
    );
  }

  /// Takes the answer and every earlier turn of its thread off the screen.
  void _withdraw() => state = state.copyWith(
    turn: const TurnIdle(),
    historyTurns: const [],
    answerUnavailable: true,
  );

  /// Puts the last question back into the composer for editing.
  void editLastQuestion() {
    final question = switch (state.turn) {
      TurnFailed(:final question) || TurnAnswered(:final question) => question,
      _ => null,
    };
    if (question != null) setDraft(question);
  }

  void _run(TutorAttempt attempt) {
    _subscription?.cancel().ignore();
    _active = attempt;
    final epochAtStart = ref.read(catalogueEpochProvider);
    state = state.copyWith(turn: TurnSending(attempt, null));
    _subscription = ref
        .read(tutorRepositoryProvider)
        .ask(attempt)
        .listen(
          (event) {
            if (_late(attempt)) return;
            state = state.copyWith(
              activeSessionId: attempt.sessionId ?? state.activeSessionId,
              turn: switch (event) {
                TutorStage(:final stage) => TurnSending(
                  attempt,
                  stage,
                  partial: _partial,
                ),
                TutorPartial(:final text) => TurnSending(
                  attempt,
                  _stage,
                  partial: text,
                ),
                TutorCompleted(:final answer, :final isMock) => TurnAnswered(
                  attempt.question,
                  answer,
                  isMock: isMock,
                  book: attempt.scope.book,
                  attempt: attempt,
                  verifiedAt: DateTime.now(),
                  mode:
                      answer.study?.mode ?? attempt.appliedMode ?? attempt.mode,
                ),
              },
            );
            // A refresh during streaming must apply to the terminal external answer too.
            if (state.turn case TurnAnswered(
              protected: true,
            ) when ref.read(catalogueEpochProvider) != epochAtStart) {
              unawaited(reverify());
            }
          },
          onError: (Object error) => _late(attempt)
              ? null
              : state = state.copyWith(turn: TurnFailed(attempt, error)),
          onDone: () {
            // A stream that ends without an answer is a broken response, not success.
            if (!_late(attempt) && state.turn is TurnSending) {
              state = state.copyWith(
                turn: TurnFailed(
                  attempt,
                  const ApiException(ApiErrorCode.badResponse),
                ),
              );
            }
          },
        );
  }

  /// Anything still arriving for a stopped or replaced attempt is dropped.
  bool _late(TutorAttempt attempt) =>
      attempt.stopped || !identical(attempt, _active);

  String? get _stage => switch (state.turn) {
    TurnSending(:final stage) => stage,
    _ => null,
  };

  String? get _partial => switch (state.turn) {
    TurnSending(:final partial) => partial,
    _ => null,
  };
}

final teacherProvider = NotifierProvider<TeacherController, TeacherState>(
  TeacherController.new,
);
