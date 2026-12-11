import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../auth/auth.dart';
import '../content/content_repository.dart';
import '../content/models.dart';

/// F-05/F-06 on the wire: mastery estimates, recommendations, analytics, the study plan,
/// notes and flashcards. Every value comes from the server, computed from this learner's
/// own recorded activity; the app never fills in or estimates anything itself.

/// "bank-water-cycle" -> "Water cycle" (concept ids are stable English slugs).
String conceptName(String? id) {
  if (id == null || id.isEmpty) return '';
  final slug = id
      .replaceFirst(RegExp(r'^(bank|demo)-'), '')
      .replaceAll('-', ' ');
  return slug.isEmpty ? id : slug[0].toUpperCase() + slug.substring(1);
}

@immutable
class Mastery {
  const Mastery(
    this.conceptId,
    this.chapterId,
    this.estimate,
    this.answers,
    this.correct,
    this.label,
  );

  factory Mastery.fromJson(Map<String, Object?> j) => Mastery(
    j['concept_id']! as String,
    j['chapter_id']! as String,
    (j['estimate']! as num).toDouble(),
    j['observed_answers']! as int,
    j['correct_answers']! as int,
    j['label']! as String,
  );

  final String conceptId, chapterId, label;
  final double estimate;
  final int answers, correct;

  bool get enoughEvidence => label != 'insufficient_data';
}

@immutable
class Recommendation {
  const Recommendation(
    this.kind,
    this.reason,
    this.conceptId,
    this.chapterId,
    this.estimate,
    this.evidence,
  );

  factory Recommendation.fromJson(Map<String, Object?> j) => Recommendation(
    j['kind']! as String,
    j['reason_code']! as String,
    j['concept_id'] as String?,
    j['chapter_id'] as String?,
    (j['estimate'] as num?)?.toDouble(),
    {for (final e in asJson(j['evidence']).entries) e.key: e.value! as int},
  );

  final String kind, reason;
  final String? conceptId, chapterId;
  final double? estimate;
  final Map<String, int> evidence;
}

@immutable
class WeekPoint {
  const WeekPoint(this.weekStart, this.answered, this.correct);
  final DateTime weekStart;
  final int answered, correct;
}

@immutable
class Analytics {
  const Analytics({
    required this.practiceMinutes,
    required this.reviewMinutes,
    required this.chaptersCompleted,
    required this.answered,
    required this.correct,
    required this.byKind,
    required this.mastery,
    required this.weekly,
    required this.attempts,
    required this.next,
  });

  factory Analytics.fromJson(Map<String, Object?> j) => Analytics(
    practiceMinutes: j['practice_minutes']! as int,
    reviewMinutes: j['review_minutes']! as int,
    chaptersCompleted: j['chapters_completed']! as int,
    answered: j['answered']! as int,
    correct: j['correct']! as int,
    byKind: {
      for (final e in asJson(j['by_kind']).entries)
        e.key: (e.value! as List).cast<int>(),
    },
    mastery: [
      for (final m in j['mastery']! as List) Mastery.fromJson(asJson(m)),
    ],
    weekly: [
      for (final w in j['weekly']! as List)
        WeekPoint(
          DateTime.parse(asJson(w)['week_start']! as String),
          asJson(w)['answered']! as int,
          asJson(w)['correct']! as int,
        ),
    ],
    attempts: [
      for (final a in j['attempts']! as List)
        (
          score: asJson(a)['correct_count'] as int?,
          total: asJson(a)['total_count']! as int,
          exam: asJson(a)['use'] == 'timed_exam',
          at: DateTime.parse(asJson(a)['created_at']! as String),
        ),
    ],
    next: switch (j['next_activity']) {
      final Map<String, Object?> r => Recommendation.fromJson(r),
      _ => null,
    },
  );

  final int practiceMinutes,
      reviewMinutes,
      chaptersCompleted,
      answered,
      correct;
  final Map<String, List<int>> byKind;
  final List<Mastery> mastery;
  final List<WeekPoint> weekly;
  final List<({int? score, int total, bool exam, DateTime at})> attempts;
  final Recommendation? next;
}

@immutable
class PlanActivity {
  const PlanActivity(
    this.id,
    this.day,
    this.kind,
    this.chapterId,
    this.conceptId,
    this.minutes,
    this.status,
    this.reason,
  );

