// Phase B2.4: photo questions. Real files in a temporary directory; the platform camera
// is replaced by a fake source that can be denied, unavailable or cancelled.
import 'dart:io';

import 'package:adhyay/app/router.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/photo/photo_questions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import 'backend_mode_test.dart' show routerOf;
import 'reader_journey_test.dart' show tapVisible;
import 'package:adhyay/core/navigation/routes.dart';

late Directory tmp;

/// A real image (a rendered demo page) standing in for a camera photo.
final jpeg = File('test/fixtures/pdf_pages/p0.png').readAsBytesSync();

class FakeSource implements PhotoSource {
  final taken = <File>[];
  PhotoProblem? fail;
  bool cancel = false;
  File? lost;
  var bytes = jpeg;

  @override
  Future<File?> take({required bool camera}) async {
    if (fail case final problem?) throw PhotoException(problem);
    if (cancel) return null;
    final file = File('${tmp.path}/picker-${taken.length}.jpg')
      ..writeAsBytesSync(bytes);
    taken.add(file);
    return file;
  }

  @override
  Future<File?> recover() async => lost;
}

/// Lets real file operations finish inside a widget test.
Future<void> settleIO(WidgetTester tester, {Finder? until}) async {
  // Each sequential file operation needs real time, then a pump for its continuation.
  // With [until], keep going (up to ~3 s) until that result is on screen: real file IO
  // is slower when the whole suite runs in parallel, and a fixed budget made this flaky.
  for (var i = 0; i < (until == null ? 30 : 300); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump();
    if (until != null && i >= 30 && until.evaluate().isNotEmpty) break;
  }
  await tester.pumpAndSettle();
}

/// Taps [label] after scrolling it into the (lazy) list.
Future<void> tapText(WidgetTester tester, String label) async {
  await tester.scrollUntilVisible(
    find.text(label),
    200,
    scrollable: find.byType(Scrollable).hitTestable().first,
  );
  await tapVisible(tester, find.text(label));
}

Future<FakeSource> openPhoto(
  WidgetTester tester, {
  FakeSource? source,
  Size size = phone,
  double textScale = 1,
}) async {
  final fake = source ?? FakeSource();
  await pumpApp(
    tester,
    size: size,
    textScale: textScale,
    overrides: [
      photoStorageProvider.overrideWithValue(Directory('${tmp.path}/store')),
      photoSourceProvider.overrideWithValue(fake),
    ],
  );
  routerOf(tester).push(Routes.photo);
  await settleIO(tester);
  return fake;
}

