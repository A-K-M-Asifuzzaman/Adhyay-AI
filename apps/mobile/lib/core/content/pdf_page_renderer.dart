import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import 'content_repository.dart';
import 'offline_library.dart';
import 'models.dart';

@immutable
class RenderedPdfPage {
  const RenderedPdfPage({
    required this.png,
    required this.width,
    required this.height,
    required this.pageCount,
  });

  final Uint8List png;
  final int width;
  final int height;
  final int pageCount;
}

/// Rasterises one PDF page on demand. Only the requested page is decoded, at the width it
/// is displayed, so a whole book is never held in memory.
abstract interface class PdfPageRenderer {
  /// [sha256] is the digest the server published for the PDF. Bytes that hash to anything
  /// else, freshly downloaded or already cached, are refused. With [region] (fractions of
  /// the page, 0–1), only that part is rendered, [widthPx] wide: a sharp detail tile for a
  /// zoomed view without rasterising the whole page at the zoomed size.
  Future<RenderedPdfPage> render({
    required String sha256,
    required Future<Uint8List> Function() bytes,
    required int pageIndex,
    required int widthPx,
    Rect? region,
  });
}

String _digest(List<int> bytes) => crypto.sha256.convert(bytes).toString();

/// Local copies of original PDFs, named by their published SHA-256. Content addressing
/// means a revision whose bytes differ has a different digest and can never reuse an old
/// file. Only public textbook bytes are stored here, nothing learner-specific.
///
/// Concurrency: callers asking for the same digest share one in-flight population. Each
/// download is checked, written to its own uniquely named temporary file and published by
/// an atomic rename, so no reader sees a partial or unverified file and no caller deletes
/// another's temporary file. Temporary files left by an interrupted run are removed once
/// they are older than [staleAfter].
class PdfCache {
  PdfCache(
    this.directory, {
    this.staleAfter = const Duration(minutes: 10),
    Future<void> Function(File file, List<int> bytes)? write,
    this.refuse,
    void Function(File file)? deleteSync,
  }) : _write = write ?? _writeFlushed,
       _deleteSync = deleteSync ?? ((f) => f.deleteSync());

  /// PDFs that may not be opened (their revision was withdrawn): never served or fetched.
  final bool Function(String sha256)? refuse;
  final void Function(File file) _deleteSync;

  /// The app's temporary directory: pages viewed while online. Downloaded books keep
  /// their own instance in persistent storage (see `OfflineLibrary`).
  static final shared = PdfCache(Directory.systemTemp);

  final Directory directory;
  final Duration staleAfter;

  /// How a temporary file is written; tests substitute a full disk.
  final Future<void> Function(File file, List<int> bytes) _write;
  static Future<void> _writeFlushed(File f, List<int> b) =>
      f.writeAsBytes(b, flush: true);
  final _inFlight = <String, Future<File>>{};
  static final _sha256 = RegExp(r'^[a-f0-9]{64}$');
  static var _counter = 0;

  /// A verified local file for [sha256], calling [download] only when there is none.
  Future<File> file(String sha256, Future<Uint8List> Function() download) {
    // Validated so a server-supplied value can never shape a file path.
    if (!_sha256.hasMatch(sha256)) {
      return Future.error(const ApiException(ApiErrorCode.integrity));
    }
    if (refuse?.call(sha256) ?? false) {
      return Future.error(const ApiException(ApiErrorCode.rightsRestricted));
    }
    // The callback must return nothing: whenComplete waits on a returned future, and
    // remove() would return this very future.
    return _inFlight[sha256] ??= _populate(sha256, download).whenComplete(() {
      _inFlight.remove(sha256);
    });
  }

  File target(String sha256) =>
      File('${directory.path}/adhyay-pdf-$sha256.pdf');

  /// Deletes the local copy of [sha256], when the book's permission no longer includes
  /// keeping its PDF. True when no copy remains; false when it could not be deleted (the
  /// caller keeps it refused until a later attempt succeeds). Synchronous: one file, removed
  /// before the refusal that caused it is reported.
  Future<bool> evict(String? sha256) async {
    if (sha256 == null || !_sha256.hasMatch(sha256)) return true;
    final file = target(sha256);
    try {
      if (file.existsSync()) _deleteSync(file);
    } on FileSystemException {
      // Reported below by the file still being there.
    }
    return !file.existsSync();
  }

  /// The SHA-256 of every PDF published here.
  Set<String> cached() {
    if (!directory.existsSync()) return {};
    return {
      for (final f in directory.listSync().whereType<File>())
        if (RegExp(
              r'^adhyay-pdf-([a-f0-9]{64})\.pdf$',
            ).firstMatch(f.uri.pathSegments.last)
            case final m?)
          m.group(1)!,
    };
  }

