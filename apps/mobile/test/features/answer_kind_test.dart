// Phase E-02: the five AI Teacher response states, their labels in both languages, and that
// a checked AI explanation still numbers its sources and opens the real page.
import 'package:adhyay/core/content/models.dart';
import 'package:adhyay/features/reader/presentation/source_page_screen.dart';
import 'package:adhyay/features/tutor/data/tutor_repository.dart';
import 'package:adhyay/features/tutor/presentation/teacher_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import 'answer_authorization_test.dart' show answer;
import 'aurora_teacher_test.dart' show ControlledTutor;
import 'reader_journey_test.dart' show tapNav, tapVisible;

/// The contract's grounded answer, re-labelled as the server would send each state.
TutorAnswer as({
  String support = 'excerpt_only',
  String? notice,
  bool abstain = false,
}) {
  final a = answer();
  if (abstain) {
    return TutorAnswer(
      status: 'not_found',
      text: 'The selected chapters do not answer this question.',
      claims: const [],
      citations: const [],
      limitations: const [],
      notice: notice,
    );
  }
  return TutorAnswer(
    status: a.status,
    text: a.text,
    claims: [
      for (final c in a.claims)
        Claim(text: c.text, citationIds: c.citationIds, supportStatus: support),
    ],
    citations: a.citations,
    limitations: a.limitations,
    notice: notice,
  );
}

Future<ControlledTutor> _ask(
  WidgetTester tester,
  TutorAnswer reply, {
  required bool isMock,
  String locale = 'en',
  FakePdfRenderer? pdf,
}) async {
  final tutor = ControlledTutor();
  await pumpApp(
    tester,
    tutor: tutor,
    pdf: pdf,
    prefs: {'settings.locale': locale, 'settings.reduce_motion': true},
  );
  await tapNav(tester, locale == 'bn' ? 'এআই শিক্ষক' : 'AI Teacher');
  await tester.enterText(find.byType(TextField), 'Explain evaporation.');
  await tester.pump();
  await tester.tap(
    find.byTooltip(locale == 'bn' ? 'প্রশ্ন পাঠাও' : 'Send question'),
  );
  await tester.pump();
  tutor.streams.single.add(TutorCompleted(reply, isMock: isMock));
  await tester.pumpAndSettle();
  return tutor;
}

