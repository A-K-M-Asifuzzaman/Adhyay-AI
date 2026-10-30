import 'dart:convert';
import 'dart:io';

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
  Future<RenderedPdfPage> render({
    required String documentKey,
    required Future<Uint8List> Function() bytes,
    required int pageIndex,
    required int widthPx,
  });
}

/// Uses the operating system's PDF engine (PDFKit on iOS, PdfRenderer on Android) through
/// the `adhyay/pdf` channel registered in AppDelegate.swift and MainActivity.kt.
class ChannelPdfPageRenderer implements PdfPageRenderer {
  static const _channel = MethodChannel('adhyay/pdf');
  static final _safeKey = RegExp(r'^[A-Za-z0-9_-]{1,200}$');

  @override
  Future<RenderedPdfPage> render({
    required String documentKey,
    required Future<Uint8List> Function() bytes,
    required int pageIndex,
    required int widthPx,
  }) async {
    // Keys are validated so a server-supplied value can never shape a file path.
    if (!_safeKey.hasMatch(documentKey)) {
      throw const ApiException(ApiErrorCode.badResponse);
    }
    final file = File(
      '${Directory.systemTemp.path}/adhyay-pdf-$documentKey.pdf',
    );
    if (!await file.exists()) {
      final tmp = File('${file.path}.part');
      await tmp.writeAsBytes(await bytes(), flush: true);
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

/// Cache key for a book's PDF: its content digest when present, else its id and revision.
String pdfDocumentKey(Book book) {
  final digest = book.sourceSha256;
  if (digest != null && RegExp(r'^[a-f0-9]{64}$').hasMatch(digest)) {
    return digest;
  }
  return base64Url
      .encode(utf8.encode('${book.id}:${book.revisionId}'))
      .replaceAll('=', '');
}

typedef PdfPageRequest = ({Book book, int pageIndex, int widthPx});

final renderedPdfPageProvider = FutureProvider.autoDispose
    .family<RenderedPdfPage, PdfPageRequest>((ref, request) {
      final repository = ref.watch(contentRepositoryProvider);
      return ref
          .watch(pdfPageRendererProvider)
          .render(
            documentKey: pdfDocumentKey(request.book),
            bytes: () => repository.sourcePdf(request.book),
            pageIndex: request.pageIndex,
            widthPx: request.widthPx,
          );
    });