  factory PlanActivity.fromJson(Map<String, Object?> j) => PlanActivity(
    j['id']! as String,
    DateTime.parse(j['day']! as String),
    j['kind']! as String,
    j['chapter_id']! as String,
    j['concept_id'] as String?,
    j['minutes']! as int,
    j['status']! as String,
    j['reason_code']! as String,
  );

  final String id, kind, chapterId, status, reason;
  final String? conceptId;
  final DateTime day;
  final int minutes;
}

@immutable
class StudyPlan {
  const StudyPlan(
    this.id,
    this.revisionId,
    this.examDate,
    this.dailyMinutes,
    this.activities,
    this.unscheduledMinutes,
  );

  factory StudyPlan.fromJson(Map<String, Object?> j) => StudyPlan(
    j['id']! as String,
    j['revision_id']! as String,
    DateTime.parse(j['exam_date']! as String),
    j['daily_minutes']! as int,
    [
      for (final a in j['activities']! as List)
        PlanActivity.fromJson(asJson(a)),
    ],
    j['unscheduled_minutes']! as int,
  );

  final String id, revisionId;
  final DateTime examDate;
  final int dailyMinutes, unscheduledMinutes;
  final List<PlanActivity> activities;
}

@immutable
class Note {
  const Note(
    this.id,
    this.chapterTitle,
    this.pageLabel,
    this.quote,
    this.body,
    this.updatedAt,
  );

  factory Note.fromJson(Map<String, Object?> j) => Note(
    j['id']! as String,
    j['chapter_title']! as String,
    j['printed_page_label'] as String?,
    j['quote'] as String?,
    j['body']! as String,
    DateTime.parse(j['updated_at']! as String),
  );

  final String id, chapterTitle, body;
  final String? pageLabel, quote;
  final DateTime updatedAt;
}

@immutable
class Deck {
  const Deck(this.id, this.title, this.cards, this.due);

  factory Deck.fromJson(Map<String, Object?> j) => Deck(
    j['id']! as String,
    j['title']! as String,
    j['card_count']! as int,
    j['due_count']! as int,
  );

  final String id, title;
  final int cards, due;

  bool get mistakes => id.startsWith('mistakes-');
}

@immutable
class StudyCard {
  const StudyCard(this.id, this.front, this.back, this.state, this.weak);

  factory StudyCard.fromJson(Map<String, Object?> j) => StudyCard(
    j['id']! as String,
    j['front']! as String,
    j['back']! as String,
    j['state']! as String,
    j['weak_concept'] as bool? ?? false,
  );

  final String id, front, back, state;
  final bool weak;
}