void main() {
  test('the server payload decides the state', () {
    Map<String, Object?> json(String support, [String? notice]) => {
      'answer_status': 'grounded',
      'text': 't',
      'claims': [
        {'text': 't', 'citation_ids': <String>[], 'support_status': support},
      ],
      'citations': <Object>[],
      'limitations': <String>[],
      'notice': notice,
    };
    expect(
      TutorAnswer.fromJson(json('model_cited')).kind,
      AnswerKind.checkedExplanation,
    );
    expect(
      TutorAnswer.fromJson(json('excerpt_only')).kind,
      AnswerKind.textbookExcerpt,
    );
    expect(
      TutorAnswer.fromJson(json('excerpt_only', 'ai_unavailable')).kind,
      AnswerKind.explanationUnavailable,
    );
    expect(
      TutorAnswer.fromJson(json('excerpt_only', 'usage_limit')).kind,
      AnswerKind.usageLimitReached,
    );
    expect(as(abstain: true).kind, AnswerKind.insufficientEvidence);
    expect(
      as(abstain: true, notice: 'usage_limit').kind,
      AnswerKind.usageLimitReached,
    );
    // An older server that sends no support status is read as the book's own words.
    final legacy = json('x')
      ..['claims'] = [
        {'text': 't', 'citation_ids': <String>[]},
      ];
    expect(TutorAnswer.fromJson(legacy).kind, AnswerKind.textbookExcerpt);
  });

  const en = {
    AnswerKind.checkedExplanation:
        'AI explanation, checked against the cited pages',
    AnswerKind.textbookExcerpt: "The textbook's own words",
    AnswerKind.explanationUnavailable: 'AI explanation unavailable right now',
    AnswerKind.usageLimitReached: 'AI explanation limit reached',
    AnswerKind.misconceptionCorrected: 'Your book says otherwise',
  };
  const bn = {
    AnswerKind.checkedExplanation:
        'এআই ব্যাখ্যা, উদ্ধৃত পৃষ্ঠার সাথে মিলিয়ে দেখা',
    AnswerKind.textbookExcerpt: 'বইয়ের নিজের কথা',
    AnswerKind.explanationUnavailable:
        'এই মুহূর্তে এআই ব্যাখ্যা পাওয়া যাচ্ছে না',
    AnswerKind.usageLimitReached: 'এআই ব্যাখ্যার সীমা শেষ',
    AnswerKind.misconceptionCorrected: 'বইয়ে অন্যভাবে বলা আছে',
  };
  final cases = {
    AnswerKind.checkedExplanation: (as(support: 'model_cited'), false),
    AnswerKind.textbookExcerpt: (as(), false),
    AnswerKind.explanationUnavailable: (as(notice: 'ai_unavailable'), true),
    AnswerKind.usageLimitReached: (as(notice: 'usage_limit'), true),
    AnswerKind.misconceptionCorrected: (as(notice: 'misconception'), true),
  };

  for (final locale in ['en', 'bn']) {
    for (final MapEntry(key: kind, value: (reply, isMock)) in cases.entries) {
      testWidgets('$kind is labelled in $locale and keeps its sources', (
        tester,
      ) async {
        await _ask(tester, reply, isMock: isMock, locale: locale);
        final label = (locale == 'bn' ? bn : en)[kind]!;
        expect(find.text(label), findsOneWidget);
        expect(find.byType(AnswerKindNote), findsOneWidget);
        // A textbook-mode notice is never presented as a prepared demo answer.
        expect(
          find.text('Prepared demonstration answer, not generated live'),
          findsNothing,
        );
        // Sources stay numbered in order of first use: marks in the text, plates 1..n below.
        final mark = locale == 'bn' ? '১' : '1';
        // Visible text, not the semantics label ("source 1") that toPlainText() prefers.
        final visible = [
          for (final w in tester.widgetList<RichText>(
            find.byType(RichText, skipOffstage: false),
          ))
            w.text.toPlainText(includeSemanticsLabels: false),
        ];
        expect(visible.where((t) => t.contains('[$mark]')), isNotEmpty);
        final plates = tester.widgetList<EvidencePlate>(
          find.byType(EvidencePlate, skipOffstage: false),
        );
        expect(
          [for (final p in plates) p.number],
          [for (var i = 1; i <= plates.length; i++) i],
        );
        final semantics = tester.getSemantics(find.byType(AnswerKindNote));
        expect(semantics.label, startsWith(label));
      });
    }
  }

  testWidgets('no evidence with a notice says so, without claims or sources', (
    tester,
  ) async {
    await _ask(
      tester,
      as(abstain: true, notice: 'ai_unavailable'),
      isMock: true,
    );
    expect(find.text('AI explanation unavailable right now'), findsOneWidget);
    expect(find.text("Your book doesn't answer this"), findsOneWidget);
    expect(find.text('Sources'), findsNothing);
  });

  testWidgets('a plain abstention keeps its existing look (no new label)', (
    tester,
  ) async {
    await _ask(tester, as(abstain: true), isMock: true);
    expect(find.byType(AnswerKindNote), findsNothing);
    expect(find.text("Your book doesn't answer this"), findsOneWidget);
  });

  testWidgets('prepared demo answers keep the demo label and no AI label', (
    tester,
  ) async {
    await _ask(tester, as(), isMock: true);
    expect(
      find.text('Prepared demonstration answer, not generated live'),
      findsOneWidget,
    );
    expect(find.byType(AnswerKindNote), findsNothing);
  });

  testWidgets('a checked AI explanation opens the cited page', (tester) async {
    final pdf = FakePdfRenderer();
    final reply = as(support: 'model_cited');
    await _ask(tester, reply, isMock: false, pdf: pdf);
    final page = reply.citations.first.printedPageLabel;
    await tapVisible(tester, find.text('Open page $page').first);
    expect(find.byType(SourcePageScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text(en[AnswerKind.checkedExplanation]!), findsOneWidget);
  });

  testWidgets(
    'a live answer and its label survive backgrounding and resuming',
    (tester) async {
      final tutor = await _ask(
        tester,
        as(support: 'model_cited'),
        isMock: false,
      );
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.text(en[AnswerKind.checkedExplanation]!), findsOneWidget);
      expect(tutor.attempts, hasLength(1), reason: 'resuming never re-asks');
    },
  );

  testWidgets('dark theme renders every state', (tester) async {
    for (final (reply, isMock) in cases.values) {
      final tutor = ControlledTutor();
      await pumpApp(
        tester,
        tutor: tutor,
        prefs: {'settings.theme_mode': 'dark', 'settings.reduce_motion': true},
      );
      await tapNav(tester, 'AI Teacher');
      await tester.enterText(find.byType(TextField), 'Explain evaporation.');
      await tester.pump();
      await tester.tap(find.byTooltip('Send question'));
      await tester.pump();
      tutor.streams.single.add(TutorCompleted(reply, isMock: isMock));
      await tester.pumpAndSettle();
      expect(find.byType(AnswerKindNote), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
