// NCTB practice pilot: AI-generated questions carry their own notice on the practice, attempt
// and result screens; demonstration ("mock") and unknown provenance keep the demo notice.
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../core/backend_contract_test.dart' show json, raw;
import 'practice_test.dart';
import 'reader_journey_test.dart' show tapVisible;

const aiNotice = 'AI-generated practice questions';
const demoNotice = "Adhyay's demonstration book";

class ProvenanceServer extends PracticeServer {
  ProvenanceServer(this.provenance, {this.officialBook = false});

  final Object? provenance;
  final bool officialBook;

  @override
  Map<String, Object?> get set {
    final base = super.set;
    return {
      ...base,
      'questions': [
        for (final q in base['questions']! as List)
          {
            ...(q as Map).cast<String, Object?>(),
            'provenance_status': provenance,
          },
      ],
    };
  }

  @override
  Future<ResponseBody> handle(RequestOptions o) {
    if (officialBook &&
        o.uri.path == '/v1/catalog/books' &&
        o.headers['Authorization'] is String) {
      requests.add(o);
      final books = raw('books');
      final data = (books['data']! as Map).cast<String, Object?>();
      return Future.value(
        json({
          ...books,
          'data': {
            ...data,
            'items': [
              for (final b in data['items']! as List)
                {
                  ...(b as Map).cast<String, Object?>(),
                  'provenance_status': 'unverified',
                  'rights_status': 'learner_copy',
                },
            ],
          },
        }),
      );
    }
    return super.handle(o);
  }
}

Future<void> answerAllAndSubmit(WidgetTester tester) async {
  await pick(tester, 'Water vapour');
  await tapVisible(tester, find.text('Review answers').first);
  await tapVisible(tester, find.text('Submit answers'));
  await confirm(tester);
}

void main() {
  testWidgets('AI-generated questions show the AI notice while answering and '
      'on the result, never the demonstration notice', (tester) async {
    await pumpPractice(tester, ProvenanceServer('ai_generated'));
    await start(tester);
    expect(find.textContaining(aiNotice), findsOneWidget);
    expect(find.textContaining(demoNotice), findsNothing);
    await answerAllAndSubmit(tester);
    expect(find.text('1 of 3 correct'), findsOneWidget);
    expect(find.textContaining(aiNotice), findsOneWidget);
    expect(find.textContaining(demoNotice), findsNothing);
  });

  testWidgets('an official book never shows the demonstration notice', (
    tester,
  ) async {
    await pumpPractice(
      tester,
      ProvenanceServer('ai_generated', officialBook: true),
    );
    // The AI pilot is disabled: official practice is generated from the learner's copy.
    expect(find.textContaining('Generated from your textbook'), findsWidgets);
    expect(find.textContaining(demoNotice), findsNothing);
  });

  for (final provenance in <Object?>['mock', 'teacher_checked_v9', null, 7]) {
    testWidgets('provenance $provenance keeps the demonstration notice', (
      tester,
    ) async {
      await pumpPractice(tester, ProvenanceServer(provenance));
      expect(find.textContaining(demoNotice), findsOneWidget);
      await start(tester);
      expect(find.textContaining(aiNotice), findsNothing);
      await answerAllAndSubmit(tester);
      expect(find.text('1 of 3 correct'), findsOneWidget);
      expect(find.textContaining(demoNotice), findsOneWidget);
      expect(find.textContaining(aiNotice), findsNothing);
    });
  }
}
