// A download and a withdrawal of the same revision never interleave: a withdrawn revision
// cannot become readable through a download that was authorized before it, the rights
// record always matches the files on disk, and nothing is recorded as deleted while a
// download could still leave a file. Deterministic barriers (completers), no timing.
import 'dart:async';
import 'dart:io';

import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/content/models.dart';
import 'package:adhyay/core/content/offline_library.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/offline_reading_test.dart'
    show Catalogue, aware, download, files, pdfSha;

late Directory tmp;
const rev = 'demo-water-r1';

/// A download whose steps wait for the test: [recordsHeld] before its records arrive,
/// [finalCheck] for the server's last answer before publication.
class HeldDownload {
  HeldDownload(this.library, {this.holdRecords = false, this.holdPdf = false});

  final OfflineLibrary library;
  final bool holdRecords;
  final bool holdPdf;
  final pdfAsked = Completer<void>();
  final pdfHeld = Completer<void>();
  final server = Catalogue();
  final recordsAsked = Completer<void>();
  final recordsHeld = Completer<void>();
  final finalAsked = Completer<void>();
  final finalCheck = Completer<bool>();
  var checks = 0;
  late final Future<OfflineBook> run;
  late final ApiContentRepository api;
  late final Book book;

  Future<void> start() async {
    api = server.repository();
    book = await api.activeBook();
    run = library.download(
      book,
      records: (p) async {
        recordsAsked.complete();
        if (holdRecords) await recordsHeld.future;
        return api.offlineRecords(book, progress: p);
      },
      pdf: (asset) async {
        pdfAsked.complete();
        if (holdPdf) await pdfHeld.future;
        return api.sourcePdf(asset);
      },
      allowed: () async {
        if (++checks == 1) return true; // authorized at the start
        finalAsked.complete();
        return finalCheck
            .future; // the server's answer, given before any revocation
      },
    );
  }

  /// Another download of the same revision (the learner taps Download again).
  Future<OfflineBook> another(
    OfflineLibrary into, {
    Future<bool> Function()? allowed,
  }) => into.download(
    book,
    records: (p) => api.offlineRecords(book, progress: p),
    pdf: api.sourcePdf,
    allowed: allowed,
  );

  Future<Object?> outcome() async {
    try {
      await run;
      return null;
    } on Object catch (e) {
      return e;
    }
  }
}

Matcher get refusal => isA<ApiException>().having(
  (e) => e.code,
  'code',
  ApiErrorCode.rightsRestricted,
);

/// The rights record and the files agree: withdrawn, deletion confirmed, nothing left.
void expectWithdrawnAndGone(OfflineLibrary library) {
  expect(library.ledger.isWithdrawn(rev), isTrue);
  expect(library.ledger.pendingDeletion, isEmpty);
  expect(files(tmp), ['rights.json']);
}

