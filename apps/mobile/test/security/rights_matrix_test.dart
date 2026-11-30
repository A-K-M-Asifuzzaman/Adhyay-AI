// The rights-enforcement matrix: how each failure is classified, and whether a downloaded
// copy may be read because of it. Only "no HTTP response at all" may fall back to the copy;
// every response from the server is its answer. Self-authored demonstration book only.
import 'dart:io';

import 'dart:async';
import 'dart:typed_data';

import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/content/offline_library.dart';
import 'package:adhyay/core/content/rights_ledger.dart';
import 'package:adhyay/core/content/source_credit.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../core/backend_contract_test.dart' show json;
import '../features/offline_reading_test.dart'
    show Catalogue, aware, download, files, pdfBytes, pdfSha;

late Directory tmp;

Future<ResponseBody> Function(RequestOptions) status(
  int code,
  String? envelope,
) =>
    (o) async => envelope == null
    ? ResponseBody.fromString(
        '<html>$code</html>',
        code,
        headers: {
          Headers.contentTypeHeader: ['text/html'],
        },
      )
    : json({
        'status': 'error',
        'request_id': 'r',
        'error': {'code': envelope, 'retryable': code >= 500},
      }, code);

Future<ResponseBody> Function(RequestOptions) thrown(
  DioExceptionType type, [
  Object? error,
]) =>
    (o) async =>
        throw DioException(requestOptions: o, type: type, error: error);

