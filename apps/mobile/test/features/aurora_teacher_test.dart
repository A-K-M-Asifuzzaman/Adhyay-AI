import 'dart:async';

import 'package:adhyay/app/app.dart';
import 'package:adhyay/app/router.dart';
import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/content/models.dart';
import 'package:adhyay/design/aurora/aurora_motion.dart';
import 'package:adhyay/features/tutor/application/teacher_controller.dart';
import 'package:adhyay/features/tutor/data/tutor_repository.dart';
import 'package:adhyay/features/tutor/presentation/teacher_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import 'answer_authorization_test.dart' show answer, credit;
import 'reader_journey_test.dart' show grounded, tapNav, tapVisible;

class ControlledTutor implements TutorRepository {
  // I-01B conversation/feedback/capability calls are not used here: any call fails loudly.
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  final attempts = <TutorAttempt>[];
  final streams = <StreamController<TutorEvent>>[];
  Future<TutorAnswer?> Function() verify = () async => null;

  @override
  Stream<TutorEvent> ask(TutorAttempt attempt) {
    attempts.add(attempt);
    final stream = StreamController<TutorEvent>();
    streams.add(stream);
    return stream.stream;
  }

  @override
  Future<TutorAnswer?> recheck(TutorAttempt attempt) => verify();
}

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(AdhyayApp)));

Future<void> _send(WidgetTester tester, String question) async {
  await tester.enterText(find.byType(TextField), question);
  await tester.pump();
  await tester.tap(find.byTooltip('Send question'));
  await tester.pump();
}

