// QA-01-R1 (finding L01): a learner's reading place never leaks to another account. The
// independent audit's mutant F11 (the controller no longer watching the session owner)
// passed the whole suite; these tests fail on it.
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/progress/reader_position.dart';
import 'package:adhyay/core/settings/settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart' show FakeAuthGateway;

const placeA = ReaderPosition(
  chapterId: 'ch-a',
  sectionId: 'sec-a',
  offset: 42,
);
const placeB = ReaderPosition(chapterId: 'ch-b', sectionId: 'sec-b');

Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  late FakeAuthGateway gateway;
  late ProviderContainer container;
  late SharedPreferences prefs;
  final seen = <(String?, String?)>[]; // (owner at notification, section shown)

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    gateway = FakeAuthGateway(signedInAs: 'a@example.test');
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        usesApiProvider.overrideWithValue(true),
        authGatewayProvider.overrideWithValue(gateway),
      ],
    );
    addTearDown(container.dispose);
    seen.clear();
    container.listen(
      readerPositionProvider,
      (_, next) =>
          seen.add((container.read(sessionOwnerProvider), next?.sectionId)),
      fireImmediately: true,
    );
    await container.read(authUserProvider.future);
    await settle();
  });

  ReaderPosition? place() => container.read(readerPositionProvider);

  test('learner B never sees learner A\'s reading place', () async {
    expect(container.read(sessionOwnerProvider), 'uid-a@example.test');
    container.read(readerPositionProvider.notifier).save(placeA);
    expect(place()?.sectionId, 'sec-a');

    await gateway.signOut();
    await settle();
    expect(container.read(sessionOwnerProvider), isNull);
    expect(place(), isNull, reason: 'signed out: no reading place in memory');

    await gateway.signIn('b@example.test', 'pw');
    await settle();
    expect(container.read(sessionOwnerProvider), 'uid-b@example.test');
    expect(place(), isNull, reason: 'B starts without A\'s place');

    container.read(readerPositionProvider.notifier).save(placeB);
    expect(
      prefs.getString('private.uid-b@example.test.reader'),
      contains('sec-b'),
    );
    expect(
      prefs.getString('private.uid-a@example.test.reader'),
      contains('sec-a'),
    );

    await gateway.signIn('a@example.test', 'pw');
    await settle();
    expect(
      place()?.sectionId,
      'sec-a',
      reason: 'A regains only A\'s own place',
    );
    expect(place()?.offset, 42);
  });

  test(
    'no notification shows A\'s place once the owner is someone else',
    () async {
      container.read(readerPositionProvider.notifier).save(placeA);
      // Switch accounts without waiting in between (sign-out and sign-in in one burst).
      await gateway.signOut();
      await gateway.signIn('b@example.test', 'pw');
      await settle();
      await settle();
      final leaked = seen.where(
        (e) => e.$1 != 'uid-a@example.test' && e.$2 == 'sec-a',
      );
      expect(leaked, isEmpty, reason: 'events: $seen');
      expect(place(), isNull);
    },
  );
}
