// F-04: typed practice questions and timed exams on the wire.
import 'package:adhyay/core/progress/practice_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('typed questions parse with their unit and no options', () {
    final q = PracticeQuestion.fromJson({
      'id': 'q1',
      'prompt': 'How many chambers does the heart have?',
      'kind': 'numeric',
      'options': <Object?>[],
      'unit': 'chambers',
    });
    expect(q.typed, isTrue);
    expect(q.unit, 'chambers');
    final old = PracticeQuestion.fromJson({
      'id': 'q2',
      'prompt': 'p',
      'options': [
        {'id': 'a', 'text': 'A'},
      ],
    });
    expect(old.kind, 'mcq'); // older servers send no kind
  });

  test('a timed exam carries its time limit', () {
    final set = PracticeSet.fromJson({
      'id': 's',
      'scope': {
        'chapter_ids': ['c'],
        'book_id': 'b',
        'revision_id': 'r',
      },
      'questions': <Object?>[],
      'use': 'timed_exam',
      'time_limit_seconds': 600,
    });
    expect(set.timeLimitSeconds, 600);
  });

  test(
    'a typed result has no option key but shows the given and expected answer',
    () {
      final item = GradedItem.fromJson({
        'question_id': 'q1',
        'selected_option_id': null,
        'correct_option_id': null,
        'kind': 'numeric',
        'given': '৪',
        'expected': '4 chambers',
        'correct': true,
        'rationale': 'The heart has four chambers.',
        'citations': <Object?>[],
      });
      expect(item.correctOption, isNull);
      expect(item.given, '৪');
      expect(item.expected, '4 chambers');
    },
  );
}
