import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/content/models.dart';
import '../../../core/settings/settings.dart';
import '../data/tutor_repository.dart';

sealed class TurnState {
  const TurnState();
}

class TurnIdle extends TurnState {
  const TurnIdle();
}

class TurnSending extends TurnState {
  const TurnSending(this.question, this.stage);
  final String question;
  final String? stage;
}

class TurnAnswered extends TurnState {
  const TurnAnswered(this.question, this.answer, {required this.isMock});
  final String question;
  final TutorAnswer answer;
  final bool isMock;
}

/// The question is kept so it can be retried or edited without retyping.
class TurnFailed extends TurnState {
  const TurnFailed(this.question, this.error);
  final String question;
  final Object error;
}

@immutable
class TeacherState {
  const TeacherState({
    this.draft = '',
    this.scope,
    this.turn = const TurnIdle(),
  });

  /// Unsent text in the composer. Survives tab switches and app restarts.
  final String draft;
  final TutorScope? scope;
  final TurnState turn;

  TeacherState copyWith({String? draft, TutorScope? scope, TurnState? turn}) =>
      TeacherState(
        draft: draft ?? this.draft,
        scope: scope ?? this.scope,
        turn: turn ?? this.turn,
      );
}

class TeacherController extends Notifier<TeacherState> {
  static const _draftKey = 'teacher.draft';
  StreamSubscription<TutorEvent>? _subscription;

  @override
  TeacherState build() {
    ref.onDispose(() => _subscription?.cancel());
    return TeacherState(
      draft: ref.read(sharedPreferencesProvider).getString(_draftKey) ?? '',
    );
  }

  void setDraft(String text) {
    if (text == state.draft) return;
    state = state.copyWith(draft: text);
    final prefs = ref.read(sharedPreferencesProvider);
    text.isEmpty ? prefs.remove(_draftKey) : prefs.setString(_draftKey, text);
  }

  void setScope(TutorScope scope) => state = state.copyWith(scope: scope);

  /// Sends the draft. Ignored while a turn is running or without a scope.
  void send({required String language}) {
    final question = state.draft.trim();
    if (question.isEmpty || state.scope == null || state.turn is TurnSending) {
      return;
    }
    setDraft('');
    _run(question, language);
  }

  void retry({required String language}) {
    if (state.turn case TurnFailed(:final question)) _run(question, language);
  }

  /// Puts the last question back into the composer for editing.
  void editLastQuestion() {
    final question = switch (state.turn) {
      TurnFailed(:final question) || TurnAnswered(:final question) => question,
      _ => null,
    };
    if (question != null) setDraft(question);
  }

  void _run(String question, String language) {
    _subscription?.cancel();
    state = state.copyWith(turn: TurnSending(question, null));
    _subscription = ref
        .read(tutorRepositoryProvider)
        .ask(question: question, scope: state.scope!, language: language)
        .listen(
          (event) => state = state.copyWith(
            turn: switch (event) {
              TutorStage(:final stage) => TurnSending(question, stage),
              TutorCompleted(:final answer, :final isMock) => TurnAnswered(
                question,
                answer,
                isMock: isMock,
              ),
            },
          ),
          onError: (Object error) =>
              state = state.copyWith(turn: TurnFailed(question, error)),
          onDone: () {
            // A stream that ends without an answer is a broken response, not success.
            if (state.turn is TurnSending) {
              state = state.copyWith(
                turn: TurnFailed(
                  question,
                  const ApiException(ApiErrorCode.badResponse),
                ),
              );
            }
          },
        );
  }
}

final teacherProvider = NotifierProvider<TeacherController, TeacherState>(
  TeacherController.new,
);