void main() {
  setUp(() => tmp = Directory.systemTemp.createTempSync('race'));
  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  test('probe B: a stale "allowed" after a withdrawal publishes nothing', () async {
    final library = OfflineLibrary(tmp);
    final d = HeldDownload(library);
    await d.start();
    await d.finalAsked.future; // 1. the final authorization request is held
    // 2. Withdrawn meanwhile. Not yet confirmed: the download could still leave a file.
    expect(await library.withdraw(rev), isFalse);
    d.finalCheck.complete(true); // 3. the stale answer: true
    expect(await d.outcome(), refusal);
    expect(await library.entries(), isEmpty); // 4. not readable
    expectWithdrawnAndGone(library); // 5. the record matches the files
    // 6. Display-only re-grant: the catalogue serves the book again online.
    await aware(d.server, library).page('demo-r1-page-0', rev);
    // 7. The stale download stays unavailable, now and after a restart, offline too.
    d.server.offline = true;
    final restarted = OfflineLibrary(tmp);
    expect(await restarted.entries(), isEmpty);
    await expectLater(
      aware(d.server, restarted).activeBook(),
      throwsA(isA<ApiException>()),
    );
    expectWithdrawnAndGone(restarted);
  });

  test('withdrawn while the records are still arriving', () async {
    final library = OfflineLibrary(tmp);
    final d = HeldDownload(library, holdRecords: true);
    await d.start();
    await d.recordsAsked.future;
    await library.withdraw(rev);
    // Not recorded as deleted while the download could still write a file.
    expect(library.ledger.pendingDeletion, [rev]);
    d.recordsHeld.complete();
    expect(await d.outcome(), refusal);
    expectWithdrawnAndGone(library);
  });

  test(
    'withdrawn while the PDF downloads: the PDF written after is deleted too',
    () async {
      final library = OfflineLibrary(tmp);
      final d = HeldDownload(library, holdPdf: true);
      await d.start();
      await d.pdfAsked.future;
      // No file names the PDF yet, and the withdrawal does not know its checksum.
      await library.withdraw(rev);
      expect(library.ledger.pendingDeletion, [rev]);
      d.pdfHeld.complete();
      expect(await d.outcome(), refusal);
      expectWithdrawnAndGone(library);
    },
  );

  test(
    'withdrawn right after publication: the published copy is deleted',
    () async {
      final library = OfflineLibrary(tmp);
      final d = HeldDownload(library);
      await d.start();
      await d.finalAsked.future;
      d.finalCheck.complete(true);
      final published = d.run.then((_) => library.withdraw(rev));
      expect(await published, isTrue);
      expect(await library.entries(), isEmpty);
      expectWithdrawnAndGone(library);
    },
  );

  test(
    'a withdrawal requested while publication runs waits for it, then deletes',
    () async {
      final library = OfflineLibrary(tmp);
      final d = HeldDownload(library);
      await d.start();
      await d.finalAsked.future;
      // The answer and the withdrawal arrive in the same turn of the event loop.
      d.finalCheck.complete(true);
      final withdrawn = library.withdraw(rev);
      final result = await d.outcome();
      await withdrawn; // confirmed by whichever finished last
      expect(result, anyOf(isNull, refusal));
      expect(await library.entries(), isEmpty);
      expectWithdrawnAndGone(library);
    },
  );

  test('repeated withdrawals during one download', () async {
    final library = OfflineLibrary(tmp);
    final d = HeldDownload(library);
    await d.start();
    await d.finalAsked.future;
    await library.withdraw(rev);
    await library.withdraw(rev);
    d.finalCheck.complete(true);
    expect(await d.outcome(), refusal);
    expectWithdrawnAndGone(library);
  });

  test(
    'concurrent downloads of one revision share one run; withdrawal ends it',
    () async {
      final library = OfflineLibrary(tmp);
      final d = HeldDownload(library);
      await d.start();
      final second = d.another(library);
      expect(identical(second, d.run), isTrue, reason: 'coalesced');
      await d.finalAsked.future;
      await library.withdraw(rev);
      d.finalCheck.complete(true);
      await expectLater(second, throwsA(refusal));
      expectWithdrawnAndGone(library);
    },
  );

  test('a cancelled download leaves nothing and records nothing', () async {
    final library = OfflineLibrary(tmp);
    final server = Catalogue();
    final api = server.repository();
    final book = await api.activeBook();
    await expectLater(
      library.download(
        book,
        records: (p) async => throw const ApiException(ApiErrorCode.cancelled),
        pdf: api.sourcePdf,
        allowed: () async => true,
      ),
      throwsA(isA<ApiException>()),
    );
    expect(library.ledger.isWithdrawn(rev), isFalse);
    expect(await library.entries(), isEmpty);
    expect(
      files(tmp).where((f) => f.endsWith('.part') || f.endsWith('.json')),
      isEmpty,
    );
  });

  test(
    'a failed deletion during a download stays pending until it succeeds',
    () async {
      var failing = true;
      final library = OfflineLibrary(
        tmp,
        deleteSync: (f) {
          if (failing && f.path.endsWith('.pdf')) {
            throw FileSystemException('injected failure', f.path);
          }
          f.deleteSync();
        },
      );
      final d = HeldDownload(library);
      await d.start();
      await d.finalAsked.future;
      await library.withdraw(rev);
      d.finalCheck.complete(true);
      expect(await d.outcome(), refusal);
      expect(library.ledger.pendingDeletion, [
        rev,
      ], reason: 'the PDF is still there');
      expect(await library.entries(), isEmpty);
      // Re-granted for offline use while cleanup is pending: refused until it is done.
      await expectLater(
        d.another(library, allowed: () async => true),
        throwsA(refusal),
      );
      failing = false;
      // The next start finishes the deletion; then a newly authorized download is fine.
      final restarted = OfflineLibrary(tmp);
      expect(await restarted.entries(), isEmpty);
      expect(restarted.ledger.pendingDeletion, isEmpty);
      await d.another(restarted, allowed: () async => true);
      expect(await restarted.entries(), hasLength(1));
      expect(restarted.ledger.isWithdrawn(rev), isFalse);
    },
  );

  test('an interrupted publication exposes nothing after a restart', () async {
    final library = OfflineLibrary(tmp);
    await download(library, Catalogue());
    // As if the process stopped between writing the record and publishing it.
    final record = File('${tmp.path}/demo-water@$rev.json');
    record.renameSync('${record.path}.9-9-9.part');
    File('${record.path}.9-9-9.part').setLastModifiedSync(DateTime(2020));
    final restarted = OfflineLibrary(tmp);
    expect(await restarted.entries(), isEmpty);
    expect(
      files(tmp).where((f) => f.endsWith('.part')),
      isEmpty,
      reason: 'a stale temporary file is removed',
    );
    expect(
      files(tmp),
      contains('pdf/adhyay-pdf-$pdfSha.pdf'),
      reason: 'never opened without its record; reused by the next download',
    );
  });
}
