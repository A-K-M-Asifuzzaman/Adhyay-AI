import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/auth/auth.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/models.dart';
import '../../tutor/data/tutor_repository.dart';

/// A practice question as the server sends it before grading: no answer key.
@immutable
class PracticeQuestion {
  const PracticeQuestion(this.id, this.prompt, this.options);

  factory PracticeQuestion.fromJson(Map<String, Object?> json) =>
      PracticeQuestion(json['id']! as String, json['prompt']! as String, [
        for (final o in json['options']! as List)
          (id: asJson(o)['id']! as String, text: asJson(o)['text']! as String),
      ]);

  final String id;
  final String prompt;
  final List<({String id, String text})> options;
}

@immutable
class PracticeSet {
  const PracticeSet(this.id, this.chapterIds, this.questions);

  factory PracticeSet.fromJson(Map<String, Object?> json) => PracticeSet(
    json['id']! as String,
    (asJson(json['scope'])['chapter_ids']! as List).cast<String>(),
    [
      for (final q in json['questions']! as List)
        PracticeQuestion.fromJson(asJson(q)),
    ],
  );

  final String id;
  final List<String> chapterIds;
  final List<PracticeQuestion> questions;
}

@immutable
class GradedItem {
  const GradedItem({
    required this.questionId,
    required this.selected,
    required this.correctOption,
    required this.correct,
    required this.rationale,
    required this.citations,
  });

  factory GradedItem.fromJson(Map<String, Object?> json) => GradedItem(
    questionId: json['question_id']! as String,
    selected: json['selected_option_id'] as String?,
    correctOption: json['correct_option_id']! as String,
    correct: json['correct']! as bool,
    rationale: json['rationale']! as String,
    citations: [
      for (final c in json['citations']! as List) Citation.fromJson(asJson(c)),
    ],
  );

  final String questionId;

  /// Null: left unanswered.
  final String? selected;
  final String correctOption;
  final bool correct;
  final String rationale;
  final List<Citation> citations;
}

/// The server's grading of one attempt. The app never computes a score itself.
@immutable
class PracticeResult {
  const PracticeResult(this.attemptId, this.correct, this.total, this.items);

  factory PracticeResult.fromJson(Map<String, Object?> json) => PracticeResult(
    json['attempt_id']! as String,
    json['correct_count']! as int,
    json['total_count']! as int,
    [for (final i in json['items']! as List) GradedItem.fromJson(asJson(i))],
  );

  final String attemptId;
  final int correct;
  final int total;
  final List<GradedItem> items;
}

@immutable
class AttemptSummary {
  const AttemptSummary({
    required this.id,
    required this.assessmentId,
    required this.submitted,
    required this.chapterTitles,
    required this.correct,
    required this.total,
    required this.createdAt,
    required this.submittedAt,
  });

  factory AttemptSummary.fromJson(Map<String, Object?> json) => AttemptSummary(
    id: json['id']! as String,
    assessmentId: json['assessment_id']! as String,
    submitted: json['state'] == 'submitted',
    chapterTitles: (json['chapter_titles']! as List).cast<String>(),
    correct: json['correct_count'] as int?,
    total: json['total_count']! as int,
    createdAt: DateTime.parse(json['created_at']! as String),
    submittedAt: switch (json['submitted_at']) {
      final String at => DateTime.parse(at),
      _ => null,
    },
  );

  final String id;
  final String assessmentId;
  final bool submitted;
  final List<String> chapterTitles;
  final int? correct;
  final int total;
  final DateTime createdAt;
  final DateTime? submittedAt;
}

@immutable
class ReadingEvent {
  const ReadingEvent(this.kind, this.chapterId, this.chapterTitle, this.at);

  factory ReadingEvent.fromJson(Map<String, Object?> json) => ReadingEvent(
    json['kind']! as String,
    json['chapter_id']! as String,
    json['chapter_title']! as String,
    DateTime.parse(json['recorded_at']! as String),
  );

  static const opened = 'chapter_opened';
  static const completed = 'chapter_completed';

  final String kind;
  final String chapterId;
  final String chapterTitle;
  final DateTime at;
}

typedef WeakChapter = ({
  String chapterId,
  String title,
  int correct,
  int total,
  DateTime at,
});
typedef Suggestion = ({
  String chapterId,
  String sectionId,
  String sectionTitle,
  int missed,
});

/// What the server recorded for this learner. Counts and recency only: no mastery claim.
@immutable
class ProgressReport {
  const ProgressReport({
    required this.continueReading,
    required this.completed,
    required this.recent,
    required this.weak,
    required this.suggestions,
    required this.history,
  });

