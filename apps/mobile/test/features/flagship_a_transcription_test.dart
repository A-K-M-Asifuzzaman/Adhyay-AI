// Scanned maths exercises: a provisional reading is checked, confirmed or corrected, and
// solved as a follow-up; a failed reading asks the learner to type it. Synthetic payloads only.
import 'package:adhyay/app/theme/theme.dart';
import 'package:adhyay/core/content/models.dart';
import 'package:adhyay/features/tutor/data/answer_extras.dart';
import 'package:adhyay/features/tutor/data/tutor_repository.dart';
import 'package:adhyay/features/tutor/presentation/answer_extras_view.dart';
import 'package:adhyay/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart' show pumpApp;
import 'aurora_teacher_test.dart' show ControlledTutor;
import 'reader_journey_test.dart' show tapNav, tapVisible;

Map<String, Object?> _transcription(String status) => {
  'status': status,
  'problem_text': '(ক) 2x+3=7',
  'math_expression': status == 'failed' ? null : '2x+3=7',
  'read_method': 'page_image_local_model',
  'page_id': 'demo-page-2',
  'printed_page': '19',
  'checks': [
    {'name': 'parses', 'passed': true},
    {'name': 'balanced', 'passed': false},
  ],
  'models': ['local-ocr'],
};

TutorAnswer _answer(String status, Map<String, Object?> extra) =>
    TutorAnswer.fromJson({
      'answer_status': status,
      'text': 'Synthetic.',
      'claims': <Object?>[],
      'citations': <Object?>[],
      'limitations': <Object?>[],
      ...extra,
    });

Widget _host(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.light),
  locale: const Locale('en'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  test('transcription and action parse; malformed checks are dropped', () {
    final a = _answer('needs_clarification', {
      'transcription': {
        ..._transcription('provisional'),
        'checks': [
          {'name': 'parses', 'passed': true},
          {'name': 'x'},
        ],
      },
      'action': {'intent': 'practice', 'chapter_id': 'c-1'},
    });
    final t = a.transcription!;
    expect(
      (t.provisional, t.editable, t.pageId, t.printedPage),
      (true, '2x+3=7', 'demo-page-2', '19'),
    );
    expect(t.checks.single.name, 'parses');
    expect(a.actionIntent, 'practice');
    expect(_answer('grounded', const {}).transcription, isNull);
  });

  testWidgets('edited reading: Confirm is off, Edit and solve sends the edit', (
    tester,
  ) async {
    final sent = <String>[];
    var opened = 0;
    final t = _answer('needs_clarification', {
      'transcription': _transcription('provisional'),
    }).transcription!;
    await tester.pumpWidget(
      _host(
        TranscriptionCard(
          transcription: t,
          onSolve: sent.add,
          onOpenPage: () => opened++,
        ),
      ),
    );
    expect(
      find.text('Read from the page image — please check'),
      findsOneWidget,
    );
    expect(find.text('balanced'), findsOneWidget);
    await tester.tap(find.text('Page 19'));
    expect(opened, 1);
    await tester.enterText(
      find.byKey(const ValueKey('transcription-field')),
      '2x+3=9',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('transcription-confirm')));
    expect(sent, isEmpty);
    await tester.tap(find.byKey(const ValueKey('transcription-edit-solve')));
    expect(sent, ['2x+3=9']);
  });

  testWidgets('failed reading: the learner types the problem', (tester) async {
    final sent = <String>[];
    final t = _answer('not_found', {
      'transcription': _transcription('failed'),
    }).transcription!;
    await tester.pumpWidget(
      _host(TranscriptionCard(transcription: t, onSolve: sent.add)),
    );
    expect(find.textContaining("couldn't read this problem"), findsOneWidget);
    expect(find.text('Confirm'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('transcription-solve')));
    expect(sent, isEmpty);
    await tester.enterText(
      find.byKey(const ValueKey('transcription-field')),
      'x+1=4',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('transcription-solve')));
    expect(sent, ['x+1=4']);
  });

  testWidgets(
    'AI Teacher: Confirm sends a follow-up; the confirmed answer shows the working',
    (tester) async {
      final tutor = ControlledTutor();
      await pumpApp(tester, tutor: tutor);
      await tapNav(tester, 'AI Teacher');
      await tester.enterText(find.byType(TextField), 'page 19 exercise 1(a)');
      await tester.pump();
      await tester.tap(find.byTooltip('Send question'));
      await tester.pump();
      tutor.attempts.single
        ..turnId = 'turn-1'
        ..sessionId = 'session-1';
      tutor.streams.single.add(
        TutorCompleted(
          _answer('needs_clarification', {
            'transcription': _transcription('provisional'),
          }),
          isMock: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Read from the page image — please check'),
        findsOneWidget,
      );
      await tapVisible(
        tester,
        find.byKey(const ValueKey('transcription-confirm')),
      );
      expect(tutor.attempts, hasLength(2));
      expect(tutor.attempts.last.question, '2x+3=7');
      expect(tutor.attempts.last.followUpTo, 'turn-1');

      tutor.streams.last.add(
        TutorCompleted(
          _answer('not_found', {
            'transcription': _transcription('confirmed'),
            'math': {
              'steps': ['2x = 4', 'x = 2'],
              'final_answer': 'x = 2',
              'check': {'method': 'substitution', 'passed': true},
            },
            'action': {'intent': 'practice', 'chapter_id': 'demo-ch-1'},
          }),
          isMock: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Problem confirmed'), findsOneWidget);
      expect(find.text('x = 2'), findsWidgets);
      expect(find.text('Check passed'), findsOneWidget);
      expect(find.text('Practise similar'), findsOneWidget);
    },
  );
}