  Future<File> _populate(
    String sha256,
    Future<Uint8List> Function() download,
  ) async {
    final published = target(sha256);
    // ponytail: hashes on the UI isolate (fine for these small PDFs); move to Isolate.run
    // for full-size textbooks.
    if (await published.exists()) {
      if (_digest(await published.readAsBytes()) == sha256) return published;
      await _delete(published); // Corrupt or truncated: fetch again.
    }
    final data = await download();
    if (_digest(data) != sha256) {
      throw const ApiException(ApiErrorCode.integrity);
    }
    final part = File(
      '${published.path}.$pid-${_counter++}-${DateTime.now().microsecondsSinceEpoch}.part',
    );
    try {
      await directory.create(recursive: true);
      await _write(part, data);
      await part.rename(published.path);
    } on Object {
      await _delete(part);
      rethrow;
    }
    await _sweep(sha256);
    return published;
  }

  /// Removes temporary files for [sha256] that an interrupted run left behind.
  Future<void> _sweep(String sha256) async {
    final prefix = 'adhyay-pdf-$sha256.pdf.';
    final cutoff = DateTime.now().subtract(staleAfter);
    await for (final entity in directory.list()) {
      final name = entity.uri.pathSegments.last;
      if (entity is File &&
          name.startsWith(prefix) &&
          name.endsWith('.part') &&
          (await entity.lastModified()).isBefore(cutoff)) {
        await _delete(entity);
      }
    }
  }

  static Future<void> _delete(File file) async {
    try {
      await file.delete();
    } on FileSystemException {
      // Already gone: another caller cleaned it up.
    }
  }
}

/// Uses the operating system's PDF engine (PDFKit on iOS, PdfRenderer on Android) through
/// the `adhyay/pdf` channel registered in AppDelegate.swift and MainActivity.kt. The engine
/// only ever receives a published, verified file from [PdfCache].
class ChannelPdfPageRenderer implements PdfPageRenderer {
  ChannelPdfPageRenderer({PdfCache? cache}) : _cache = cache ?? PdfCache.shared;

  static const _channel = MethodChannel('adhyay/pdf');
  final PdfCache _cache;

  @override
  Future<RenderedPdfPage> render({
    required String sha256,
    required Future<Uint8List> Function() bytes,
    required int pageIndex,
    required int widthPx,
    Rect? region,
  }) async {
    final file = await _cache.file(sha256, bytes);
    try {
      final result = await _channel.invokeMapMethod<String, Object?>(
        'renderPage',
        {
          'path': file.path,
          'pageIndex': pageIndex,
          'widthPx': widthPx,
          if (region != null)
            'region': [region.left, region.top, region.right, region.bottom],
        },
      );
      if (result == null) throw const ApiException(ApiErrorCode.badResponse);
      return RenderedPdfPage(
        png: result['png']! as Uint8List,
        width: result['width']! as int,
        height: result['height']! as int,
        pageCount: result['pageCount']! as int,
      );
    } on PlatformException {
      throw const ApiException(ApiErrorCode.badResponse);
    }
  }
}

/// Renders from the signed-in learner's own cache (deleted at sign-out, recorded in their
/// rights ledger); the shared temporary folder only in a build that keeps no downloads.
final pdfPageRendererProvider = Provider<PdfPageRenderer>(
  (ref) =>
      ChannelPdfPageRenderer(cache: ref.watch(offlineLibraryProvider)?.render),
);

/// One page of an original PDF, identified by the source record that points at it.
typedef PdfPageRequest = ({
  String assetPath,
  String sha256,
  int pageIndex,
  int widthPx,
  Rect? region,
});

/// The PDF behind a source page. Demo pages carry no asset path; any path works for them.
PdfPageRequest? pdfPageOf(SourcePage page, int widthPx, {Rect? region}) {
  final sha = page.sourceSha256;
  final index = page.pdfPageIndex;
  if (sha == null || index == null) return null;
  return (
    assetPath:
        page.pdfAssetPath ??
        '/v1/catalog/books/${Uri.encodeComponent(page.bookId)}/source.pdf',
    sha256: sha,
    pageIndex: index,
    widthPx: widthPx,
    region: region,
  );
}

final renderedPdfPageProvider = FutureProvider.autoDispose
    .family<RenderedPdfPage, PdfPageRequest>((ref, request) {
      final repository = ref.watch(contentRepositoryProvider);
      return ref
          .watch(pdfPageRendererProvider)
          .render(
            sha256: request.sha256,
            bytes: () => repository.sourcePdf(request.assetPath),
            pageIndex: request.pageIndex,
            widthPx: request.widthPx,
            region: request.region,
          );
    });
