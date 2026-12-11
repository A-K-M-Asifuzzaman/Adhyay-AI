// Downloads restored from a device backup or carried over from another installation do
// not inherit trust: the rights record is bound to this installation and this learner's
// folder, so a restored record is lost trust until the server confirms each copy for
// offline use again. Self-authored demonstration book; "installations" are identifiers.
import 'dart:io';

import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/content/install_identity.dart';
import 'package:adhyay/core/content/offline_library.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/offline_reading_test.dart'
    show Catalogue, aware, download, files, pdfSha;

late Directory tmp;
const rev = 'demo-water-r1';
const account = 'acct-a';
const original =
    '0123456789abcdef0123456789abcdef'; // the device the backup came from
const restored =
    'fedcba9876543210fedcba9876543210'; // the device it is restored to

/// A learner's folder as written on the original installation, with one download.
Future<OfflineLibrary> backedUp(Catalogue server) async {
  final library = OfflineLibrary(tmp, installId: original, account: account);
  await download(library, server);
  return library;
}

/// The same folder opened after a restore onto another installation.
OfflineLibrary afterRestore({
  String installId = restored,
  String acct = account,
}) => OfflineLibrary(tmp, installId: installId, account: acct);

Future<void> refused(Future<Object?> read) =>
    expectLater(read, throwsA(isA<ApiException>()));

