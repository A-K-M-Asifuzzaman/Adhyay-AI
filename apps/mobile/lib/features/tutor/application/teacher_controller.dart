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
  });
  final String question;
  final TutorAnswer answer;
  final bool isMock;

  /// The turn it came from, so the server can be asked whether it may still be shown.
  final TutorAttempt? attempt;

  /// When the server last served or confirmed this answer.
  final DateTime? verifiedAt;

  /// Quotes text from an external rights holder (anything not self-authored demonstration
  /// content; a citation that does not say counts as external).
  bool get protected =>
      answer.citations.any((c) => c.sourceKind != 'synthetic_fixture');

  /// The book revision the answer was asked about. It stays the answer's context even if
  /// the learner later chooses another class, so its citations are never reinterpreted.
  final Book? book;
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
  });

  /// Unsent text in the composer. Held in memory only: it survives tab switches but is
  /// never written to disk, and it is discarded with the account that typed it.
  final String draft;
  final TutorScope? scope;
  final TurnState turn;
  final bool checkingAnswer;
  final bool answerUnavailable;
  final TutorAttempt? followUp;

  TeacherState copyWith({
    String? draft,
    TutorScope? scope,
    TurnState? turn,
    bool? checkingAnswer,
    bool? answerUnavailable,
    TutorAttempt? followUp,
    bool clearFollowUp = false,
  }) => TeacherState(
    draft: draft ?? this.draft,
    scope: scope ?? this.scope,
    followUp: clearFollowUp ? null : followUp ?? this.followUp,
    turn: turn ?? this.turn,
    checkingAnswer: checkingAnswer ?? (turn == null && this.checkingAnswer),
    answerUnavailable:
        answerUnavailable ?? (turn == null && this.answerUnavailable),
  );
}

/// Rebuilt from empty whenever the signed-in learner changes; the previous learner's
/// stream is cancelled with it.
class TeacherController extends Notifier<TeacherState> {
  /// Cancelling an aborted run reports its abort error through the future cancel()
  /// returns; that is expected, so those futures are ignored.
  StreamSubscription<TutorEvent>? _subscription;
  TutorAttempt? _active;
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
      if (state.turn case TurnAnswered(:final answer, :final book)) {
        final revisions = {
          book?.revisionId,
          for (final c in answer.citations) c.revisionId,
        };
        if (revisions.any(refused.contains)) {
          _withdraw();
        }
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
    listenSelf((previous, next) {
      if (previous == null || identical(previous.turn, next.turn)) return;
      final citedSources = ref.read(citedSourcesProvider.notifier);
      switch (next.turn) {
        case TurnAnswered(:final answer, :final book):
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

  void setScope(TutorScope scope) =>
      state = state.copyWith(scope: scope, clearFollowUp: true);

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

  /// Sends the draft as a new question. Ignored while a turn is running, so a double tap
  /// cannot start a second one.
  void send(TutorScope scope) {
    final question = state.draft.trim();
    if (question.isEmpty || state.turn is TurnSending) return;
    final previous = state.followUp;
    final followUp =
        state.turn is TurnAnswered &&
            identical((state.turn as TurnAnswered).attempt, previous) &&
            !state.checkingAnswer &&
            previous?.scope == scope
        ? previous
        : null;
    state = state.copyWith(draft: '', scope: scope, clearFollowUp: true);
    _run(
      TutorAttempt(
        question: question,
        scope: scope,
        followUpTo: followUp?.turnId,
        sessionId: followUp?.sessionId,
      ),
    );
  }

  /// Repeats the failed question with its original identity.
  void retry() {
    if (state.turn case TurnFailed(:final attempt)) _run(attempt);
  }

  /// Stops the question. Before it was sent, it is never sent; after that the server may
  /// already have saved it (there is no cancel endpoint), and Retry loads that same turn.
  void cancel() {
    if (state.turn case TurnSending(:final attempt)) {
      attempt.stop();
      _subscription?.cancel().ignore();
      _subscription = null;
      state = state.copyWith(
        turn: TurnFailed(attempt, const ApiException(ApiErrorCode.cancelled)),
      );
    }
  }

  /// Asks the server whether the answer on screen may still be shown, as it shows it now.
  /// A refusal or a server error takes it down. A server that cannot be reached takes down
  /// an answer quoting an external holder's text (offline permission for a book never
  /// covers AI answers about it); self-authored demonstration answers stay. A reply that
  /// arrives after the answer was replaced or taken down changes nothing.
  Future<void> reverify() async {
    final turn = state.turn;
    if (turn is! TurnAnswered || turn.attempt == null) return;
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
      ),
    );
  }

  void _withdraw() =>
      state = state.copyWith(turn: const TurnIdle(), answerUnavailable: true);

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
