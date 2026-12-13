// Phase B2.1: downloaded textbooks, on the real filesystem (a temporary directory per
// test), through the real API repository over an in-process transport.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/content/offline_library.dart';
import 'package:adhyay/core/content/pdf_page_renderer.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../core/api_client_test.dart' show FakeAdapter;
import '../core/backend_contract_test.dart' show data, json, raw;
import '../helpers.dart';
import 'backend_mode_test.dart' show WidgetBackend;
import 'reader_journey_test.dart' show tapNav;

final pdfBytes = File(
  'test/fixtures/phase0e/water-demo-r1.pdf',
).readAsBytesSync();
const pdfSha =
    'c7d30a0cc0e35a4a2022883da5ef494c90efb137a5b770ada0f1f998465e442b';
const choice = CatalogueSelection(
  grade: 6,
  medium: 'english',
  subjectId: 'demo-science',
);

/// The demonstration catalogue, with every citation a block points at.
class Catalogue {
  final requests = <RequestOptions>[];
  bool offline = false;

  /// Index (1-based) of a request whose connection drops.
  int? dropAt;
  List<int> pdf = pdfBytes;
  String rights = 'synthetic';
  String revision = 'demo-water-r1';

  /// Set when the book's permission was revoked or ended: its records are refused.
  bool refused = false;

  /// When set, every catalogue read fails this way (a status code and envelope, or a
  /// transport failure thrown before any response).
  Future<ResponseBody> Function(RequestOptions o)? failure;

  /// The credit the server sends with pages now (none for the demonstration book).
  String? pageCredit;

  /// Pages served as an external book's whose permission does not include the PDF.
  bool externalWithoutPdf = false;

  /// What the availability endpoint answers for the downloaded revision.
  bool available = true;
  bool offlineCopy = true;

  /// When set, the availability question fails this way (a network failure, a 503...).
  Future<ResponseBody> Function(RequestOptions o)? availabilityFailure;

  /// When set, the book list carries no book (withdrawn from the catalogue, or filtered).
  bool listEmpty = false;

  int count(String part) =>
      requests.where((o) => o.uri.path.endsWith(part)).length;

  static Map<String, Object?> citation(String id) {
    for (final s in data('sections')['items']! as List) {
      for (final b in (s as Map)['blocks'] as List) {
        if ((b as Map)['citation_id'] != id) continue;
        final page = data(
          b['source_page_id'] == 'demo-r1-page-0' ? 'page-0' : 'page-1',
        );
        return {
          ...data('citation'),
          'id': id,
          'source_chunk_id': b['id'],
          'source_page_id': page['id'],
          'page_text_sha256': page['text_sha256'],
          'pdf_page_index': page['pdf_page_index'],
          'printed_page_label': page['printed_page_label'],
          'span_start': b['span_start'],
          'span_end': b['span_end'],
          'quote': b['text'],
        };
      }
    }
    throw StateError(id);
  }

  /// Only the revision fields change; page text (whose hash is checked) stays as served.
  Object? _revised(Object? v) => switch (v) {
    final Map m => {
      for (final MapEntry(:key, :value) in m.entries)
        key:
            (key == 'revision_id' || key == 'pdf_asset_path') && value is String
            ? value.replaceAll('demo-water-r1', revision)
            : _revised(value),
    },
    final List l => [for (final x in l) _revised(x)],
    _ => v,
  };

  Map<String, Object?> _envelope(Object? value) => {
    ...raw('books'),
    'data': _revised(value),
  };

