import 'dart:async';

import 'package:adhyay/app/app.dart';
import 'package:adhyay/app/router.dart';
import 'package:adhyay/core/content/access_policy.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/progress/practice_repository.dart';
import 'package:adhyay/features/practice/presentation/practice_screen.dart';
import 'package:adhyay/shared/widgets/evidence_plate.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../security/exposure_and_privacy_test.dart'
    show away, back, cover, lifecycle, spokenLabels;
import 'backend_mode_test.dart' show routerOf;
import 'practice_test.dart'
    show PracticeServer, confirm, pick, pumpPractice, start;
import 'reader_journey_test.dart' show tapVisible;

const rationale = 'The page says so (demonstration).';
const excerpt = 'Evaporation changes liquid water into water vapour.';

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(AdhyayApp)));

Future<void> _review(WidgetTester tester) =>
    tapVisible(tester, find.text('Review answers').first);

Future<void> _submit(WidgetTester tester) async {
  await _review(tester);
  await tapVisible(tester, find.text('Submit answers'));
  await confirm(tester);
}

class LongAssessment extends PracticeServer {
  @override
  Map<String, Object?> get set {
    final original = super.set;
    return {
      ...original,
      'questions': [
        for (var i = 1; i <= 20; i++)
          {
            'id': 'long-$i',
            'prompt': 'পরীক্ষণ $i · Explain 6CO₂ + 6H₂O → C₆H₁₂O₆ + 6O₂.',
            'options': [
              {
                'id': 'yes',
                'text':
                    'সূর্যের আলোর উপস্থিতিতে সালোকসংশ্লেষণের বিক্রিয়াটি ঘটে।',
              },
              {'id': 'no', 'text': 'আলোর উপস্থিতিতে বিক্রিয়াটি ঘটে না।'},
            ],
          },
      ],
    };
  }
}

class _HeldAssessment extends PracticeServer {
  final release = Completer<void>();

  @override
  Future<ResponseBody> handle(RequestOptions request) async {
    if (request.method == 'GET' &&
        request.uri.path == '/v1/assessments/set-1') {
      await release.future;
    }
    return super.handle(request);
  }
}

