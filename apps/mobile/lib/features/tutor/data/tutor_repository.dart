import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/models.dart';
import '../../../core/content/text_spans.dart';

/// What the teacher may search. Mirrors contract `Scope`.
@immutable
class TutorScope {
  const TutorScope({required this.book, this.chapter});

  final Book book;

  /// Null searches the whole book.
  final Chapter? chapter;

  Map<String, Object?> toJson() => {
    'grade': book.grades.first,
    'medium': 'bangla',
    'track': 'general_secondary',
    'edition_id': book.editionId,
    'book_id': book.id,
    'chapter_ids': [?chapter?.id],
    'revision_id': ?book.revisionId,
  };

  @override
  bool operator ==(Object other) =>
      other is TutorScope &&
      other.book.id == book.id &&
      other.chapter?.id == chapter?.id;

  @override
  int get hashCode => Object.hash(book.id, chapter?.id);
}

/// Events a turn produces, mapped from the contract stream (`status`, `complete`).
sealed class TutorEvent {
  const TutorEvent();
}

class TutorStage extends TutorEvent {
  const TutorStage(this.stage);

  /// Contract `StatusData.stage`: retrieving, verifying, answering.
  final String stage;
}

class TutorCompleted extends TutorEvent {
  const TutorCompleted(this.answer, {required this.isMock});

  final TutorAnswer answer;

  /// From the event envelope: a mock answer is never presented as live AI output.
  final bool isMock;
}

abstract interface class TutorRepository {
  /// Errors arrive as [ApiException] on the stream.
  Stream<TutorEvent> ask({
    required String question,
    required TutorScope scope,
    required String language,
  });
}

/// Deterministic demonstration tutor over the bundled demo book. Exact catalogue questions
/// get prepared extractive answers; everything else abstains. No model or network call.
class DemoTutorRepository implements TutorRepository {
  DemoTutorRepository(
    this._bundle, {
    this.step = const Duration(milliseconds: 450),
  });

  final Future<DemoBundle> Function() _bundle;
  final Duration step;

  static String normalize(String q) => q
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'[\s?？।]+$'), '');

  @override
  Stream<TutorEvent> ask({
    required String question,
    required TutorScope scope,
    required String language,
  }) async* {
    final bundle = await _bundle();
    yield const TutorStage('retrieving');
    await Future<void>.delayed(step);
    yield const TutorStage('verifying');
    await Future<void>.delayed(step);
    final key = normalize(question);
    TutorAnswer? answer;
    for (final entry in bundle.tutor['questions']! as List) {
      final item = asJson(entry);
      if (normalize(item['question']! as String) == key) {
        answer = TutorAnswer.fromJson(asJson(item['answer']));
      }
    }
    answer ??= TutorAnswer.fromJson(asJson(bundle.tutor['not_found']));
    // Re-check every quote against its page; a mismatch is downgraded, never shown as matched.
    yield TutorCompleted(
      answer.withCitations([
        for (final c in answer.citations)
          switch (bundle.pages[c.sourcePageId]) {
            final page? when checkEvidence(c, page) == EvidenceMatch.matched =>
              c,
            _ => c.withStatus(Citation.unverified),
          },
      ]),
      isMock: true,
    );
  }

  /// Prepared questions to offer as suggestions.
  static Future<List<String>> suggestions(DemoBundle bundle) async => [
    for (final s in (bundle.tutor['suggestions'] as List? ?? const []))
      s as String,
  ];
}

/// Contract tutor flow over the existing Dio client: create a session for the scope, post the
/// turn with an Idempotency-Key, then read its server-sent events.
class ApiTutorRepository implements TutorRepository {
  ApiTutorRepository(this._api);

  final ApiClient _api;
  final _sessions = <TutorScope, String>{};
  final _random = Random.secure();

  String _idempotencyKey() =>
      List.generate(24, (_) => _random.nextInt(16).toRadixString(16)).join();

  @override
  Stream<TutorEvent> ask({
    required String question,
    required TutorScope scope,
    required String language,
  }) async* {
    final session = _sessions[scope] ??= (await _api.post(
      '/v1/tutor/sessions',
      {'scope': scope.toJson(), 'mode': 'explain'},
      (data) => asJson(data)['id']! as String,
    )).data;
    final turn = await _api.post(
      '/v1/tutor/sessions/${Uri.encodeComponent(session)}/turns',
      {
        'question': question,
        'language': language,
        'allow_broader_scope': false,
      },
      (data) => asJson(data),
      headers: {'Idempotency-Key': _idempotencyKey()},
    );
    final path =
        turn.data['events_path'] as String? ??
        '/v1/tutor/turns/${Uri.encodeComponent(turn.data['id']! as String)}/events';
    await for (final event in _api.events(path)) {
      final data = asJson(event['data'] ?? const <String, Object?>{});
      switch (event['event']) {
        case 'status':
          yield TutorStage(data['stage']! as String);
        case 'complete':
          yield TutorCompleted(
            TutorAnswer.fromJson(data),
            isMock: event['status'] != 'live',
          );
          return;
        case 'error':
          throw ApiException(
            data['code'] as String? ?? ApiErrorCode.internalError,
            retryable: data['retryable'] == true,
          );
      }
    }
    throw const ApiException(ApiErrorCode.badResponse);
  }
}

final tutorRepositoryProvider = Provider<TutorRepository>((ref) {
  if (dataSource == 'api') {
    return ApiTutorRepository(ref.watch(apiClientProvider));
  }
  return DemoTutorRepository(() => ref.read(demoBundleProvider.future));
});

final tutorSuggestionsProvider = FutureProvider<List<String>>((ref) async {
  if (dataSource == 'api') return const [];
  return DemoTutorRepository.suggestions(
    await ref.watch(demoBundleProvider.future),
  );
});