void main() {
  setUp(() => tmp = Directory.systemTemp.createTempSync('restore'));
  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  test('the same installation reopening its own record keeps trust', () async {
    final server = Catalogue();
    await backedUp(server);
    final again = afterRestore(installId: original);
    expect(again.ledger.trustLost, isFalse);
    expect(await again.entries(), hasLength(1));
  });

  test(
    'an old backup with a stale record: nothing readable, offline included',
    () async {
      final server = Catalogue();
      await backedUp(server);
      final library = afterRestore();
      expect(library.ledger.trustLost, isTrue);
      expect(await library.entries(), isEmpty);
      await refused(library.pdfs.file(pdfSha, () async => throw 'never'));
      // Offline launch right after the restore.
      server.offline = true;
      await refused(aware(server, library).activeBook());
      await refused(aware(server, library).page('demo-r1-page-0', rev));
    },
  );

  test(
    'a record from before records were bound is not trusted either',
    () async {
      final server = Catalogue();
      await download(OfflineLibrary(tmp), server); // written with no binding
      expect(afterRestore().ledger.trustLost, isTrue);
    },
  );

  test('a backup without a record: protected files are not trusted', () async {
    await backedUp(Catalogue());
    File('${tmp.path}/rights.json').deleteSync();
    final library = afterRestore();
    expect(library.ledger.trustLost, isTrue);
    expect(await library.entries(), isEmpty);
  });

  test("restored files of another account are not trusted", () async {
    await backedUp(Catalogue());
    final library = afterRestore(installId: original, acct: 'acct-b');
    expect(library.ledger.trustLost, isTrue);
    expect(await library.entries(), isEmpty);
  });

  test(
    'fresh online authorization for offline use restores the copy',
    () async {
      final server = Catalogue();
      await backedUp(server);
      final library = afterRestore();
      expect(await aware(server, library).reconcile(), 0);
      expect(library.ledger.trustLost, isFalse);
      expect(await library.entries(), hasLength(1));
      // And it reads offline from now on, on this installation.
      server.offline = true;
      final restarted = afterRestore();
      expect(restarted.ledger.trustLost, isFalse);
      final book = await aware(server, restarted).activeBook();
      expect(book.offlineSince, isNotNull);
    },
  );

  test('a display-only grant does not restore offline access', () async {
    final server = Catalogue();
    await backedUp(server);
    final library = afterRestore();
    server.offlineCopy = false; // the book may be read online, not kept
    expect(await aware(server, library).reconcile(), 1);
    expect(library.ledger.isWithdrawn(rev), isTrue);
    expect(files(tmp), ['rights.json']);
    server.offline = true;
    await refused(aware(server, afterRestore()).activeBook());
  });

  test('previously withdrawn content stays withdrawn after a restore', () async {
    final server = Catalogue();
    var failing = true;
    final library = OfflineLibrary(
      tmp,
      installId: original,
      account: account,
      delete: (f) async {
        if (failing && f.path.endsWith('.json')) {
          throw FileSystemException('injected failure', f.path);
        }
        await f.delete();
      },
    );
    await download(library, server);
    expect(await library.withdraw(rev), isFalse); // the copy survives on disk
    failing = false;
    final after = afterRestore();
    expect(
      after.ledger.isWithdrawn(rev),
      isTrue,
      reason: 'the tombstone is kept',
    );
    expect(await after.entries(), isEmpty);
    // Even a server that would allow a copy cannot revive the withdrawn one: it is
    // listed nowhere, and the pending deletion is finished.
    expect(await aware(server, after).reconcile(), 0);
    expect(await after.entries(), isEmpty);
    expect(File('${tmp.path}/demo-water@$rev.json').existsSync(), isFalse);
  });

  test(
    'an interrupted reconciliation keeps the restored copy untrusted',
    () async {
      final server = Catalogue();
      await backedUp(server);
      final library = afterRestore();
      server.availabilityFailure = (o) async =>
          throw const ApiException(ApiErrorCode.network, retryable: true);
      expect(await aware(server, library).reconcile(), 0);
      expect(library.ledger.trustLost, isTrue, reason: 'nothing was confirmed');
      expect(await library.entries(), isEmpty);
      // A restart in between changes nothing.
      final restarted = afterRestore();
      expect(restarted.ledger.trustLost, isTrue);
      expect(await restarted.entries(), isEmpty);
      // Finished later, online.
      server.availabilityFailure = null;
      await aware(server, restarted).reconcile();
      expect(restarted.ledger.trustLost, isFalse);
      expect(await restarted.entries(), hasLength(1));
    },
  );

  group('the installation identifier', () {
    test('is created once and kept', () {
      final dir = Directory('${tmp.path}/install');
      final first = installIdentity(dir);
      expect(first, matches(RegExp(r'^[a-f0-9]{32}$')));
      expect(installIdentity(dir), first);
    });

    test('a damaged identifier is replaced, which re-confirms every copy', () {
      final dir = Directory('${tmp.path}/install')..createSync();
      File('${dir.path}/install-id').writeAsStringSync('not an id');
      expect(installIdentity(dir), matches(RegExp(r'^[a-f0-9]{32}$')));
    });

    test(
      'where it cannot be stored, each run gets a new one (fail closed)',
      () {
        final blocked = File('${tmp.path}/a-file')..writeAsStringSync('x');
        final dir = Directory(
          '${blocked.path}/install',
        ); // under a file: unwritable
        expect(installIdentity(dir), isNot(installIdentity(dir)));
      },
    );

    test("Android keeps it in the no-backup directory", () {
      expect(
        installIdentityDirectory(
          Directory('/data/user/0/bd.adhyay.adhyay/files'),
          android: true,
        ).path,
        '/data/user/0/bd.adhyay.adhyay/no_backup/adhyay',
      );
      expect(
        installIdentityDirectory(
          Directory('/var/app/support'),
          android: false,
        ).path,
        '/var/app/support/install',
      );
    });

    test('the app binds every learner folder to it', () {
      final main = File('lib/main.dart').readAsStringSync();
      expect(main, contains('installIdProvider.overrideWithValue(installId)'));
      expect(
        main,
        contains('await excludeFromBackup(installDir, ios: Platform.isIOS)'),
      );
      final library = File(
        'lib/core/content/offline_library.dart',
      ).readAsStringSync();
      expect(library, contains('installId: ref.watch(installIdProvider)'));
      expect(library, contains('account: name'));
    });
  });
}
