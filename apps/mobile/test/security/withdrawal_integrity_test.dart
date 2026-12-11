// Withdrawal and cache integrity on the app's own wiring: the library owns every withdrawal,
// deletion is confirmed on disk before it is recorded, a display-only re-grant restores
// nothing, and a lost, missing or corrupt rights record is lost trust. Self-authored
// demonstration book; failures are injected into the filesystem seam.
import 'dart:io';

import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/content/offline_library.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/offline_reading_test.dart'
    show Catalogue, aware, download, files, pdfSha;
import 'rights_matrix_test.dart' show status;

late Directory tmp;
const rev = 'demo-water-r1';
File record() => File('${tmp.path}/demo-water@$rev.json');
File pdf() => File('${tmp.path}/pdf/adhyay-pdf-$pdfSha.pdf');

/// A filesystem that refuses to delete what [blocked] matches, while it is set.
OfflineLibrary flaky(bool Function(File f) blocked) => OfflineLibrary(
  tmp,
  delete: (f) async {
    if (blocked(f)) throw FileSystemException('injected failure', f.path);
    await f.delete();
  },
  deleteSync: (f) {
    if (blocked(f)) throw FileSystemException('injected failure', f.path);
    f.deleteSync();
  },
);

Future<void> refused(Future<Object?> read) =>
    expectLater(read, throwsA(isA<ApiException>()));