void main() {
  testWidgets('the attempt frame stays mounted through permission changes', (
    tester,
  ) async {
    final server = _HeldAssessment();
    await pumpPractice(tester, server);
    final start = find.text('Start practice');
    await tester.ensureVisible(start);
    await tester.pumpAndSettle();
    await tester.tap(start.hitTestable());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    final page = find.byType(PracticePage);
    final frame = tester.widget<PracticePage>(page);
    expect(find.text('Question 1 of 3'), findsNothing);

    server.release.complete();
    await tester.pumpAndSettle();
    expect(tester.widget<PracticePage>(page), same(frame));
    expect(find.text('Question 1 of 3'), findsOneWidget);

    server.assessmentAllowed = false;
    _container(tester).read(catalogueEpochProvider.notifier).bump();
    await tester.pump();
    expect(find.text('Question 1 of 3'), findsNothing);
    await tester.pumpAndSettle();
    expect(tester.widget<PracticePage>(page), same(frame));
    expect(find.text('Question 1 of 3'), findsNothing);
  });

  testWidgets(
    'long 200% assessment reaches any question without changing the saved answer',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpPractice(
        tester,
        LongAssessment(),
        size: const Size(360, 640),
        textScale: 2,
      );
      await tapVisible(tester, find.text('Start practice'));
      final option = find.byType(RadioListTile<String>).first;
      await tapVisible(tester, option);
      await _review(tester);
      expect(find.text('Answered 1 of 20'), findsOneWidget);
      await tapVisible(tester, find.text('Question 20'));
      expect(find.text('Question 20 of 20'), findsOneWidget);
      expect(find.textContaining('6CO₂ + 6H₂O'), findsOneWidget);
      await _review(tester);
      await tapVisible(tester, find.text('Question 1'));
      expect(tester.widget<RadioListTile<String>>(option).selected, isTrue);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      expect(tester.takeException(), isNull);
      semantics.dispose();
    },
  );

  testWidgets(
    'result shows only the authorized grade and closes expanded evidence during refresh',
    (tester) async {
      final server = PracticeServer();
      await pumpPractice(tester, server);
      await start(tester);
      await pick(tester, 'Water vapour');
      await _submit(tester);
      expect(find.text('33%'), findsOneWidget);
      await tapVisible(tester, find.text('Read the excerpt').first);
      expect(find.text(excerpt), findsOneWidget);

      final pending = Completer<void>();
      server
        ..resultGate = pending.future
        ..resultsAllowed = false;
      _container(tester).read(catalogueEpochProvider.notifier).bump();
      await tester.pump();
      expect(find.text(excerpt), findsNothing);
      expect(find.text(rationale), findsNothing);
      expect(find.byType(EvidencePlate), findsNothing);
      await tester.pump(accessDeadline + const Duration(seconds: 1));
      expect(find.text('33%'), findsNothing);
      pending.complete();
      await tester.pumpAndSettle();
      expect(find.byType(EvidencePlate), findsNothing);
    },
  );

  testWidgets(
    'the opened original page follows result permission even when catalogue is readable',
    (tester) async {
      final server = PracticeServer();
      await pumpPractice(tester, server);
      await start(tester);
      await pick(tester, 'Water vapour');
      await _submit(tester);
      await tapVisible(tester, find.text('Source: page D-7').first);
      expect(find.textContaining('matches this page'), findsOneWidget);
      expect(
        server.catalogue.requests
            .lastWhere((request) => request.uri.path.contains('/citations/'))
            .uri
            .queryParameters['revision_id'],
        'demo-water-r1',
      );
      server.resultsAllowed = false;
      _container(tester).read(catalogueEpochProvider.notifier).bump();
      await tester.pumpAndSettle();
      expect(find.textContaining('matches this page'), findsNothing);
      expect(find.text('This source is no longer available'), findsOneWidget);
    },
  );

  testWidgets('a revoked assessment disables an already open confirmation', (
    tester,
  ) async {
    final server = PracticeServer();
    await pumpPractice(tester, server);
    await start(tester);
    await _review(tester);
    await tapVisible(tester, find.text('Submit answers'));
    server.assessmentAllowed = false;
    _container(tester).read(catalogueEpochProvider.notifier).bump();
    await tester.pumpAndSettle();
    final confirm = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(FilledButton),
    );
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    expect(server.posts('/submit'), isEmpty);
  });

  testWidgets(
    'submission stays pending, ignores a second activation and confirms once',
    (tester) async {
      final server = PracticeServer();
      final pending = Completer<void>();
      await pumpPractice(tester, server);
      await start(tester);
      await pick(tester, 'Water vapour');
      await _review(tester);
      await tapVisible(tester, find.text('Submit answers'));
      server.submitGate = pending.future;
      final button = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Submit answers'),
      );
      await tester.tap(button);
      await tester.pump();
      expect(find.byType(AlertDialog, skipOffstage: false), findsNothing);
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Submitting answers…'), findsOneWidget);
      expect(find.text('33%'), findsNothing);
      final disabled = find.ancestor(
        of: find.text('Submitting answers…'),
        matching: find.byType(FilledButton),
      );
      expect(tester.widget<FilledButton>(disabled).onPressed, isNull);
      await _container(
        tester,
      ).read(attemptProvider('attempt-1').notifier).submit();
      expect(server.posts('/submit'), hasLength(1));
      pending.complete();
      await tester.pumpAndSettle();
      expect(find.text('33%'), findsOneWidget);
      expect(server.posts('/submit'), hasLength(1));
    },
  );

  testWidgets(
    'history retains the recorded score after the authorization response strips its title',
    (tester) async {
      final server = PracticeServer();
      await pumpPractice(tester, server);
      await start(tester);
      await pick(tester, 'Water vapour');
      await _submit(tester);
      await tapVisible(tester, find.text('Back to practice'));
      expect(
        find.text('DEMONSTRATION CONTENT - Changes of state'),
        findsWidgets,
      );
      server.historyTitlesAllowed = false;
      _container(tester).read(catalogueEpochProvider.notifier).bump();
      await tester.pumpAndSettle();
      expect(find.text('Practice attempt'), findsOneWidget);
      expect(find.textContaining('1 of 3 correct'), findsOneWidget);
      expect(
        find.textContaining('Assessment details are unavailable.'),
        findsOneWidget,
      );
      expect(find.textContaining('Review result'), findsNothing);
    },
  );

  testWidgets('keyboard focus reaches an option and Space selects it', (
    tester,
  ) async {
    await pumpPractice(tester, PracticeServer(), size: const Size(768, 1024));
    await start(tester);
    final option = find.byType(RadioListTile<String>).first;
    bool optionFocused() {
      final focusedWidget = FocusManager.instance.primaryFocus?.context?.widget;
      return focusedWidget != null &&
          find
              .descendant(of: option, matching: find.byWidget(focusedWidget))
              .evaluate()
              .isNotEmpty;
    }

    for (var i = 0; i < 20 && !optionFocused(); i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
    }
    expect(optionFocused(), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(tester.widget<RadioListTile<String>>(option).selected, isTrue);
  });

  testWidgets(
    'progress drops history, topics and revision links during refresh',
    (tester) async {
      final server = PracticeServer();
      final event = {
        'kind': 'chapter_opened',
        'book_id': 'demo-water',
        'revision_id': 'demo-water-r1',
        'chapter_id': 'demo-r1-changes',
        'chapter_title': 'Recorded chapter',
        'recorded_at': '2026-11-07T10:00:00+00:00',
      };
      server.progress = {
        ...server.progress,
        'continue_reading': event,
        'history': [event],
        'weak_chapters': [
          {
            'book_id': 'demo-water',
            'revision_id': 'demo-water-r1',
            'chapter_id': 'demo-r1-changes',
            'chapter_title': 'Topic from a submitted attempt',
            'correct_count': 1,
            'total_count': 3,
            'attempt_id': 'attempt-1',
            'submitted_at': '2026-11-07T10:05:00+00:00',
          },
        ],
        'suggestions': [
          {
            'chapter_id': 'demo-r1-changes',
            'section_id': 'demo-r1-section-0',
            'section_title': 'Evaporation',
            'missed_count': 2,
            'evidence_attempt_id': 'attempt-1',
          },
        ],
      };
      await pumpPractice(tester, server);
      routerOf(tester).push(Routes.progress);
      await tester.pumpAndSettle();
      expect(find.text('Recorded chapter'), findsNWidgets(2));
      expect(find.text('Topic from a submitted attempt'), findsOneWidget);
      expect(find.text('Re-read “Evaporation” (2 missed)'), findsOneWidget);

      final pending = Completer<void>();
      server
        ..progressGate = pending.future
        ..progressAllowed = false;
      _container(tester).read(catalogueEpochProvider.notifier).bump();
      await tester.pump();
      expect(find.text('Recorded chapter'), findsNothing);
      expect(find.text('Topic from a submitted attempt'), findsNothing);
      expect(find.text('Re-read “Evaporation” (2 missed)'), findsNothing);
      pending.complete();
      await tester.pumpAndSettle();
      expect(find.text('Recorded chapter'), findsNothing);
    },
  );

  testWidgets(
    'background covers an open excerpt and resume rechecks the result',
    (tester) async {
      final server = PracticeServer();
      await pumpPractice(tester, server);
      await start(tester);
      await pick(tester, 'Water vapour');
      await _submit(tester);
      await tapVisible(tester, find.text('Read the excerpt').first);
      final semantics = tester.ensureSemantics();
      expect(find.text(excerpt), findsOneWidget);

      lifecycle(tester, away);
      await tester.pump();
      expect(cover, findsOneWidget);
      expect(
        spokenLabels(tester).any((label) => label.contains(excerpt)),
        isFalse,
      );
      server.resultsAllowed = false;
      lifecycle(tester, back);
      await tester.pumpAndSettle();
      expect(cover, findsNothing);
      expect(find.byType(EvidencePlate), findsNothing);
      expect(find.text(excerpt), findsNothing);
      semantics.dispose();
    },
  );

  testWidgets('a zero-question result has no score percentage or score ring', (
    tester,
  ) async {
    const empty = PracticeResult('attempt-1', 0, 0, []);
    expect(empty.fraction, isNull);
    final server = PracticeServer()
      ..submitted['attempt-1'] = (
        key: 'fixture',
        result: {
          'attempt_id': 'attempt-1',
          'correct_count': 0,
          'total_count': 0,
          'items': [],
        },
      );
    await pumpPractice(tester, server);
    routerOf(tester).push(Routes.practiceResult('set-1', 'attempt-1'));
    await tester.pumpAndSettle();
    expect(find.text('No score available'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