  Future<ResponseBody> handle(RequestOptions o) async {
    requests.add(o);
    if (offline || requests.length == dropAt) {
      throw DioException(
        requestOptions: o,
        type: DioExceptionType.connectionError,
      );
    }
    final path = o.uri.path;
    if (failure case final fail?
        when !path.endsWith('/offline') && !path.endsWith('/source.pdf')) {
      return fail(o);
    }
    if (refused &&
        (path.endsWith('/chapters') ||
            path.endsWith('/sections') ||
            path.contains('/pages/') ||
            path.contains('/citations/'))) {
      return json({
        'status': 'error',
        'request_id': 'r',
        'error': {'code': 'not_found', 'retryable': false},
      }, 404);
    }
    if (path.endsWith('/availability')) {
      if (availabilityFailure case final fail?) return fail(o);
      final asked = path.split('/')[path.split('/').length - 2];
      final ours = asked == revision;
      // Not through _envelope: the asked revision must come back exactly as asked.
      return json({
        ...raw('books'),
        'data': {
          'revision_id': asked,
          'available': ours && available,
          'offline_copy': ours && available && offlineCopy,
        },
      });
    }
    if (path.endsWith('/offline')) {
      final books = data('books');
      final sections = data('sections');
      final blocks = [
        for (final x in sections['items']! as List)
          for (final b in (x as Map)['blocks'] as List)
            (b as Map)['citation_id'],
      ];
      return json(
        _envelope({
          'book': {
            ...((books['items']! as List).first as Map).cast<String, Object?>(),
            'rights_status': rights,
          },
          'chapters': data('chapters')['items'],
          'sections': {'demo-r1-changes': sections['items']},
          'pages': {
            'demo-r1-page-0': data('page-0'),
            'demo-r1-page-1': data('page-1'),
          },
          'citations': {for (final id in blocks) id: citation(id as String)},
        }),
      );
    }
    if (path.endsWith('/source.pdf')) {
      return ResponseBody.fromBytes(pdf, 200);
    }
    if (path == '/v1/catalog/books') {
      final books = data('books');
      final item = {
        ...((books['items']! as List).first as Map).cast<String, Object?>(),
        'rights_status': rights,
      };
      return json(
        _envelope({
          ...books,
          'items': [if (!listEmpty) item],
        }),
      );
    }
    if (path.endsWith('/chapters')) return json(_envelope(data('chapters')));
    if (path.endsWith('/sections')) return json(_envelope(data('sections')));
    if (path.contains('/pages/')) {
      final page = data(path.endsWith('page-1') ? 'page-1' : 'page-0');
      return json(
        _envelope({
          ...page,
          'attribution': ?pageCredit,
          if (externalWithoutPdf) ...{
            'source_kind': 'official_pdf',
            'pdf_asset_path': null,
          },
        }),
      );
    }
    if (path.contains('/citations/')) {
      return json(_envelope(citation(path.split('/').last)));
    }
    throw StateError('unexpected $path');
  }

  /// With [library], wired exactly as `contentRepositoryProvider` wires the app: the
  /// library owns withdrawal, its ledger and its render cache.
  ApiContentRepository repository({
    PdfCache? pdfCache,
    OfflineLibrary? library,
  }) => ApiContentRepository(
    ApiClient(
      Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000'))
        ..httpClientAdapter = FakeAdapter(handle),
    ),
    selection: choice,
    editionId: 'demo-original-2026',
    pdfCache: pdfCache,
    library: library,
  );
}

late Directory tmp;

Future<OfflineBook> download(
  OfflineLibrary library,
  Catalogue server, {
  void Function(int, int)? progress,
}) async {
  final api = server.repository();
  final book = await api.activeBook();
  return library.download(
    book,
    records: (p) => api.offlineRecords(book, progress: p),
    pdf: api.sourcePdf,
    progress: progress,
  );
}

/// The repository as the app builds it (production wiring).
OfflineAwareRepository aware(Catalogue server, OfflineLibrary library) =>
    OfflineAwareRepository(
      server.repository(library: library),
      library,
      library.entries(),
    );

List<String> files(Directory dir) => [
  for (final e in dir.listSync(recursive: true))
    if (e is File) e.path.substring(dir.path.length + 1),
]..sort();

String sha(List<int> bytes) => crypto.sha256.convert(bytes).toString();

