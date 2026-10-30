import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import 'content_repository.dart';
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
  /// else, freshly downloaded or already cached, are refused.
  Future<RenderedPdfPage> render({
    required String sha256,
    required Future<Uint8List> Function() bytes,
    required int pageIndex,
    required int widthPx,
  });
}

String _digest(List<int> bytes) => crypto.sha256.convert(bytes).toString();

/// Uses the operating system's PDF engine (PDFKit on iOS, PdfRenderer on Android) through
/// the `adhyay/pdf` channel registered in AppDelegate.swift and MainActivity.kt.
class ChannelPdfPageRenderer implements PdfPageRenderer {
  static const _channel = MethodChannel('adhyay/pdf');
  static final _sha256 = RegExp(r'^[a-f0-9]{64}$');

  @override
  Future<RenderedPdfPage> render({
    required String sha256,
    required Future<Uint8List> Function() bytes,
    required int pageIndex,
    required int widthPx,
  }) async {
    // Validated so a server-supplied value can never shape a file path.
    if (!_sha256.hasMatch(sha256)) {
      throw const ApiException(ApiErrorCode.integrity);
    }
    final file = File('${Directory.systemTemp.path}/adhyay-pdf-$sha256.pdf');
    // ponytail: hashes on the UI isolate (fine for these small PDFs); move to Isolate.run
    // for full-size textbooks.
    if (await file.exists() && _digest(await file.readAsBytes()) != sha256) {
      await file.delete();
    }
    if (!await file.exists()) {
      final data = await bytes();
      if (_digest(data) != sha256) {
        throw const ApiException(ApiErrorCode.integrity);
      }
      final tmp = File('${file.path}.part');
      await tmp.writeAsBytes(data, flush: true);
      await tmp.rename(file.path);
    }
    try {
      final result = await _channel.invokeMapMethod<String, Object?>(
        'renderPage',
        {'path': file.path, 'pageIndex': pageIndex, 'widthPx': widthPx},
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

final pdfPageRendererProvider = Provider<PdfPageRenderer>(
  (ref) => ChannelPdfPageRenderer(),
);

/// One page of an original PDF, identified by the source record that points at it.
typedef PdfPageRequest = ({
  String assetPath,
  String sha256,
  int pageIndex,
  int widthPx,
});

/// The PDF behind a source page. Demo pages carry no asset path; any path works for them.
PdfPageRequest? pdfPageOf(SourcePage page, int widthPx) {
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
          );
    });