void main() {
  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('adhyay-rights-');
  });
  tearDown(() async {
    if (tmp.existsSync()) await tmp.delete(recursive: true);
  });

  final cases = <(String, Future<ResponseBody> Function(RequestOptions), bool)>[
    ('401 unauthenticated', status(401, 'unauthenticated'), false),
    ('403 forbidden', status(403, 'forbidden'), false),
    ('500 internal_error', status(500, 'internal_error'), false),
    ('500 without an envelope', status(500, null), false),
    (
      '503 dependency_unavailable',
      status(503, 'dependency_unavailable'),
      false,
    ),
    ('504 timeout sent by the server', status(504, 'timeout'), false),
    ('504 from a proxy, no envelope', status(504, null), false),
    ('connection refused', thrown(DioExceptionType.connectionError), true),
    (
      'name lookup failed (DNS)',
      thrown(
        DioExceptionType.unknown,
        const SocketException('Failed host lookup: api.example.test'),
      ),
      true,
    ),
    (
      'client-side receive timeout',
      thrown(DioExceptionType.receiveTimeout),
      true,
    ),
    (
      'client-side connect timeout',
      thrown(DioExceptionType.connectionTimeout),
      true,
    ),
  ];

  group('classification and the downloaded copy', () {
    for (final (name, failure, unreachable) in cases) {
      test(
        '$name: ${unreachable ? 'copy may be read' : 'copy never read'}',
        () async {
          final library = OfflineLibrary(tmp);
          final server = Catalogue();
          await download(library, server);
          server.failure = failure;
          final repo = aware(server, library);
          Object? error;
          try {
            final page = await repo.page('demo-r1-page-0', 'demo-water-r1');
            expect(
              unreachable,
              isTrue,
              reason: 'served ${page.id} from the copy',
            );
          } on ApiException catch (e) {
            error = e;
          }
          if (unreachable) {
            expect(
              error,
              isNull,
              reason: 'offline policy: the downloaded copy is read',
            );
          } else {
            final e = error! as ApiException;
            expect(e.serverUnreachable, isFalse);
            expect(e.statusCode, isNotNull, reason: 'a response arrived');
          }
        },
      );
    }
  });

  test(
    '404 is the server\'s answer: no fallback, and the copy is withdrawn',
    () async {
      final library = OfflineLibrary(tmp);
      final server = Catalogue();
      await download(library, server);
      server.failure = status(404, 'not_found');
      await expectLater(
        aware(server, library).page('demo-r1-page-0', 'demo-water-r1'),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'not_found')),
      );
      expect(await library.entries(), isEmpty);
    },
  );

  test('a server-sent timeout code never counts as unreachable', () {
    const fromServer = ApiException(ApiErrorCode.timeout, statusCode: 504);
    const fromClient = ApiException(ApiErrorCode.timeout);
    expect(fromServer.serverUnreachable, isFalse);
    expect(fromClient.serverUnreachable, isTrue);
  });

  group('download reconciliation', () {
    test(
      'a book withdrawn from the catalogue is withdrawn from the device',
      () async {
        final library = OfflineLibrary(tmp);
        final server = Catalogue();
        await download(library, server);
        // The rendering cache also holds its PDF, from reading it online.
        await library.render.file(
          pdfSha,
          () async => Uint8List.fromList(pdfBytes),
        );
        library.ledger.recordPdf(pdfSha, 'demo-water', 'demo-water-r1');
        server
          ..listEmpty = true
          ..available = false;
        await expectLater(
          aware(server, library).activeBook(),
          throwsA(isA<ApiException>()),
        );
        expect(await library.entries(), isEmpty);
        expect(library.render.target(pdfSha).existsSync(), isFalse);
        expect(library.pdfs.target(pdfSha).existsSync(), isFalse);
        // Offline afterwards, nothing of it comes back, even in a new process.
        server.offline = true;
        final restarted = OfflineLibrary(tmp);
        await expectLater(
          aware(server, restarted).activeBook(),
          throwsA(isA<ApiException>()),
        );
        expect(await restarted.entries(), isEmpty);
      },
    );

    test(
      'a filtered listing proves nothing: an unrelated download stays',
      () async {
        final library = OfflineLibrary(tmp);
        final server = Catalogue();
        await download(library, server);
        server.listEmpty = true; // this listing simply does not include it
        await expectLater(
          aware(server, library).activeBook(),
          throwsA(isA<ApiException>()),
        );
        expect(await library.entries(), hasLength(1));
      },
    );

    for (final (name, failure) in [
      ('no connection', thrown(DioExceptionType.connectionError)),
      ('a server error', status(503, 'dependency_unavailable')),
    ]) {
      test('$name during reconciliation withdraws nothing', () async {
        final library = OfflineLibrary(tmp);
        final server = Catalogue();
        await download(library, server);
        server.availabilityFailure = failure;
        expect(await aware(server, library).reconcile(), 0);
        expect(await library.entries(), hasLength(1));
      });
    }

    test(
      'display still allowed but offline copies no longer: withdrawn',
      () async {
        final library = OfflineLibrary(tmp);
        final server = Catalogue();
        await download(library, server);
        server.offlineCopy = false;
        expect(await aware(server, library).reconcile(), 1);
        expect(await library.entries(), isEmpty);
      },
    );

    test('a new revision: the old downloaded one is withdrawn', () async {
      final library = OfflineLibrary(tmp);
      final server = Catalogue();
      await download(library, server);
      server.revision = 'demo-water-r2'; // r1 is no longer the one served
      expect(await aware(server, library).reconcile(), 1);
      expect(await library.entries(), isEmpty);
    });

    test("one learner's withdrawal never touches another's folder", () async {
      final a = OfflineLibrary(Directory('${tmp.path}/a'));
      final b = OfflineLibrary(Directory('${tmp.path}/b'));
      final serverA = Catalogue();
      final serverB = Catalogue();
      await download(a, serverA);
      await download(b, serverB);
      serverA.available = false; // access differs between the two learners
      expect(await aware(serverA, a).reconcile(), 1);
      expect(await a.entries(), isEmpty);
      expect(await b.entries(), hasLength(1));
      expect(await aware(serverB, b).reconcile(), 0);
    });
  });

  group('the rights ledger and cached PDFs', () {
    test(
      'a failed deletion keeps the copy unreadable, and is finished on restart',
      () async {
        var failing = true;
        Future<void> delete(File f) async {
          if (failing) throw FileSystemException('injected failure', f.path);
          await f.delete();
        }

        final library = OfflineLibrary(
          tmp,
          delete: delete,
          deleteSync: (f) {
            if (failing) throw FileSystemException('injected failure', f.path);
            f.deleteSync();
          },
        );
        final server = Catalogue();
        await download(library, server);
        final gone = await library.withdraw(
          'demo-water-r1',
          bookId: 'demo-water',
          pdfSha256: pdfSha,
        );
        expect(
          gone,
          isFalse,
          reason: 'a failed deletion is not reported as done',
        );
        expect(
          files(tmp).where((f) => f.endsWith('.json')),
          contains(startsWith('demo-water@')),
        );
        expect(library.ledger.pendingDeletion, ['demo-water-r1']);
        expect(await library.entries(), isEmpty, reason: 'still never read');
        await expectLater(
          library.pdfs.file(pdfSha, () async => Uint8List.fromList(pdfBytes)),
          throwsA(
            isA<ApiException>().having(
              (e) => e.code,
              'code',
              ApiErrorCode.rightsRestricted,
            ),
          ),
        );
        // Restart with a working filesystem: the deletion is finished.
        failing = false;
        final restarted = OfflineLibrary(tmp, delete: delete);
        expect(await restarted.entries(), isEmpty);
        expect(restarted.ledger.pendingDeletion, isEmpty);
        expect(files(tmp), ['rights.json']);
        // Only a new download authorized for offline use lifts the record, and only now
        // that the old files are confirmed gone.
        expect(restarted.ledger.restoreForDownload('demo-water-r1'), isTrue);
        expect(restarted.ledger.isWithdrawn('demo-water-r1'), isFalse);
      },
    );

    test(
      'cached PDFs are known after a restart; orphans are removed',
      () async {
        final library = OfflineLibrary(tmp);
        await library.render.file(
          pdfSha,
          () async => Uint8List.fromList(pdfBytes),
        );
        library.ledger.recordPdf(pdfSha, 'demo-water', 'demo-water-r1');
        final orphan = library.render.target('b' * 64)..writeAsBytesSync([1]);
        final restarted = OfflineLibrary(tmp);
        await restarted.entries(); // start-up recovery
        expect(orphan.existsSync(), isFalse);
        expect(restarted.ledger.pdfsOf('demo-water-r1'), {pdfSha});
        expect(restarted.render.target(pdfSha).existsSync(), isTrue);
      },
    );

    test('a recorded PDF whose file is missing is handled', () async {
      final library = OfflineLibrary(tmp);
      library.ledger.recordPdf(pdfSha, 'demo-water', 'demo-water-r1');
      expect(
        await library.withdraw(
          'demo-water-r1',
          bookId: 'demo-water',
          pdfSha256: pdfSha,
        ),
        isTrue,
      );
    });

    test(
      'an unreadable rights record: no copy is read until the server confirms',
      () async {
        final library = OfflineLibrary(tmp);
        final server = Catalogue();
        await download(library, server);
        File('${tmp.path}/rights.json').writeAsStringSync('{not json');
        final damaged = OfflineLibrary(tmp);
        expect(damaged.ledger.trustLost, isTrue);
        expect(await damaged.entries(), isEmpty);
        expect(await aware(server, damaged).reconcile(), 0);
        expect(damaged.ledger.trustLost, isFalse);
        expect(await damaged.entries(), hasLength(1));
      },
    );

    test(
      'sign-out deletes the learner\'s downloads, cache and record',
      () async {
        final library = OfflineLibrary(Directory('${tmp.path}/learner'));
        await download(library, Catalogue());
        await library.render.file(
          pdfSha,
          () async => Uint8List.fromList(pdfBytes),
        );
        await forgetDownloads(library);
        expect(library.root.existsSync(), isFalse);
      },
    );

    test('ledger survives a restart byte for byte', () {
      final ledger = RightsLedger.open(File('${tmp.path}/rights.json'))
        ..withdraw('r', bookId: 'b', pdfSha256: pdfSha);
      final again = RightsLedger.open(File('${tmp.path}/rights.json'));
      expect(again.isWithdrawn('r'), isTrue);
      expect(again.withdrawnPdfs, {pdfSha});
      expect(ledger.trustLost, isFalse);
    });
  });

  group('a download in progress', () {
    test('withdrawn while downloading: nothing usable is published', () async {
      final library = OfflineLibrary(tmp);
      final server = Catalogue();
      final api = server.repository();
      final book = await api.activeBook();
      final started = Completer<void>();
      final release = Completer<void>();
      final running = library.download(
        book,
        records: (p) async {
          final r = await api.offlineRecords(book, progress: p);
          started.complete();
          await release.future; // the permission is withdrawn meanwhile
          return r;
        },
        pdf: api.sourcePdf,
        allowed: () async =>
            (await api.availability('demo-water-r1')).offlineCopy,
      );
      await started.future;
      // The server stops allowing a copy, and the app records the withdrawal.
      server.offlineCopy = false;
      await library.withdraw(
        'demo-water-r1',
        bookId: 'demo-water',
        pdfSha256: pdfSha,
      );
      release.complete();
      await expectLater(
        running,
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            ApiErrorCode.rightsRestricted,
          ),
        ),
      );
      expect(await library.entries(), isEmpty);
      expect(
        files(tmp).where((f) => f.endsWith('.json') && f != 'rights.json'),
        isEmpty,
      );
    });

    test(
      'permission ended before publication: the copy is discarded',
      () async {
        final library = OfflineLibrary(tmp);
        final server = Catalogue();
        final api = server.repository();
        final book = await api.activeBook();
        var asks = 0;
        await expectLater(
          library.download(
            book,
            records: (p) => api.offlineRecords(book, progress: p),
            pdf: api.sourcePdf,
            allowed: () async =>
                ++asks == 1, // allowed at the start, not at the end
          ),
          throwsA(isA<ApiException>()),
        );
        expect(asks, 2);
        expect(await library.entries(), isEmpty);
      },
    );

    test('never started without permission', () async {
      final library = OfflineLibrary(tmp);
      final server = Catalogue()..offlineCopy = false;
      final api = server.repository();
      final book = await api.activeBook();
      await expectLater(
        library.download(
          book,
          records: (p) => api.offlineRecords(book, progress: p),
          pdf: api.sourcePdf,
          allowed: () async =>
              (await api.availability('demo-water-r1')).offlineCopy,
        ),
        throwsA(isA<ApiException>()),
      );
      expect(server.count('/offline'), 0);
    });
  });

  test(
    'attribution with bidirectional controls is rejected; Bangla is not',
    () {
      expect(validAttribution('NCTB-এর অনুমতিক্রমে ব্যবহৃত'), isTrue);
      for (final c in [
        0x202A,
        0x202B,
        0x202C,
        0x202D,
        0x202E,
        0x2066,
        0x2067,
        0x2068,
        0x2069,
      ]) {
        expect(validAttribution('Credit ${String.fromCharCode(c)}x'), isFalse);
      }
    },
  );

  test(
    'directional marks are allowed; a credit must have a visible character',
    () {
      // The same cases as the server's test.
      for (final (text, ok) in [
        ('بإذن الناشر\u200f (2026)', true),
        ('Used with permission\u200e of the holder', true),
        ('NCTB-এর অনুমতিক্রমে ব্যবহৃত', true),
        ('ক্\u200dষ conjunct with ZWJ, ক্\u200cষ with ZWNJ', true),
        ('\u200e', false),
        ('\u200f\u200e ', false),
        ('\u200b', false),
        ('\ufeff\u2060', false),
        ('\u202ecredit', false),
      ]) {
        expect(validAttribution(text), ok, reason: text.runes.toString());
      }
    },
  );
}