  factory ProgressReport.fromJson(Map<String, Object?> json) => ProgressReport(
    continueReading: switch (json['continue_reading']) {
      final Map<String, Object?> e => ReadingEvent.fromJson(e),
      _ => null,
    },
    completed: [
      for (final e in json['completed_chapters']! as List)
        ReadingEvent.fromJson(asJson(e)),
    ],
    recent: [
      for (final a in json['recent_scores']! as List)
        AttemptSummary.fromJson(asJson(a)),
    ],
    weak: [
      for (final w in (json['weak_chapters']! as List).map(asJson))
        (
          chapterId: w['chapter_id']! as String,
          title: w['chapter_title']! as String,
          correct: w['correct_count']! as int,
          total: w['total_count']! as int,
          at: DateTime.parse(w['submitted_at']! as String),
        ),
    ],
    suggestions: [
      for (final s in (json['suggestions']! as List).map(asJson))
        (
          chapterId: s['chapter_id']! as String,
          sectionId: s['section_id']! as String,
          sectionTitle: s['section_title']! as String,
          missed: s['missed_count']! as int,
        ),
    ],
    history: [
      for (final e in json['history']! as List)
        ReadingEvent.fromJson(asJson(e)),
    ],
  );

  final ReadingEvent? continueReading;
  final List<ReadingEvent> completed;
  final List<AttemptSummary> recent;
  final List<WeakChapter> weak;
  final List<Suggestion> suggestions;
  final List<ReadingEvent> history;

  bool get isEmpty =>
      continueReading == null && completed.isEmpty && recent.isEmpty;
}

/// Practice and progress over the v1 contract. Every POST carries an `Idempotency-Key`
/// kept for its logical action, so a retry after a lost response never repeats it.
class PracticeRepository {
  PracticeRepository(this._api);

  final ApiClient _api;

  static String _id(String id) => Uri.encodeComponent(id);

  Future<PracticeSet> createSet(TutorScope scope, String key) async =>
      (await _api.post(
        '/v1/assessments',
        {'scope': scope.toJson(), 'item_count': 20, 'difficulty': 'easy'},
        (d) => PracticeSet.fromJson(asJson(d)),
        headers: {'Idempotency-Key': key},
      )).data;

  Future<PracticeSet> set(String assessmentId) async => (await _api.get(
    '/v1/assessments/${_id(assessmentId)}',
    (d) => PracticeSet.fromJson(asJson(d)),
  )).data;

  Future<String> start(String assessmentId, String key) async =>
      (await _api.post(
        '/v1/attempts',
        {'assessment_id': assessmentId},
        (d) => asJson(d)['id']! as String,
        headers: {'Idempotency-Key': key},
      )).data;

  Future<PracticeResult> submit(
    String attemptId,
    Map<String, String> answers,
    String key,
  ) async => (await _api.post(
    '/v1/attempts/${_id(attemptId)}/submit',
    {
      'answers': [
        for (final MapEntry(:key, :value) in answers.entries)
          {'question_id': key, 'option_id': value},
      ],
    },
    (d) => PracticeResult.fromJson(asJson(d)),
    headers: {'Idempotency-Key': key},
  )).data;

  Future<PracticeResult> result(String attemptId) async => (await _api.get(
    '/v1/attempts/${_id(attemptId)}/result',
    (d) => PracticeResult.fromJson(asJson(d)),
  )).data;

  // ponytail: newest 50 only; follow next_cursor when history outgrows one page.
  Future<List<AttemptSummary>> history() async => (await _api.get(
    '/v1/attempts?limit=50',
    (d) => [
      for (final a in asJson(d)['items']! as List)
        AttemptSummary.fromJson(asJson(a)),
    ],
  )).data;

  Future<ProgressReport> progress() async => (await _api.get(
    '/v1/learning/progress',
    (d) => ProgressReport.fromJson(asJson(d)),
  )).data;

  Future<void> record(String kind, Book book, String chapterId) =>
      _api.post('/v1/learning/events', {
        'id': newIdempotencyKey('event'),
        'kind': kind,
        'book_id': book.id,
        'revision_id': book.revisionId,
        'chapter_id': chapterId,
      }, (d) => d);
}

/// Null without the backend: practice is graded on the server or not at all.
final practiceRepositoryProvider = Provider<PracticeRepository?>((ref) {
  ref.watch(sessionOwnerProvider);
  if (!ref.watch(usesApiProvider)) return null;
  return PracticeRepository(ref.watch(apiClientProvider));
});

