// The AI Teacher's answer follows the same authorization lifecycle as the reader: on every
// access check it is replayed by the server under today's terms, replaced by that replay,
// or taken down. An answer quoting an external holder is never kept on trust while the
// server cannot be reached. Self-authored fixture answers; "external" is the same answer
// marked as an external holder's text with its credit.
import 'dart:async';

import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/content/models.dart';
import 'package:adhyay/features/tutor/application/teacher_controller.dart';
import 'package:adhyay/features/tutor/data/tutor_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../core/backend_contract_test.dart' show events, scope;

const credit = 'Used with permission of the test rights holder.';

TutorAnswer answer({bool external = false, String attribution = credit}) {
  final data = Map<String, Object?>.of(asJson(events('grounded').last['data']));
  data['citations'] = [
    for (final c in data['citations']! as List)
      {
        ...(c as Map).cast<String, Object?>(),
        if (external) 'source_kind': 'official_pdf',
        if (external) 'attribution': attribution,
      },
  ];
  return TutorAnswer.fromJson(data);
}

/// The server's answer to "may this still be shown?", scripted per test.
class ScriptedTutor implements TutorRepository {
  // I-01B conversation/feedback/capability calls are not used here: any call fails loudly.
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  Future<TutorAnswer?> Function() reply = () async => null;
  int asked = 0;

  @override
  Stream<TutorEvent> ask(TutorAttempt attempt) => const Stream.empty();

  @override
  Future<TutorAnswer?> recheck(TutorAttempt attempt) {
    asked++;
    return reply();
  }
}

Never fails(String code, [int? status]) =>
    throw ApiException(code, statusCode: status);

void main() {
  late ProviderContainer container;
  late ScriptedTutor tutor;
  TeacherController teacher() => container.read(teacherProvider.notifier);
  TurnState turn() => container.read(teacherProvider).turn;

  TurnAnswered show(TutorAnswer a) {
    final shown = TurnAnswered(
      'q',
      a,
      isMock: true,
      attempt: TutorAttempt(question: 'q', scope: scope)
        ..eventsPath = '/v1/tutor/turns/t/events'
        ..turnId = 't',
      verifiedAt: DateTime.now(),
    );
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    teacher().state = teacher().state.copyWith(turn: shown);
    return shown;
  }

  setUp(() {
    tutor = ScriptedTutor();
    container = ProviderContainer(
      overrides: [
        tutorRepositoryProvider.overrideWithValue(tutor),
        sessionOwnerProvider.overrideWithValue('uid-a'),
      ],
    );
    container.listen(teacherProvider, (_, _) {});
  });
  tearDown(() => container.dispose());

  test(
    'probe D: an external answer is taken down when the server is unreachable',
    () async {
      show(answer(external: true));
      tutor.reply = () async => fails(ApiErrorCode.network);
      await teacher().reverify();
      expect(turn(), isA<TurnIdle>());
    },
  );

  test('a client-side timeout counts the same as no connection', () async {
    show(answer(external: true));
    tutor.reply = () async => fails(ApiErrorCode.timeout);
    await teacher().reverify();
    expect(turn(), isA<TurnIdle>());
  });

  test('a self-authored demonstration answer stays while offline', () async {
    final shown = show(answer());
    tutor.reply = () async => fails(ApiErrorCode.network);
    await teacher().reverify();
    expect(turn(), same(shown));
  });

  for (final (name, code, status) in [
    ('revoked, expired or narrowed audience (404)', ApiErrorCode.notFound, 404),
    ('forbidden (403)', ApiErrorCode.forbidden, 403),
    ('a server error (500)', ApiErrorCode.internalError, 500),
    ('a server-sent timeout (504)', ApiErrorCode.timeout, 504),
  ]) {
    test('$name: taken down, demo or not', () async {
      for (final external in [true, false]) {
        show(answer(external: external));
        tutor.reply = () async => fails(code, status);
        await teacher().reverify();
        expect(turn(), isA<TurnIdle>(), reason: 'external: $external');
      }
    });
  }

  test(
    'a narrowed excerpt limit replaces the answer with what is allowed now',
    () async {
      final full = answer(external: true);
      show(full);
      final narrowed = TutorAnswer.fromJson({
        ...asJson(events('grounded').last['data']),
        'citations': [
          {
            ...asJson(
              (events('grounded').last['data']! as Map)['citations'].first
                  as Map,
            ),
            'source_kind': 'official_pdf',
            'attribution': credit,
          },
        ],
        'answer_status': 'partial',
      });
      tutor.reply = () async => narrowed;
      await teacher().reverify();
      final now = turn() as TurnAnswered;
      expect(now.answer.citations, hasLength(1));
      expect(full.citations.length, greaterThan(1));
      expect(now.verifiedAt, isNotNull);
    },
  );

  test('changed attribution wording is what is shown from then on', () async {
    show(answer(external: true));
    const newer = 'Reproduced by permission of the test rights holder, 2027.';
    tutor.reply = () async => answer(external: true, attribution: newer);
    await teacher().reverify();
    final now = turn() as TurnAnswered;
    expect(now.answer.citations.map((c) => c.attribution).toSet(), {newer});
  });

  test(
    'one of several sources withdrawn: only what remains is shown',
    () async {
      show(answer(external: true));
      final remaining = answer(external: true);
      tutor.reply = () async => TutorAnswer.fromJson({
        ...asJson(events('grounded').last['data']),
        'citations': [
          for (final c in remaining.citations.take(1))
            {
              ...asJson(
                (events('grounded').last['data']! as Map)['citations'].first
                    as Map,
              ),
              'id': c.id,
              'source_kind': 'official_pdf',
              'attribution': credit,
            },
        ],
      });
      await teacher().reverify();
      expect((turn() as TurnAnswered).answer.citations, hasLength(1));
    },
  );

  test('a slow reply cannot restore an answer taken down meanwhile', () async {
    show(answer(external: true));
    final slow = Completer<TutorAnswer?>();
    tutor.reply = () => slow.future;
    final pending = teacher().reverify();
    // Meanwhile a refusal takes the answer down.
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    teacher().state = teacher().state.copyWith(turn: const TurnIdle());
    slow.complete(answer(external: true));
    await pending;
    expect(turn(), isA<TurnIdle>());
  });

  test(
    'a slow reply about an older answer never replaces a newer one',
    () async {
      show(answer(external: true));
      final slow = Completer<TutorAnswer?>();
      tutor.reply = () => slow.future;
      final pending = teacher().reverify();
      final newer = show(answer());
      slow.complete(answer(external: true, attribution: 'stale wording'));
      await pending;
      expect(turn(), same(newer));
    },
  );

  test(
    'connectivity recovers: the answer is confirmed again, not left stale',
    () async {
      show(answer());
      tutor.reply = () async => fails(ApiErrorCode.network);
      await teacher().reverify();
      expect(turn(), isA<TurnAnswered>());
      tutor.reply = () async => answer();
      await teacher().reverify();
      expect((turn() as TurnAnswered).verifiedAt, isNotNull);
      expect(tutor.asked, 2);
    },
  );

  test(
    'every access check (epoch bump) re-checks the answer on screen',
    () async {
      show(answer(external: true));
      tutor.reply = () async => fails(ApiErrorCode.notFound, 404);
      container.read(catalogueEpochProvider.notifier).bump();
      await pumpEventQueue();
      expect(tutor.asked, 1);
      expect(turn(), isA<TurnIdle>());
    },
  );
}
