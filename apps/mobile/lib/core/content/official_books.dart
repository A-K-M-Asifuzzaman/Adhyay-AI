import 'dart:collection';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../auth/auth.dart';
import '../network/network_status.dart';
import '../settings/settings.dart';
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

/// The last listing the server gave, shown when it cannot be reached: still a list of
/// books (so screens and tests that only list them are unchanged), plus when it was saved.
class SavedOfficialBooks extends UnmodifiableListView<OfficialBook> {
  SavedOfficialBooks(super.source, this.savedAt);

  final DateTime savedAt;
}

/// The longest the listing may take end to end; past it, it counts as unreachable.
const officialBooksDeadline = Duration(seconds: 15);

/// The official catalogue for the chosen class and medium. Never retried automatically:
/// Riverpod shows a retrying provider as loading, and with the default backoff an
/// unreachable server kept this screen on a spinner for 38 s or more (10 attempts, longer
/// with connect timeouts). Instead, an unreachable server shows the learner's last saved
/// listing at once (or the error and Try again), and the listing reloads by itself when
/// the server answers again.
///
/// The saved listing is catalogue metadata only, kept per learner under `private.<uid>.`
/// (deleted at sign-out, never read for another account).
final officialBooksProvider = FutureProvider.autoDispose<List<OfficialBook>>((
  ref,
) async {
  final selection = ref.watch(catalogueSelectionProvider);
  if (!ref.watch(usesApiProvider) || selection == null) return const [];
  ref.listen(networkStatusProvider, (was, online) {
    if (online && was == false) ref.invalidateSelf();
  });
  final owner = ref.watch(sessionOwnerProvider);
  final key = owner == null
      ? null
      : 'private.$owner.official_books.${selection.grade}.${selection.medium}';
  final prefs = ref.read(sharedPreferencesProvider);
  final api = ref.watch(apiClientProvider);
  try {
    final items =
        (await api
                .get(
                  '/v1/nctb/official-books?grade=${selection.grade}&medium=${selection.medium}',
                  (d) => asJson(d)['items']! as List,
                )
                .timeout(
                  officialBooksDeadline,
                  onTimeout: () => throw const ApiException(
                    ApiErrorCode.timeout,
                    retryable: true,
                  ),
                ))
            .data;
    final books = [for (final b in items) OfficialBook.fromJson(asJson(b))];
    if (key != null) {
      await prefs.setString(
        key,
        jsonEncode({
          'saved_at': DateTime.now().toUtc().toIso8601String(),
          'items': items,
        }),
      );
    }
    return books;
  } on ApiException catch (e) {
    if (!e.serverUnreachable || key == null) rethrow;
    return _saved(prefs.getString(key)) ?? (throw e);
  }
}, retry: (_, _) => null);

SavedOfficialBooks? _saved(String? raw) {
  if (raw == null) return null;
  try {
    final j = asJson(jsonDecode(raw));
    return SavedOfficialBooks([
      for (final b in j['items']! as List) OfficialBook.fromJson(asJson(b)),
    ], DateTime.parse(j['saved_at']! as String));
  } on Object {
    return null; // unreadable: treated as never saved
  }
}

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
    await ref.read(apiClientProvider).post('/v1/library', {
      'book_id': book.bookId,
      'source_sha256': sha,
    }, (d) => d);
    ref.invalidate(officialBooksProvider);
    ref.invalidate(editionsProvider);
  };
});