String _date(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class LearningRepository {
  LearningRepository(this._api);

  final ApiClient _api;

  static String _id(String id) => Uri.encodeComponent(id);

  List<T> _items<T>(Object? d, T Function(Map<String, Object?>) parse) => [
    for (final i in asJson(d)['items']! as List) parse(asJson(i)),
  ];

  Future<List<Mastery>> mastery() async => (await _api.get(
    '/v1/learning/mastery?limit=100',
    (d) => _items(d, Mastery.fromJson),
  )).data;

  Future<List<Recommendation>> recommendations() async => (await _api.get(
    '/v1/learning/recommendations',
    (d) => _items(d, Recommendation.fromJson),
  )).data;

  Future<Analytics> analytics() async => (await _api.get(
    '/v1/learning/analytics',
    (d) => Analytics.fromJson(asJson(d)),
  )).data;

  /// Null when the learner has not made a plan yet.
  Future<StudyPlan?> plan() async {
    try {
      return (await _api.get(
        '/v1/learning/study-plan',
        (d) => StudyPlan.fromJson(asJson(d)),
      )).data;
    } on ApiException catch (e) {
      if (e.code == ApiErrorCode.notFound) return null;
      rethrow;
    }
  }

  Future<StudyPlan> createPlan({
    required String revisionId,
    required List<String> chapterIds,
    required DateTime examDate,
    required int dailyMinutes,
  }) async => (await _api.post('/v1/learning/study-plan', {
    'revision_id': revisionId,
    'chapter_ids': chapterIds,
    'exam_date': _date(examDate),
    'daily_minutes': dailyMinutes,
  }, (d) => StudyPlan.fromJson(asJson(d)))).data;

  Future<StudyPlan> updateActivity(
    String id, {
    String? status,
    DateTime? day,
  }) async => (await _api.patch(
    '/v1/learning/study-plan/activities/${_id(id)}',
    {'status': ?status, if (day != null) 'day': _date(day)},
    (d) => StudyPlan.fromJson(asJson(d)),
  )).data;

  Future<StudyPlan> recalculate() async => (await _api.post(
    '/v1/learning/study-plan/recalculate',
    const <String, Object?>{},
    (d) => StudyPlan.fromJson(asJson(d)),
  )).data;

  Future<List<Note>> notes({String query = ''}) async => (await _api.get(
    '/v1/notes?limit=100${query.trim().isEmpty ? '' : '&q=${Uri.encodeQueryComponent(query.trim())}'}',
    (d) => _items(d, Note.fromJson),
  )).data;

  Future<Note> addNote({
    required String id,
    required String revisionId,
    String? chapterId,
    String? pageId,
    String? quote,
    required String body,
  }) async => (await _api.post('/v1/notes', {
    'id': id,
    'revision_id': revisionId,
    'chapter_id': ?chapterId,
    'page_id': ?pageId,
    'quote': ?quote,
    'body': body,
  }, (d) => Note.fromJson(asJson(d)))).data;

  Future<Note> editNote(String id, String body) async => (await _api.patch(
    '/v1/notes/${_id(id)}',
    {'body': body},
    (d) => Note.fromJson(asJson(d)),
  )).data;

  Future<void> deleteNote(String id) async =>
      _api.delete('/v1/notes/${_id(id)}', (d) => d);

  Future<List<Deck>> decks() async => (await _api.get(
    '/v1/flashcards/decks',
    (d) => _items(d, Deck.fromJson),
  )).data;

  Future<Deck> addDeck(String id, String title, {String? revisionId}) async =>
      (await _api.post('/v1/flashcards/decks', {
        'id': id,
        'title': title,
        'revision_id': ?revisionId,
      }, (d) => Deck.fromJson(asJson(d)))).data;

  Future<void> addCard(
    String id,
    String deckId,
    String front,
    String back,
  ) async => _api.post('/v1/flashcards/cards', {
    'id': id,
    'deck_id': deckId,
    'front': front,
    'back': back,
  }, (d) => d);

  Future<({List<StudyCard> cards, int due, int reviewedToday})> queue() async =>
      (await _api.get('/v1/flashcards/queue', (d) {
        final j = asJson(d);
        return (
          cards: [
            for (final c in j['cards']! as List) StudyCard.fromJson(asJson(c)),
          ],
          due: j['due_count']! as int,
          reviewedToday: j['reviewed_today']! as int,
        );
      })).data;

  Future<void> review(String cardId, int rating, int durationMs) async =>
      _api.post('/v1/flashcards/cards/${_id(cardId)}/reviews', {
        'rating': rating,
        'duration_ms': durationMs,
      }, (d) => d);

  Future<int> cardsFromMistakes(String revisionId) async => (await _api.post(
    '/v1/flashcards/from-mistakes',
    {'revision_id': revisionId},
    (d) => asJson(d)['created']! as int,
  )).data;
}

/// Null in demo (offline) mode: these features need the learner's server-side records.
final learningRepositoryProvider = Provider<LearningRepository?>((ref) {
  ref.watch(
    sessionOwnerProvider,
  ); // a new learner never sees the previous one's records
  if (!ref.watch(usesApiProvider)) return null;
  return LearningRepository(ref.watch(apiClientProvider));
});

final analyticsProvider = FutureProvider.autoDispose<Analytics?>((ref) async {
  return ref.watch(learningRepositoryProvider)?.analytics();
});

final recommendationsProvider =
    FutureProvider.autoDispose<List<Recommendation>>((ref) async {
      return await ref.watch(learningRepositoryProvider)?.recommendations() ??
          const [];
    });

final studyPlanProvider = FutureProvider.autoDispose<StudyPlan?>((ref) async {
  return ref.watch(learningRepositoryProvider)?.plan();
});

class NotesQuery extends Notifier<String> {
  @override
  String build() => '';

  void set(String query) => state = query;
}

final notesQueryProvider = NotifierProvider<NotesQuery, String>(NotesQuery.new);

final notesProvider = FutureProvider.autoDispose<List<Note>>((ref) async {
  final query = ref.watch(notesQueryProvider);
  return await ref.watch(learningRepositoryProvider)?.notes(query: query) ??
      const [];
});

final decksProvider = FutureProvider.autoDispose<List<Deck>>((ref) async {
  return await ref.watch(learningRepositoryProvider)?.decks() ?? const [];
});