void main() {
  setUp(() => tmp = Directory.systemTemp.createTempSync('withdrawal'));
  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  group('probe A: a refusal after activeBook, production wiring', () {
    for (final code in [404, 403]) {
      test(
        'HTTP $code: every file is deleted and the deletion is true',
        () async {
          final library = OfflineLibrary(tmp);
          final server = Catalogue();
          await download(library, server);
          final repo = aware(server, library);
          await repo.activeBook(); // the app always reads the book first
          server.failure = status(
            code,
            code == 404 ? 'not_found' : 'forbidden',
          );
          await refused(repo.page('demo-r1-page-0', rev));
          expect(record().existsSync(), isFalse);
          expect(pdf().existsSync(), isFalse);
          expect(files(tmp), ['rights.json']);
          expect(library.ledger.isWithdrawn(rev), isTrue);
          expect(library.ledger.pendingDeletion, isEmpty);

          // Display re-granted, offline copies not: then the network goes away.
          server.failure = null;
          server.offlineCopy = false;
          await aware(server, library).page('demo-r1-page-0', rev);
          server.offline = true;
          final restarted = OfflineLibrary(tmp);
          final offline = aware(server, restarted);
          await refused(offline.activeBook());
          await refused(offline.page('demo-r1-page-0', rev));
          expect(await restarted.entries(), isEmpty);
          expect(restarted.ledger.isWithdrawn(rev), isTrue);
        },
      );
    }

    test(
      'a deletion that fails stays pending; nothing is acknowledged',
      () async {
        var failing = true;
        final library = flaky((f) => failing && f.path.endsWith('.json'));
        final server = Catalogue();
        await download(library, server);
        final repo = aware(server, library);
        await repo.activeBook();
        server.failure = status(404, 'not_found');
        await refused(repo.page('demo-r1-page-0', rev));
        expect(record().existsSync(), isTrue, reason: 'the injected failure');
        expect(library.ledger.pendingDeletion, [
          rev,
        ], reason: 'no false deletion');
        // Display re-granted, then offline: the surviving file is never read.
        server.failure = null;
        server.offlineCopy = false;
        await aware(server, library).page('demo-r1-page-0', rev);
        expect(library.ledger.pendingDeletion, [rev]);
        server.offline = true;
        await refused(aware(server, OfflineLibrary(tmp)).activeBook());
        // A restart with a working filesystem finishes the deletion.
        failing = false;
        final restarted = flaky((_) => false);
        expect(await restarted.entries(), isEmpty);
        expect(restarted.ledger.pendingDeletion, isEmpty);
        expect(record().existsSync(), isFalse);
      },
    );

    test('found on disk even when no listing shows it', () async {
      final library = OfflineLibrary(tmp);
      await download(library, Catalogue());
      library.ledger.withdraw(rev); // hidden from every listing first
      expect(await library.entries(), isEmpty);
      expect(await library.withdraw(rev), isTrue);
      expect(record().existsSync(), isFalse);
      expect(pdf().existsSync(), isFalse);
    });

    test('withdrawing twice, and recovering twice, is safe', () async {
      final library = OfflineLibrary(tmp);
      await download(library, Catalogue());
      expect(await library.withdraw(rev, bookId: 'demo-water'), isTrue);
      expect(await library.withdraw(rev, bookId: 'demo-water'), isTrue);
      await library.recover();
      await OfflineLibrary(tmp).recover();
      expect(files(tmp), ['rights.json']);
      expect(library.ledger.pendingDeletion, isEmpty);
    });
  });

  group('the rights record', () {
    test('probe C: a lost record next to a stuck copy is not trusted', () async {
      var failing = true;
      final library = flaky((f) => failing && f.path.endsWith('.json'));
      final server = Catalogue();
      await download(library, server);
      expect(await library.withdraw(rev), isFalse);
      File('${tmp.path}/rights.json').deleteSync(); // lost
      failing = false;
      final restarted = OfflineLibrary(tmp);
      expect(restarted.ledger.trustLost, isTrue);
      expect(await restarted.entries(), isEmpty);
      server.offline = true;
      await refused(aware(server, restarted).activeBook());
      // The server is asked about each copy; one it no longer allows is deleted.
      server
        ..offline = false
        ..offlineCopy = false;
      final repo = aware(server, restarted);
      expect(await repo.reconcile(), 1);
      expect(record().existsSync(), isFalse);
      expect(
        restarted.ledger.trustLost,
        isFalse,
        reason: 'every copy confirmed',
      );
    });

    for (final (name, content) in [
      ('truncated', '{"format": 1, "withdrawn": {'),
      ('corrupt', 'not json at all'),
      ('another format', '{"format": 2, "withdrawn": {}, "pdfs": {}}'),
    ]) {
      test('a $name record is lost trust', () async {
        await download(OfflineLibrary(tmp), Catalogue());
        File('${tmp.path}/rights.json').writeAsStringSync(content);
        final library = OfflineLibrary(tmp);
        expect(library.ledger.trustLost, isTrue);
        expect(await library.entries(), isEmpty);
        await refused(library.pdfs.file(pdfSha, () async => throw 'never'));
      });
    }

    test(
      'a first start (no files at all) is not mistaken for a lost record',
      () {
        expect(OfflineLibrary(tmp).ledger.trustLost, isFalse);
        expect(
          OfflineLibrary(Directory('${tmp.path}/new')).ledger.trustLost,
          isFalse,
        );
      },
    );
  });

  group('sign-out', () {
    test(
      'an interrupted sign-out keeps the folder closed until it finishes',
      () async {
        var failing = true;
        final library = flaky((f) => failing && f.path.endsWith('.pdf'));
        await download(library, Catalogue());
        expect(await forgetDownloads(library), isFalse);
        expect(pdf().existsSync(), isTrue, reason: 'the injected failure');
        expect(
          File('${tmp.path}/rights.json').existsSync(),
          isTrue,
          reason: 'the record goes last',
        );
        // Nothing is readable, by this instance or after a restart.
        expect(await library.entries(), isEmpty);
        final again = OfflineLibrary(tmp);
        expect(again.ledger.signedOut, isTrue);
        await refused(again.pdfs.file(pdfSha, () async => throw 'never'));
        // The learner signs in again with a working filesystem: deletion finishes first.
        failing = false;
        final next = flaky((_) => false);
        expect(await next.entries(), isEmpty);
        expect(
          tmp.existsSync() ? files(tmp) : <String>[],
          anyOf(isEmpty, ['rights.json']),
        );
        expect(next.ledger.signedOut, isFalse);
        await download(next, Catalogue()); // the folder is usable again
        expect(await next.entries(), hasLength(1));
      },
    );

    test(
      'another account never reads a quarantined folder, and deletes it',
      () async {
        ProviderContainer as(String owner) => ProviderContainer(
          overrides: [
            offlineStorageProvider.overrideWithValue(tmp),
            usesApiProvider.overrideWithValue(true),
            sessionOwnerProvider.overrideWithValue(owner),
          ],
        );
        final a = as('uid-a');
        final libraryA = a.read(offlineLibraryProvider)!;
        await download(libraryA, Catalogue());
        libraryA.ledger.beginSignOut(); // a sign-out that stopped half-way
        a.dispose();
        final b = as('uid-b');
        final libraryB = b.read(offlineLibraryProvider)!;
        expect(await libraryB.entries(), isEmpty);
        for (var i = 0; i < 50 && libraryA.root.existsSync(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        expect(libraryA.root.existsSync(), isFalse);
        b.dispose();
      },
    );
  });
}