void main() {
  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('adhyay-offline-');
  });
  tearDown(() async {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  test('download stores verified records and the PDF, with progress', () async {
    final library = OfflineLibrary(tmp);
    final steps = <(int, int)>[];
    final offline = await download(
      library,
      Catalogue(),
      progress: (d, t) => steps.add((d, t)),
    );
    // The rights record is written before the first copy is published.
    expect(files(tmp), [
      'demo-water@demo-water-r1.json',
      'pdf/adhyay-pdf-$pdfSha.pdf',
      'rights.json',
    ]);
    expect(
      sha(File('${tmp.path}/pdf/adhyay-pdf-$pdfSha.pdf').readAsBytesSync()),
      pdfSha,
    );
    // The pack, then the PDF.
    expect(steps.last, (2, 2));
    expect([for (final s in steps) s.$1], orderedEquals([0, 1, 2]));
    expect(offline.citations, hasLength(6));
    expect(offline.sections['demo-r1-changes'], hasLength(2));
    final entry = (await library.entries()).single;
    expect(entry.offline!.book.revisionId, 'demo-water-r1');
  });

  test('after a restart the book reads with no backend at all', () async {
    final server = Catalogue();
    await download(OfflineLibrary(tmp), server);
    final online = server.repository();
    final pageOnline = await online.page('demo-r1-page-0', 'demo-water-r1');
    final citationOnline = await online.citation(
      'demo-r1-cite-1-evaporation',
      'demo-water-r1',
    );

    // A new process: new library and repository over the same directory, no network.
    server.offline = true;
    final before = server.requests.length;
    final repo = aware(server, OfflineLibrary(tmp));
    final book = await repo.activeBook();
    expect(book.offlineSince, isNotNull, reason: 'shown as an offline copy');
    expect(book.revisionId, 'demo-water-r1');
    final chapters = await repo.chapters(book.id, book.revisionId);
    final sections = await repo.sections(chapters.single.id, book.revisionId);
    expect(
      [for (final s in sections) s.title],
      ['Evaporation', 'Condensation'],
    );
    final page = await repo.page('demo-r1-page-0', book.revisionId);
    expect(page.originalText, pageOnline.originalText);
    // Citation integrity: identical locator, and the quote is the page's span.
    final cited = await repo.citation(
      'demo-r1-cite-1-evaporation',
      book.revisionId,
    );
    expect(cited.locator, citationOnline.locator);
    expect(
      String.fromCharCodes(
        page.originalText.runes.toList().sublist(
          cited.spanStart,
          cited.spanEnd,
        ),
      ),
      cited.quote,
    );
    expect(sha(await repo.sourcePdf(page.pdfAssetPath!)), pdfSha);
    // Every read asked the catalogue first (it decides what may be shown now) and fell
    // back to the copy only because it was unreachable; the PDF was read from disk.
    expect(server.requests.length - before, 5);
    expect(server.count('source.pdf'), 1);
  });

  test('an interrupted download leaves nothing that looks complete', () async {
    final library = OfflineLibrary(tmp);
    final server = Catalogue()..dropAt = 2; // the pack request
    await expectLater(
      download(library, server),
      throwsA(
        isA<ApiException>().having((e) => e.code, 'code', ApiErrorCode.network),
      ),
    );
    expect(await library.entries(), isEmpty);
    expect(files(tmp).where((f) => f.endsWith('.json')), isEmpty);
    // Trying again completes it.
    server.dropAt = null;
    await download(library, server);
    expect((await library.entries()).single.offline, isNotNull);
  });

  test('a crash after the PDF: retry reuses the verified PDF', () async {
    var fail = true;
    final library = OfflineLibrary(
      tmp,
      write: (file, bytes) async {
        if (fail && file.path.contains('.json.')) {
          throw const FileSystemException('killed', '', OSError('I/O', 5));
        }
        await file.writeAsBytes(bytes, flush: true);
      },
    );
    final server = Catalogue();
    await expectLater(
      download(library, server),
      throwsA(isA<FileSystemException>()),
    );
    expect(await library.entries(), isEmpty);
    expect(server.count('source.pdf'), 1);
    fail = false;
    await download(library, server);
    expect(
      server.count('source.pdf'),
      1,
      reason: 'PDF already verified on disk',
    );
    expect((await library.entries()).single.offline, isNotNull);
  });

  test('stale temporary files from a killed run are swept', () async {
    await tmp.create(recursive: true);
    final old = File('${tmp.path}/demo-water@demo-water-r1.json.1-1-1.part')
      ..writeAsStringSync('{partial')
      ..setLastModifiedSync(DateTime(2020));
    final fresh = File('${tmp.path}/demo-water@demo-water-r1.json.2-2-2.part')
      ..writeAsStringSync('{writing');
    expect(await OfflineLibrary(tmp).entries(), isEmpty);
    expect(old.existsSync(), isFalse);
    expect(fresh.existsSync(), isTrue, reason: 'may belong to a live download');
  });

  test(
    'a PDF that does not match its published checksum is not kept',
    () async {
      final library = OfflineLibrary(tmp);
      final server = Catalogue()..pdf = [...pdfBytes, 0];
      await expectLater(
        download(library, server),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            ApiErrorCode.integrity,
          ),
        ),
      );
      expect(files(tmp), isEmpty);
    },
  );

  test('a stored copy that was altered is never shown', () async {
    final library = OfflineLibrary(tmp);
    await download(library, Catalogue());
    final file = File('${tmp.path}/demo-water@demo-water-r1.json');
    final stored = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;

    // 1. Edited text: the records checksum no longer matches.
    file.writeAsStringSync(
      file.readAsStringSync().replaceFirst('water vapour', 'steam'),
    );
    expect((await library.entries()).single.offline, isNull);

    // 2. Edited quote with a recomputed checksum: the citation no longer matches its page.
    final records = jsonDecode(jsonEncode(stored['records'])) as Map;
    ((records['citations'] as Map)['demo-r1-cite-1-evaporation']
            as Map)['quote'] =
        'Evaporation makes ice.';
    file.writeAsStringSync(
      jsonEncode({
        ...stored,
        'records': records,
        'sha256': sha(utf8.encode(jsonEncode(records))),
      }),
    );
    expect((await library.entries()).single.offline, isNull);

    // 3. Unparseable.
    file.writeAsStringSync('{');
    expect((await library.entries()).single.offline, isNull);
    final server = Catalogue()..offline = true;
    final repo = aware(server, library);
    await expectLater(repo.activeBook(), throwsA(isA<ApiException>()));
  });

  test(
    'a damaged PDF is refetched when online, refused when offline',
    () async {
      final library = OfflineLibrary(tmp);
      final server = Catalogue();
      final offline = await download(library, server);
      final pdf = File('${tmp.path}/pdf/adhyay-pdf-$pdfSha.pdf')
        ..writeAsBytesSync([1, 2, 3]);
      server.offline = true;
      final repo = aware(server, library);
      await expectLater(
        repo.sourcePdf(offline.pdfAssetPath),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            ApiErrorCode.network,
          ),
        ),
      );
      server.offline = false;
      expect(sha(await repo.sourcePdf(offline.pdfAssetPath)), pdfSha);
      expect(sha(pdf.readAsBytesSync()), pdfSha, reason: 'repaired on disk');
    },
  );

  test(
    'online, the catalogue decides: the current record wins over the copy',
    () async {
      final library = OfflineLibrary(tmp);
      final server = Catalogue();
      await download(library, server);
      server.pageCredit = 'Credit the server sends now (test wording).';
      final page = await aware(
        server,
        library,
      ).page('demo-r1-page-0', 'demo-water-r1');
      expect(page.attribution, server.pageCredit);
    },
  );

  test(
    'a downloaded copy the server no longer serves is deleted from the device',
    () async {
      final library = OfflineLibrary(tmp);
      final server = Catalogue();
      await download(library, server);
      var told = 0;
      final repo = OfflineAwareRepository(
        server.repository(),
        library,
        library.entries(),
        onWithdrawn: () => told++,
      );
      server.refused = true;
      await expectLater(
        repo.citation('demo-r1-cite-1-evaporation', 'demo-water-r1'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            ApiErrorCode.notFound,
          ),
        ),
      );
      expect(told, 1);
      expect(await library.entries(), isEmpty);
      expect(
        files(tmp),
        ['rights.json'],
        reason: 'records and PDF are gone; the withdrawal itself is remembered',
      );
      expect(library.ledger.isWithdrawn('demo-water-r1'), isTrue);
      expect(library.ledger.pendingDeletion, isEmpty);
      // Even with the connection gone afterwards, nothing of it can be read.
      server
        ..refused = false
        ..offline = true;
      await expectLater(
        repo.page('demo-r1-page-0', 'demo-water-r1'),
        throwsA(isA<ApiException>()),
      );
    },
  );

  test(
    'a device that stays offline keeps reading its copy (it cannot be recalled)',
    () async {
      final library = OfflineLibrary(tmp);
      final server = Catalogue();
      await download(library, server);
      server
        ..refused = true
        ..offline = true;
      final page = await aware(
        server,
        library,
      ).page('demo-r1-page-0', 'demo-water-r1');
      expect(page.id, 'demo-r1-page-0');
    },
  );

  group('the PDF kept for rendering pages viewed online', () {
    late PdfCache cache;
    late File kept;
    setUp(() async {
      cache = PdfCache(Directory('${tmp.path}/render'));
      kept = await cache.file(pdfSha, () async => Uint8List.fromList(pdfBytes));
    });

    test('is deleted when the server refuses its book', () async {
      final server = Catalogue();
      final api = server.repository(pdfCache: cache);
      final book = await api.activeBook();
      server.refused = true;
      await expectLater(
        api.chapters(book.id, book.revisionId),
        throwsA(isA<ApiException>()),
      );
      expect(kept.existsSync(), isFalse);
    });

    test('is deleted when the permission no longer includes the PDF', () async {
      final server = Catalogue()..externalWithoutPdf = true;
      final api = server.repository(pdfCache: cache);
      final page = await api.page('demo-r1-page-0', 'demo-water-r1');
      expect(page.pdfAssetPath, isNull);
      expect(kept.existsSync(), isFalse);
    });

    test('is kept while the book is still served with its PDF', () async {
      final server = Catalogue();
      final api = server.repository(pdfCache: cache);
      await api.page('demo-r1-page-0', 'demo-water-r1');
      expect(kept.existsSync(), isTrue);
    });
  });

  test('only the exact downloaded revision is served', () async {
    final library = OfflineLibrary(tmp);
    final server = Catalogue();
    await download(library, server);
    server.offline = true;
    final repo = aware(server, library);
    await expectLater(
      repo.chapters('demo-water', 'demo-water-r2'),
      throwsA(isA<ApiException>()),
    );
    // A newer revision online is read online, not from the old copy.
    server
      ..offline = false
      ..revision = 'demo-water-r2';
    final fresh = aware(server, library);
    final book = await fresh.activeBook();
    expect((book.revisionId, book.offlineSince), ('demo-water-r2', null));
    final before = server.count('/chapters');
    await fresh.chapters(book.id, book.revisionId);
    expect(server.count('/chapters'), before + 1);
  });

  test(
    'concurrent downloads of one revision share a single download',
    () async {
      final library = OfflineLibrary(tmp);
      final server = Catalogue();
      final api = server.repository();
      final book = await api.activeBook();
      Future<OfflineBook> go() => library.download(
        book,
        records: (p) => api.offlineRecords(book, progress: p),
        pdf: api.sourcePdf,
      );
      final results = await Future.wait([go(), go(), go()]);
      expect(results.toSet(), hasLength(1));
      expect(server.count('source.pdf'), 1);
      expect(server.count('/offline'), 1);
      expect(files(tmp).where((f) => f.endsWith('.part')), isEmpty);
    },
  );

  test('remove deletes the records and the PDF from disk', () async {
    final library = OfflineLibrary(tmp);
    await download(library, Catalogue());
    await library.remove('demo-water', 'demo-water-r1');
    expect(files(tmp), [
      'rights.json',
    ], reason: 'only the rights record remains');
    expect(await library.entries(), isEmpty);
  });

  test('a full disk reports no space and publishes nothing', () async {
    final library = OfflineLibrary(
      tmp,
      write: (file, bytes) async {
        throw FileSystemException(
          'write failed',
          file.path,
          const OSError('No space left on device', 28),
        );
      },
    );
    await expectLater(
      download(library, Catalogue()),
      throwsA(
        isA<ApiException>().having((e) => e.code, 'code', ApiErrorCode.noSpace),
      ),
    );
    expect(files(tmp), isEmpty);
  });

  test('books without offline rights are never stored', () async {
    final library = OfflineLibrary(tmp);
    for (final rights in ['unknown', 'source_link_only']) {
      await expectLater(
        download(library, Catalogue()..rights = rights),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            ApiErrorCode.rightsRestricted,
          ),
        ),
      );
    }
    expect(files(tmp), isEmpty);
  });

  test(
    'each learner has their own folder; another account\'s is deleted',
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
      a.dispose();
      final b = as('uid-b');
      final libraryB = b.read(offlineLibraryProvider)!;
      expect(libraryB.root.path, isNot(libraryA.root.path));
      expect(await libraryB.entries(), isEmpty);
      for (var i = 0; i < 50 && libraryA.root.existsSync(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(libraryA.root.existsSync(), isFalse);
      b.dispose();
      await download(libraryB, Catalogue());
      await forgetDownloads(libraryB);
      expect(libraryB.root.existsSync(), isFalse);
    },
  );

  group('Learn screen', () {
    late List<OfflineEntry> entries;

    Future<void> pumpLearn(
      WidgetTester tester, {
      String rights = 'synthetic',
    }) async {
      final backend = WidgetBackend();
      await pumpApp(
        tester,
        apiMode: true,
        prefs: {
          'private.uid-a@example.test.catalogue':
              '{"grade":6,"medium":"english","subject":"demo-science"}',
        },
        overrides: [
          authGatewayProvider.overrideWithValue(
            FakeAuthGateway(signedInAs: 'a@example.test'),
          ),
          catalogueEditionProvider.overrideWithValue('demo-original-2026'),
          httpAdapterProvider.overrideWithValue(
            FakeAdapter((o) async {
              if (rights != 'synthetic' && o.uri.path == '/v1/catalog/books') {
                final books = data('books');
                final item = ((books['items']! as List).first as Map)
                    .cast<String, Object?>();
                return json({
                  ...raw('books'),
                  'data': {
                    ...books,
                    'items': [
                      {...item, 'rights_status': rights},
                    ],
                  },
                });
              }
              return backend.handle(o);
            }),
          ),
          offlineLibraryProvider.overrideWithValue(OfflineLibrary(tmp)),
          offlineEntriesProvider.overrideWith((ref) async => entries),
        ],
      );
      await tapNav(tester, 'Learn');
    }

    testWidgets('offers the download and says what stays online', (
      tester,
    ) async {
      entries = const [];
      await pumpLearn(tester);
      expect(find.text('Download for offline reading'), findsOneWidget);
      expect(
        find.textContaining('The AI Teacher and Practice still need one'),
        findsOneWidget,
      );
    });

    testWidgets('a downloaded book shows its date and can be removed', (
      tester,
    ) async {
      final library = OfflineLibrary(tmp);
      await tester.runAsync(() => download(library, Catalogue()));
      entries = (await tester.runAsync(library.entries))!;
      await pumpLearn(tester);
      expect(find.textContaining('Downloaded on'), findsOneWidget);
      expect(find.text('Remove download'), findsOneWidget);
    });

    testWidgets('an older downloaded revision prompts for the update', (
      tester,
    ) async {
      final library = OfflineLibrary(tmp);
      await tester.runAsync(
        () => download(library, Catalogue()..revision = 'demo-water-r0'),
      );
      entries = (await tester.runAsync(library.entries))!;
      await pumpLearn(tester);
      expect(
        find.textContaining('A newer revision of this book'),
        findsOneWidget,
      );
      expect(find.text('Download update'), findsOneWidget);
      expect(find.text('Remove old copy'), findsOneWidget);
    });

    testWidgets('a damaged copy asks to download again', (tester) async {
      entries = const [
        (bookId: 'demo-water', revisionId: 'demo-water-r1', offline: null),
      ];
      await pumpLearn(tester);
      expect(find.textContaining('failed its integrity check'), findsOneWidget);
      expect(find.text('Download again'), findsOneWidget);
    });

    testWidgets('no download is offered without offline rights', (
      tester,
    ) async {
      entries = const [];
      await pumpLearn(tester, rights: 'source_link_only');
      expect(
        find.textContaining("can't be kept on your device"),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.download), findsNothing);
    });
  });
}