final practiceHistoryProvider =
    FutureProvider.autoDispose<List<AttemptSummary>>(
      (ref) async =>
          await ref.watch(practiceRepositoryProvider)?.history() ?? [],
    );

final progressProvider = FutureProvider.autoDispose<ProgressReport?>(
  (ref) async => ref.watch(practiceRepositoryProvider)?.progress(),
);

final practiceSetProvider = FutureProvider.autoDispose
    .family<PracticeSet, String>(
      (ref, id) => ref.watch(practiceRepositoryProvider)!.set(id),
    );

final practiceResultProvider = FutureProvider.autoDispose
    .family<PracticeResult, String>(
      (ref, id) => ref.watch(practiceRepositoryProvider)!.result(id),
    );

/// Records reading on the server: each chapter's opening once per session, completion
/// when the learner marks it. Best effort: a failed write is not retried.
// ponytail: no offline queue; events while offline are not recorded.
class ReadingRecorder {
  ReadingRecorder(this._repository);

  final PracticeRepository? _repository;
  final _opened = <String>{};

  void opened(Book book, String chapterId) {
    final repository = _repository;
    if (repository == null || book.offlineSince != null) return;
    if (!_opened.add('${book.revisionId}/$chapterId')) return;
    repository.record(ReadingEvent.opened, book, chapterId).ignore();
  }

  Future<void> completed(Book book, String chapterId) async =>
      _repository?.record(ReadingEvent.completed, book, chapterId);
}

final readingRecorderProvider = Provider<ReadingRecorder>(
  (ref) => ReadingRecorder(ref.watch(practiceRepositoryProvider)),
);

/// One attempt in progress: the learner's selections (in memory only, discarded when the
/// account changes), and its submission. The submit key is fixed for the attempt, so
/// retrying after a lost response returns the saved grading instead of grading twice.
@immutable
class AttemptState {
  const AttemptState({
    this.answers = const {},
    this.index = 0,
    this.reviewing = false,
    this.submitting = false,
    this.error,
    this.result,
  });

  final Map<String, String> answers;
  final int index;
  final bool reviewing;
  final bool submitting;
  final Object? error;
  final PracticeResult? result;

  AttemptState copyWith({
    Map<String, String>? answers,
    int? index,
    bool? reviewing,
    bool? submitting,
    Object? error,
    bool clearError = false,
    PracticeResult? result,
  }) => AttemptState(
    answers: answers ?? this.answers,
    index: index ?? this.index,
    reviewing: reviewing ?? this.reviewing,
    submitting: submitting ?? this.submitting,
    error: clearError ? null : (error ?? this.error),
    result: result ?? this.result,
  );
}

class AttemptController extends Notifier<AttemptState> {
  AttemptController(this.attemptId);

  final String attemptId;
  final String _submitKey = newIdempotencyKey('submit');

  @override
  AttemptState build() {
    ref.watch(sessionOwnerProvider);
    return const AttemptState();
  }

  void choose(String questionId, String optionId) {
    if (state.submitting || state.result != null) return;
    state = state.copyWith(answers: {...state.answers, questionId: optionId});
  }

  void goTo(int index) =>
      state = state.copyWith(index: index, reviewing: false);

  void review() => state = state.copyWith(reviewing: true);

  Future<void> submit() async {
    final repository = ref.read(practiceRepositoryProvider);
    if (repository == null || state.submitting || state.result != null) return;
    state = state.copyWith(submitting: true, clearError: true);
    try {
      final result = await repository.submit(
        attemptId,
        state.answers,
        _submitKey,
      );
      if (ref.mounted) {
        state = state.copyWith(submitting: false, result: result);
        ref
          ..invalidate(practiceHistoryProvider)
          ..invalidate(progressProvider);
      }
    } on ApiException catch (e) {
      if (!ref.mounted) return;
      // Submitted already (e.g. before a restart): show the grading that was saved.
      if (e.code == ApiErrorCode.conflict) {
        try {
          final saved = await repository.result(attemptId);
          if (ref.mounted) {
            state = state.copyWith(submitting: false, result: saved);
          }
          return;
        } on ApiException {
          // Fall through to the original error.
        }
      }
      if (ref.mounted) state = state.copyWith(submitting: false, error: e);
    }
  }
}

final attemptProvider =
    NotifierProvider.family<AttemptController, AttemptState, String>(
      AttemptController.new,
    );
