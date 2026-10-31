// Phase 0F F03: concurrent population of the PDF cache. Every test inspects the real
// files in a private temporary directory; races are held open with completers.
import 'dart:async';
import 'dart:io';

import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/content/pdf_page_renderer.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../core/backend_contract_test.dart' show book, pdf;

String digest(List<int> b) => sha256.convert(b).toString();

/// A second "revision": different bytes, so a different published digest.
final revised = Uint8List.fromList([...pdf, ...'%revised\n'.codeUnits]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late PdfCache cache;
  final sha = book.sourceSha256!;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('adhyay-pdf-cache-test');
    cache = PdfCache(dir);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  List<String> names() =>
      [for (final f in dir.listSync()) f.uri.pathSegments.last]..sort();

  Matcher integrityError() => throwsA(
    isA<ApiException>().having((e) => e.code, 'code', ApiErrorCode.integrity),
  );

  test(
    'two simultaneous requests for one PDF: one download, one verified file',
    () async {
      // Barrier: release once every download that will happen has started. Sharing callers
      // start one; independent callers (the original code) start two and then race.
      final release = Completer<void>();
      var downloads = 0;
      late final bool shared;
      Future<Uint8List> download() async {
        downloads++;
        if (downloads == (shared ? 1 : 2)) release.complete();
        await release.future;
        return pdf;
      }

      final a = cache.file(sha, download);
      final b = cache.file(sha, download);
      shared = identical(a, b);
      final files = await Future.wait([a, b]);
      expect(downloads, 1);
      expect(files[0].path, files[1].path);
      expect(digest(files[0].readAsBytesSync()), sha);
      expect(names(), [
        'adhyay-pdf-$sha.pdf',
      ], reason: 'no temporary files left');
    },
  );

  test(
    'while a download is in progress, a reader finds nothing partial',
    () async {
      final release = Completer<void>();
      final pending = cache.file(sha, () async {
        await release.future;
        return pdf;
      });
      await pumpEventQueue();
      expect(cache.target(sha).existsSync(), isFalse);
      expect(names().where((n) => n.endsWith('.pdf')), isEmpty);
      release.complete();
      expect((await pending).readAsBytesSync(), pdf);
    },
  );

  test('two revisions at once: each gets its own verified file', () async {
    final gate = Completer<void>();
    Future<Uint8List> held(Uint8List bytes) async {
      await gate.future;
      return bytes;
    }

    final a = cache.file(sha, () => held(pdf));
    final b = cache.file(digest(revised), () => held(revised));
    gate.complete();
    final files = await Future.wait([a, b]);
    expect(files[0].readAsBytesSync(), pdf);
    expect(files[1].readAsBytesSync(), revised);
    expect(names(), hasLength(2));
  });

  test(
    'a download cancelled midway publishes nothing; the next call succeeds',
    () async {
      await expectLater(
        cache.file(
          sha,
          () async => throw const ApiException(ApiErrorCode.cancelled),
        ),
        throwsA(isA<ApiException>()),
      );
      expect(names(), isEmpty);
      final file = await cache.file(sha, () async => pdf);
      expect(digest(file.readAsBytesSync()), sha);
    },
  );

  test(
    'a cancelled consumer does not disturb others sharing the download',
    () async {
      final release = Completer<void>();
      Future<Uint8List> download() async {
        await release.future;
        return pdf;
      }

      // The first consumer stops listening (e.g. its page was closed); the shared
      // population carries on for the second.
      final first = cache.file(sha, download).timeout(Duration.zero);
      final second = cache.file(sha, download);
      await expectLater(first, throwsA(isA<TimeoutException>()));
      release.complete();
      expect(digest((await second).readAsBytesSync()), sha);
    },
  );

  test(
    'bytes that do not match the digest are rejected and never published',
    () async {
      await expectLater(cache.file(sha, () async => revised), integrityError());
      expect(names(), isEmpty);
    },
  );

  test('failed download, then a successful retry', () async {
    await expectLater(
      cache.file(
        sha,
        () async => throw const ApiException(ApiErrorCode.network),
      ),
      throwsA(isA<ApiException>()),
    );
    final file = await cache.file(sha, () async => pdf);
    expect(file.readAsBytesSync(), pdf);
  });

  test('a verified file is reused without downloading', () async {
    await cache.file(sha, () async => pdf);
    var downloads = 0;
    await cache.file(sha, () async {
      downloads++;
      return pdf;
    });
    expect(downloads, 0);
  });

  test('a new revision never reuses the old file', () async {
    await cache.file(sha, () async => pdf);
    var downloads = 0;
    final file = await cache.file(digest(revised), () async {
      downloads++;
      return revised;
    });
    expect(downloads, 1);
    expect(file.readAsBytesSync(), revised);
    expect(
      cache.target(sha).readAsBytesSync(),
      pdf,
      reason: 'old one untouched',
    );
  });

  test('a truncated file under the final name is replaced', () async {
    cache.target(sha).writeAsBytesSync(pdf.sublist(0, 100));
    final file = await cache.file(sha, () async => pdf);
    expect(file.readAsBytesSync(), pdf);
  });

  test(
    'old leftover temporary files are swept; a fresh one (someone else\'s) is kept',
    () async {
      final stale = File('${cache.target(sha).path}.1-0-0.part')
        ..writeAsBytesSync([1, 2, 3])
        ..setLastModifiedSync(
          DateTime.now().subtract(const Duration(hours: 1)),
        );
      final fresh = File('${cache.target(sha).path}.2-0-0.part')
        ..writeAsBytesSync([4, 5, 6]);
      await cache.file(sha, () async => pdf);
      expect(stale.existsSync(), isFalse);
      expect(fresh.existsSync(), isTrue);
    },
  );

  test('a digest that is not 64 hex characters never becomes a path', () async {
    await expectLater(
      cache.file('../../etc/passwd', () async => pdf),
      integrityError(),
    );
    expect(names(), isEmpty);
  });

  group('renderer', () {
    const channel = MethodChannel('adhyay/pdf');
    final handed = <String>[];

    setUp(() {
      handed.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            // What the native engine would open: it must be the complete, verified PDF.
            final path = (call.arguments as Map)['path'] as String;
            handed.add(digest(File(path).readAsBytesSync()));
            return {
              'png': Uint8List.fromList([1]),
              'width': 100,
              'height': 141,
              'pageCount': 2,
            };
          });
    });
    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    test(
      'the audit case: two cold pages render concurrently from one file',
      () async {
        final renderer = ChannelPdfPageRenderer(cache: cache);
        await Future.wait([
          for (var i = 0; i < 2; i++)
            renderer.render(
              sha256: sha,
              bytes: () async => pdf,
              pageIndex: i,
              widthPx: 100,
            ),
        ]);
        expect(handed, [
          sha,
          sha,
        ], reason: 'the engine only ever opens the verified PDF');
        expect(names(), ['adhyay-pdf-$sha.pdf']);
      },
    );

    test('many concurrent renders across pages and widths', () async {
      final release = Completer<void>();
      var downloads = 0;
      Future<Uint8List> bytes() async {
        downloads++;
        await release.future;
        return pdf;
      }

      final renderer = ChannelPdfPageRenderer(cache: cache);
      final all = Future.wait([
        for (var i = 0; i < 6; i++)
          renderer.render(
            sha256: sha,
            bytes: bytes,
            pageIndex: i % 2,
            widthPx: 100 * (i + 1),
          ),
      ]);
      await pumpEventQueue();
      release.complete();
      await all;
      expect(downloads, 1);
      expect(handed, List.filled(6, sha));
    });
  });
}
