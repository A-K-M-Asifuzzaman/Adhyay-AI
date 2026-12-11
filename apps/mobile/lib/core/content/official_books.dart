import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import 'content_repository.dart';
import 'models.dart';
import 'pdf_page_renderer.dart';

/// What the learner can do with an official book now (decided by the server).
enum BookAvailability {
  /// Usable in Adhyay: reader, search, AI Teacher, practice.
  available,

  /// Adhyay has this exact file processed; adding downloads it from NCTB on this device.
  addToLibrary,

  /// Opens on nctb.gov.bd.
  officialLink,
}

/// A row of the public NCTB 2026 catalogue (Classes 6-10).
@immutable
class OfficialBook {
  const OfficialBook(
    this.title,
    this.grade,
    this.subjectFamily,
    this.page, {
    this.bookId = '',
    this.availability = BookAvailability.officialLink,
    this.pdfUrl,
    this.sourceSha256,
  });

  factory OfficialBook.fromJson(Map<String, Object?> j) => OfficialBook(
    j['title']! as String,
    j['grade']! as String,
    j['subject_family'] as String?,
    Uri.parse(j['official_page']! as String),
    bookId: j['book_id'] as String? ?? '',
    availability: switch (j['availability']) {
      'available' => BookAvailability.available,
      'add_to_library' => BookAvailability.addToLibrary,
      _ => BookAvailability.officialLink,
    },
    pdfUrl: j['pdf_url'] as String?,
    sourceSha256: j['source_sha256'] as String?,
  );

  final String title, grade, bookId;
  final String? subjectFamily, pdfUrl, sourceSha256;
  final Uri page;
  final BookAvailability availability;
}

final officialBooksProvider = FutureProvider.autoDispose<List<OfficialBook>>((
  ref,
) async {
  final selection = ref.watch(catalogueSelectionProvider);
  if (!ref.watch(usesApiProvider) || selection == null) return const [];
  final api = ref.watch(apiClientProvider);
  return (await api.get(
    '/v1/nctb/official-books?grade=${selection.grade}&medium=${selection.medium}',
    (d) => [
      for (final b in asJson(d)['items']! as List)
        OfficialBook.fromJson(asJson(b)),
    ],
  )).data;
});

/// NCTB's own distribution of the official PDFs. The only non-API address the app fetches a
/// book from, and never with the learner's credentials.
final _officialPdf = RegExp(
  r'^https://drive\.egovcloud\.gov\.bd/index\.php/s/[A-Za-z0-9]{8,32}/download$',
);

bool isOfficialPdf(String url) => _officialPdf.hasMatch(url);

/// Downloads an official PDF from NCTB. The caller checks its SHA-256 (PdfCache does).
Future<Uint8List> fetchOfficialPdf(String url, {Dio? dio}) async {
  if (!isOfficialPdf(url)) throw const ApiException(ApiErrorCode.badResponse);
  try {
    final response = await (dio ?? Dio()).get<List<int>>(
      url,
      options: Options(
        responseType: ResponseType.bytes,
        receiveTimeout: const Duration(minutes: 5),
      ),
    );
    return Uint8List.fromList(response.data ?? const []);
  } on DioException catch (e) {
    throw ApiException.fromDio(e);
  }
}

/// Adds an official book to the learner's library: the device downloads it from NCTB, the
/// cache refuses bytes whose hash differs from the processed file's, and the server records
/// that this learner holds that exact file.
final addToLibraryProvider = Provider<Future<void> Function(OfficialBook)>((
  ref,
) {
  return (book) async {
    final sha = book.sourceSha256, url = book.pdfUrl;
    if (sha == null || url == null) {
      throw const ApiException(ApiErrorCode.badResponse);
    }
    await PdfCache.shared.file(sha, () => fetchOfficialPdf(url));
    await ref
        .read(apiClientProvider)
        .post('/v1/library', {
          'book_id': book.bookId,
          'source_sha256': sha,
        }, (d) => d);
    ref.invalidate(officialBooksProvider);
    ref.invalidate(editionsProvider);
  };
});