void main() {
  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('adhyay-photo-');
  });
  tearDown(() async {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  group('store', () {
    test('saves a copy with its note; lists newest first; removes', () async {
      final store = PhotoStore(Directory('${tmp.path}/s'));
      final picked = File('${tmp.path}/a.jpg')..writeAsBytesSync(jpeg);
      final one = await store.save(picked, 'Exercise 3');
      final two = await store.save(picked, '');
      expect(picked.existsSync(), isTrue, reason: 'the caller deletes it');
      final listed = await store.list();
      expect([for (final p in listed) p.id], [two.id, one.id]);
      expect(listed.last.note, 'Exercise 3');
      expect(listed.last.image.readAsBytesSync(), jpeg);
      await store.remove(one.id);
      expect([for (final p in await store.list()) p.id], [two.id]);
      expect(File('${store.root.path}/${one.id}.jpg').existsSync(), isFalse);
    });

    test(
      'a photo over the size limit is refused and nothing is kept',
      () async {
        final store = PhotoStore(Directory('${tmp.path}/s'));
        final big = File('${tmp.path}/big.jpg')
          ..writeAsBytesSync(List.filled(PhotoStore.maxBytes + 1, 0));
        await expectLater(
          store.save(big, ''),
          throwsA(
            isA<PhotoException>().having(
              (e) => e.problem,
              'problem',
              PhotoProblem.tooLarge,
            ),
          ),
        );
        expect(await store.list(), isEmpty);
        expect(store.root.existsSync(), isFalse);
      },
    );

    test('half-written or unreadable records are not listed', () async {
      final store = PhotoStore(Directory('${tmp.path}/s'));
      final saved = await store.save(
        File('${tmp.path}/a.jpg')..writeAsBytesSync(jpeg),
        'kept',
      );
      final id = 'photo-${'0' * 32}';
      File('${store.root.path}/$id.jpg').writeAsBytesSync(jpeg);
      File('${store.root.path}/$id.json.part').writeAsStringSync('{');
      File(
        '${store.root.path}/photo-${'1' * 32}.json',
      ).writeAsStringSync('{bad');
      expect([for (final p in await store.list()) p.id], [saved.id]);
    });

    test('each learner has a separate folder; another\'s is deleted', () async {
      ProviderContainer as(String owner) => ProviderContainer(
        overrides: [
          photoStorageProvider.overrideWithValue(tmp),
          sessionOwnerProvider.overrideWithValue(owner),
        ],
      );
      final a = as('uid-a');
      final storeA = a.read(photoStoreProvider)!;
      await storeA.save(File('${tmp.path}/a.jpg')..writeAsBytesSync(jpeg), '');
      a.dispose();
      final b = as('uid-b');
      final storeB = b.read(photoStoreProvider)!;
      expect(await storeB.list(), isEmpty);
      for (var i = 0; i < 50 && storeA.root.existsSync(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(storeA.root.existsSync(), isFalse);
      b.dispose();
      await storeB.save(File('${tmp.path}/b.jpg')..writeAsBytesSync(jpeg), '');
      await forgetPhotos(storeB);
      expect(storeB.root.existsSync(), isFalse);
    });
  });

  group('screen', () {
    testWidgets('capture, preview, retake, note, save: labelled and local', (
      tester,
    ) async {
      final source = await openPhoto(tester);
      expect(find.textContaining("can't read photos yet"), findsOneWidget);
      expect(find.text('No saved photo questions.'), findsOneWidget);
      await tapText(tester, 'Take photo');
      await settleIO(tester);
      expect(find.bySemanticsLabel('Photo preview'), findsOneWidget);
      await tapText(tester, 'Retake');
      await settleIO(tester);
      expect(source.taken, hasLength(2));
      expect(
        source.taken.first.existsSync(),
        isFalse,
        reason: 'replaced photo deleted',
      );
      final note = find.byType(TextFormField);
      await tester.scrollUntilVisible(
        note,
        160,
        scrollable: find.byType(Scrollable).hitTestable().first,
      );
      await tester.enterText(note, 'Exercise 3, page 12');
      await tapText(tester, 'Save photo question');
      await settleIO(
        tester,
        until: find.widgetWithText(ListTile, 'Exercise 3, page 12'),
      );
      expect(find.text('Saved on this device.'), findsOneWidget);
      expect(find.text('Exercise 3, page 12'), findsOneWidget);
      expect(
        find.textContaining('Awaiting AI image support ·'),
        findsOneWidget,
      );
      expect(
        source.taken.last.existsSync(),
        isFalse,
        reason: 'temporary copy deleted',
      );
      expect(
        Directory(
          '${tmp.path}/store',
        ).listSync(recursive: true).whereType<File>(),
        hasLength(2),
      );
    });

    testWidgets('remove discards the photo; leaving discards an unsaved one', (
      tester,
    ) async {
      final source = await openPhoto(tester);
      await tapText(tester, 'Take photo');
      await settleIO(tester);
      await tapText(tester, 'Remove');
      await settleIO(tester);
      expect(source.taken.single.existsSync(), isFalse);
      expect(find.text('Take photo'), findsOneWidget);
      await tapText(tester, 'Choose from library');
      await settleIO(tester);
      routerOf(tester).pop();
      await settleIO(tester);
      expect(source.taken.last.existsSync(), isFalse);
      expect(Directory('${tmp.path}/store').existsSync(), isFalse);
    });

    testWidgets('cancelling changes nothing and shows no error', (
      tester,
    ) async {
      await openPhoto(tester, source: FakeSource()..cancel = true);
      await tapText(tester, 'Take photo');
      await settleIO(tester);
      expect(find.text('Take photo'), findsOneWidget);
      expect(find.bySemanticsLabel('Photo preview'), findsNothing);
    });

    for (final (problem, message) in [
      (PhotoProblem.denied, 'Camera access is off'),
      (PhotoProblem.unavailable, 'No camera is available'),
      (PhotoProblem.failed, "couldn't be read or saved"),
    ]) {
      testWidgets('${problem.name}: explained, library still offered', (
        tester,
      ) async {
        await openPhoto(tester, source: FakeSource()..fail = problem);
        await tapText(tester, 'Take photo');
        await settleIO(tester);
        expect(find.textContaining(message), findsOneWidget);
        expect(find.text('Choose from library'), findsOneWidget);
      });
    }

    testWidgets('a photo the OS kept after ending the app is restored', (
      tester,
    ) async {
      final lost = File('${tmp.path}/lost.jpg');
      await tester.runAsync(() => lost.writeAsBytes(jpeg));
      await openPhoto(tester, source: FakeSource()..lost = lost);
      expect(find.bySemanticsLabel('Photo preview'), findsOneWidget);
    });

    testWidgets('320dp at 200%: everything fits and is reachable', (
      tester,
    ) async {
      await openPhoto(tester, size: smallPhone, textScale: 2);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await tapText(tester, 'Take photo');
      await settleIO(tester);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    });

    testWidgets('the composer offers it only where photos can be kept', (
      tester,
    ) async {
      await pumpApp(tester);
      routerOf(tester).go(Routes.teacher);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Photo question'), findsNothing);
      await pumpApp(
        tester,
        overrides: [photoStorageProvider.overrideWithValue(tmp)],
      );
      routerOf(tester).go(Routes.teacher);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Photo question'), findsOneWidget);
    });
  });

  test('no upload path exists: the photo code never touches the network', () {
    final source =
        File('lib/core/photo/photo_questions.dart').readAsStringSync() +
        File(
          'lib/features/tutor/presentation/photo_question_screen.dart',
        ).readAsStringSync();
    for (final banned in ['api_client', 'Dio', 'http', '/v1/uploads']) {
      expect(source, isNot(contains(banned)));
    }
  });
}