void main() {
  testWidgets(
    'context selection stays inside the current book and updates the actual request',
    (tester) async {
      final tutor = ControlledTutor();
      await pumpApp(tester, tutor: tutor);
      await tapNav(tester, 'AI Teacher');
      expect(find.text('Aurora Intelligence'), findsOneWidget);
      expect(find.text(grounded), findsOneWidget);
      await tapVisible(tester, find.text('Learning context'));
      await tapVisible(tester, find.text('উদ্ভিদের দেহে পরিবহন'));
      expect(
        find.text(grounded),
        findsNothing,
        reason: 'samples are scoped to the supported chapter',
      );
      await _send(tester, 'udbhider dehe pani kivabe jay?');
      expect(tutor.attempts.single.scope.chapter?.id, 'demo-ch-2');
      expect(
        tutor.attempts.single.scope.book.revisionId,
        demoBundle.book.revisionId,
      );
    },
  );

  testWidgets(
    'double tap starts once, Stop discards the draft stream, Retry reuses the turn',
    (tester) async {
      final tutor = ControlledTutor();
      await pumpApp(
        tester,
        tutor: tutor,
        prefs: {'settings.reduce_motion': true},
      );
      await tapNav(tester, 'AI Teacher');
      await _send(tester, grounded);
      await tester.tap(find.byTooltip('Send question'));
      expect(tutor.attempts, hasLength(1));
      tutor.streams.single
        ..add(const TutorStage('answering'))
        ..add(const TutorPartial('Unchecked learning draft.'));
      await tester.pumpAndSettle();
      expect(find.text('Draft answer, still being checked'), findsOneWidget);
      expect(find.text('Unchecked learning draft.'), findsOneWidget);
      expect(find.byType(EvidencePlate), findsNothing);
      final rings = tester.widgetList<CircularProgressIndicator>(
        find.byType(CircularProgressIndicator),
      );
      expect(
        rings.single.value,
        isNotNull,
        reason: 'motion preference applies to the stage indicator',
      );
      await tapVisible(tester, find.text('Stop'));
      expect(find.text('Unchecked learning draft.'), findsNothing);
      expect(tutor.attempts, hasLength(1));
      await tapVisible(tester, find.text('Try again'));
      expect(tutor.attempts, hasLength(2));
      expect(tutor.attempts.last, same(tutor.attempts.first));
    },
  );

  testWidgets(
    'an open evidence card clears during replay and the current answer returns',
    (tester) async {
      final tutor = ControlledTutor();
      await pumpApp(tester, tutor: tutor);
      await tapNav(tester, 'AI Teacher');
      await _send(tester, 'Explain evaporation.');
      final protected = answer(external: true);
      tutor.streams.single.add(TutorCompleted(protected, isMock: true));
      await tester.pumpAndSettle();
      final excerpt = protected.citations.first.quote;
      await tapVisible(tester, find.text('Read the excerpt').first);
      expect(find.text(excerpt), findsOneWidget);
      expect(find.textContaining(credit, findRichText: true), findsWidgets);

      final gate = Completer<TutorAnswer?>();
      tutor.verify = () => gate.future;
      final controller = _container(tester).read(teacherProvider.notifier);
      final check = controller.reverify();
      await tester.pumpAndSettle();
      expect(find.text('Checking access to this answer…'), findsOneWidget);
      expect(find.byType(EvidencePlate), findsNothing);
      expect(find.text(excerpt), findsNothing);
      expect(find.textContaining(credit, findRichText: true), findsNothing);
      const updated = 'Updated credit from the test rights holder.';
      gate.complete(answer(external: true, attribution: updated));
      await check;
      await tester.pumpAndSettle();
      expect(find.textContaining(updated, findRichText: true), findsWidgets);
      expect(find.textContaining(credit, findRichText: true), findsNothing);
      expect(find.byType(EvidencePlate), findsWidgets);

      tutor.verify = () async =>
          throw const ApiException(ApiErrorCode.forbidden);
      await controller.reverify();
      await tester.pumpAndSettle();
      expect(find.byType(EvidencePlate), findsNothing);
      expect(find.textContaining(updated, findRichText: true), findsNothing);
      expect(find.text("This source can't be shown"), findsOneWidget);
    },
  );

  testWidgets(
    'a refused revision stops an in-flight response and removes its draft',
    (tester) async {
      final tutor = ControlledTutor();
      await pumpApp(
        tester,
        tutor: tutor,
        prefs: {'settings.reduce_motion': true},
      );
      await tapNav(tester, 'AI Teacher');
      await _send(tester, grounded);
      tutor.streams.single.add(const TutorPartial('Local fixture draft.'));
      await tester.pumpAndSettle();
      expect(find.text('Local fixture draft.'), findsOneWidget);

      _container(tester)
          .read(refusedRevisionsProvider.notifier)
          .add(demoBundle.book.revisionId!);
      await tester.pumpAndSettle();
      expect(tutor.attempts.single.stopped, isTrue);
      expect(find.text('Local fixture draft.'), findsNothing);
      expect(find.byType(EvidencePlate), findsNothing);
    },
  );

  testWidgets(
    'a refresh during streaming checks the completed external turn before showing it',
    (tester) async {
      final tutor = ControlledTutor();
      final gate = Completer<TutorAnswer?>();
      tutor.verify = () => gate.future;
      await pumpApp(tester, tutor: tutor);
      await tapNav(tester, 'AI Teacher');
      await _send(tester, 'Explain evaporation.');
      _container(tester).read(catalogueEpochProvider.notifier).bump();
      await tester.pump();

      tutor.streams.single.add(
        TutorCompleted(answer(external: true), isMock: true),
      );
      await tester.pumpAndSettle();
      expect(find.byType(EvidencePlate), findsNothing);
      expect(find.text('Checking access to this answer…'), findsOneWidget);
      gate.completeError(
        const ApiException(ApiErrorCode.notFound, statusCode: 404),
      );
      await tester.pumpAndSettle();
      expect(find.byType(EvidencePlate), findsNothing);
      expect(find.text("This source can't be shown"), findsOneWidget);
    },
  );

  testWidgets(
    'a long response keeps canonical equation text, its evidence and the composer reachable',
    (tester) async {
      final tutor = ControlledTutor();
      await pumpApp(
        tester,
        tutor: tutor,
        size: const Size(360, 640),
        textScale: 2,
      );
      await tapNav(tester, 'AI Teacher');
      await _send(tester, 'সালোকসংশ্লেষণের সমীকরণ কী?');
      final citation = demoBundle.citations['demo-cit-demo-sec-1-2-b2']!;
      final response = TutorAnswer(
        status: 'grounded',
        text: citation.quote,
        claims: List.filled(
          16,
          Claim(text: citation.quote, citationIds: [citation.id]),
        ),
        citations: [citation],
        limitations: const [],
      );
      tutor.streams.single.add(TutorCompleted(response, isMock: true));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('6CO₂ + 6H₂O → C₆H₁₂O₆ + 6O₂', findRichText: true),
        findsNWidgets(16),
      );
      expect(find.byType(TextField).hitTestable(), findsOneWidget);
      await tapVisible(tester, find.text('Read the excerpt'));
      expect(find.text(citation.quote), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'reduced motion leaves the landing orb settled and focus can reach the multiline composer',
    (tester) async {
      await pumpApp(
        tester,
        size: const Size(360, 640),
        textScale: 2,
        prefs: {'settings.reduce_motion': true},
      );
      _container(tester).read(routerProvider).go(Routes.teacher);
      await tester.pumpAndSettle();
      final teacher = find.byType(TeacherScreen);
      expect(auroraReducedMotion(tester.element(teacher)), isTrue);
      expect(tester.binding.hasScheduledFrame, isFalse);
      final field = find.byType(TextField);
      await tester.enterText(
        field,
        'পৃথিবীর আলো নিয়ে প্রশ্ন\n6CO₂ + 6H₂O → C₆H₁₂O₆ + 6O₂',
      );
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
