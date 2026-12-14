// Flagship E: an official book's chapter offers practice generated from the learner's own
// textbook, in a chosen format, labelled as not official NCTB or teacher-reviewed, and the
// result offers similar practice.
import 'dart:convert';

import 'package:adhyay/features/practice/presentation/practice_screen.dart'
    show generatedPracticeProvider;
import 'package:flutter_test/flutter_test.dart';

import 'practice_ai_notice_test.dart' show ProvenanceServer, answerAllAndSubmit;
import 'practice_test.dart';
import 'reader_journey_test.dart' show tapVisible;

const label =
    'Generated from your textbook — not official NCTB or teacher-reviewed';

Map<String, Object?> body(Object? data) =>
    (data is String ? jsonDecode(data) : data)! as Map<String, Object?>;

final on = [generatedPracticeProvider.overrideWithValue(true)];

void main() {
  testWidgets('an official chapter generates practice in the chosen format', (
    tester,
  ) async {
    final server = ProvenanceServer('auto_generated', officialBook: true);
    await pumpPractice(tester, server, overrides: on);
    expect(find.text('Start practice'), findsNothing);
    expect(find.text('Question format'), findsWidgets);
    await tapVisible(tester, find.text('Multiple choice').first);
    await tapVisible(
      tester,
      find.text('Generate practice for this chapter').first,
    );
    final sent = body(server.posts('/v1/assessments').single.data);
    expect(sent['generate'], 'mcq');
    expect(sent['difficulty'], 'any');
    expect(find.text('Question 1 of 3'), findsOneWidget);
    expect(find.text(label), findsOneWidget); // on the attempt
    await answerAllAndSubmit(tester);
    expect(find.text(label), findsOneWidget); // on the result
    await tapVisible(tester, find.text('Practise similar questions'));
    final again = body(server.posts('/v1/assessments').last.data);
    expect(server.posts('/v1/assessments'), hasLength(2));
    expect(again['generate'], 'mcq');
    expect(again['scope'], isA<Map>());
  });

  testWidgets('the demonstration book keeps its bank and generates end to end '
      'with the flag off', (tester) async {
    final server = ProvenanceServer('auto_generated');
    await pumpPractice(tester, server);
    expect(find.text('Start practice'), findsWidgets); // the written bank stays
    await tapVisible(tester, find.text('Fill in the blank').first);
    await tapVisible(
      tester,
      find.text('Generate practice for this chapter').first,
    );
    final sent = body(server.posts('/v1/assessments').single.data);
    expect(sent['generate'], 'fill_blank');
    expect(sent['difficulty'], 'any');
    expect(find.text('Question 1 of 3'), findsOneWidget);
    expect(find.text(label), findsOneWidget);
    await answerAllAndSubmit(tester);
    expect(find.text(label), findsOneWidget);
    expect(find.text('Practise similar questions'), findsOneWidget);
  });

  testWidgets('off by default: an official chapter has no generate entry', (
    tester,
  ) async {
    await pumpPractice(
      tester,
      ProvenanceServer('ai_generated', officialBook: true),
    );
    expect(find.text('Generate practice for this chapter'), findsNothing);
    expect(find.text('Question format'), findsNothing);
    expect(find.textContaining('Generated from your textbook'), findsNothing);
    expect(find.text('Start practice'), findsWidgets);
  });
}
