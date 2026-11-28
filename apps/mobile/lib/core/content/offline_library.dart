import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../auth/auth.dart';
import 'content_repository.dart';
import 'models.dart';
import 'pdf_page_renderer.dart';

/// Rights under which a copy may be kept on the device. Books whose rights are `unknown`
/// or `source_link_only` are read online only.
const offlineRights = {'synthetic', 'rehosting_authorized'};

bool canKeepOffline(Book book) =>
    offlineRights.contains(book.rightsStatus) &&
    book.revisionId != null &&
    book.sourceSha256 != null;

final _safeId = RegExp(r'^[A-Za-z0-9_.:-]{1,128}$');
String _sha(List<int> bytes) => crypto.sha256.convert(bytes).toString();
String _codePoints(String text, int start, int end) {
  final runes = text.runes.toList();
  if (start < 0 || end > runes.length || start >= end) return '';
  return String.fromCharCodes(runes.sublist(start, end));
}

/// A stored copy failed verification. It is never shown; the learner downloads it again.
class OfflineDamaged implements Exception {
  const OfflineDamaged();
}

/// One downloaded book revision. Built only from records that pass every check below, so
/// reading it offline shows exactly what the server served for that revision.
@immutable
class OfflineBook {
  const OfflineBook._({
    required this.book,
    required this.chapters,
    required this.sections,
    required this.pages,
    required this.citations,
    required this.downloadedAt,
  });

  factory OfflineBook.fromRecords(
    Map<String, Object?> records,
    DateTime downloadedAt,
  ) {
    try {
      final book = Book.fromJson(asJson(records['book']));
      final revision = book.revisionId;
      final sha = book.sourceSha256;
      if (!canKeepOffline(book) ||
          !_safeId.hasMatch(book.id) ||
          !_safeId.hasMatch(revision!)) {
        throw const OfflineDamaged();
      }
      final chapters = [
        for (final c in records['chapters']! as List)
          Chapter.fromJson(asJson(c)),
      ]..sort((a, z) => a.order.compareTo(z.order));
      final sections = {
        for (final MapEntry(:key, :value) in asJson(
          records['sections'],
        ).entries)
          key: [for (final s in value! as List) Section.fromJson(asJson(s))],
      };
      final pages = {
        for (final MapEntry(:key, :value) in asJson(records['pages']).entries)
          key: SourcePage.fromJson(asJson(value)),
      };
      final citations = {
        for (final MapEntry(:key, :value) in asJson(
          records['citations'],
        ).entries)
          key: Citation.fromJson(asJson(value)),
      };
      bool ours(String? bookId, String? rev) =>
          bookId == book.id && (rev == null || rev == revision);
      for (final c in chapters) {
        if (!ours(c.bookId, c.revisionId) || !sections.containsKey(c.id)) {
          throw const OfflineDamaged();
        }
      }
      for (final MapEntry(key: chapterId, value: list) in sections.entries) {
        for (final s in list) {
          if (s.chapterId != chapterId ||
              s.sourcePageIds.any((id) => !pages.containsKey(id)) ||
              (s.blocks ?? const []).any(
                (b) =>
                    !pages.containsKey(b.sourcePageId) ||
                    (b.citationId != null &&
                        !citations.containsKey(b.citationId)),
              )) {
            throw const OfflineDamaged();
          }
        }
      }
      for (final MapEntry(:key, value: p) in pages.entries) {
        if (p.id != key ||
            !ours(p.bookId, p.revisionId) ||
            p.sourceSha256 != sha ||
            p.textSha256 != _sha(utf8.encode(p.originalText))) {
          throw const OfflineDamaged();
        }
      }
      // Citation integrity: every stored quote is exactly its span of the stored page.
      for (final MapEntry(:key, value: c) in citations.entries) {
        final page = pages[c.sourcePageId];
        if (c.id != key ||
            page == null ||
            !ours(c.bookId, c.revisionId) ||
            c.sourceSha256 != sha ||
            c.pageTextSha256 != page.textSha256 ||
            _codePoints(page.originalText, c.spanStart, c.spanEnd) != c.quote) {
          throw const OfflineDamaged();
        }
      }
      return OfflineBook._(
        book: book,
        chapters: chapters,
        sections: sections,
        pages: pages,
        citations: citations,
        downloadedAt: downloadedAt,
      );
    } on OfflineDamaged {
      rethrow;
    } on Object {
      throw const OfflineDamaged();
    }
  }

  final Book book;
  final List<Chapter> chapters;
  final Map<String, List<Section>> sections;
  final Map<String, SourcePage> pages;
  final Map<String, Citation> citations;
  final DateTime downloadedAt;

  String get pdfSha256 => book.sourceSha256!;

  String get pdfAssetPath =>
      pages.values.map((p) => p.pdfAssetPath).nonNulls.firstOrNull ??
      '/v1/catalog/books/${Uri.encodeComponent(book.id)}/source.pdf'
          '?revision_id=${Uri.encodeComponent(book.revisionId!)}';
}

/// A stored download: [offline] is null when its copy failed verification.
typedef OfflineEntry = ({
  String bookId,
  String revisionId,
  OfflineBook? offline,
});

/// Downloaded textbooks for one learner, in persistent app storage:
///
/// ```text
/// root/BOOK@REVISION.json   catalogue records + SHA-256 of them, written last
/// root/pdf/                 the original PDFs, in a PdfCache
/// ```
///
/// A download is visible only once its record file is published by an atomic rename, after
/// the verified PDF, so an interrupted download leaves nothing that looks complete: the
/// learner downloads again and the already verified PDF is reused. Every read re-verifies
/// the records; the PDF is re-verified by [PdfCache] each time it is opened.
class OfflineLibrary {
  OfflineLibrary(
    this.root, {
    this.staleAfter = const Duration(minutes: 10),
    Future<void> Function(File file, List<int> bytes)? write,
  }) : _write = write ?? ((f, b) => f.writeAsBytes(b, flush: true)),
       pdfs = PdfCache(Directory('${root.path}/pdf'), write: write);

  final Directory root;
  final Duration staleAfter;
  final PdfCache pdfs;
  final Future<void> Function(File file, List<int> bytes) _write;
  final _inFlight = <String, Future<OfflineBook>>{};
  static var _counter = 0;

  static String key(String bookId, String revisionId) => '$bookId@$revisionId';

  File _file(String bookId, String revisionId) {
    // Validated so server-supplied ids can never shape a file path.
    if (!_safeId.hasMatch(bookId) || !_safeId.hasMatch(revisionId)) {
      throw const ApiException(ApiErrorCode.integrity);
    }
    return File('${root.path}/${key(bookId, revisionId)}.json');
  }

  bool get busy => _inFlight.isNotEmpty;

  /// Every stored download, verified. Damaged copies are listed with no book.
  Future<List<OfflineEntry>> entries() async {
    if (!await root.exists()) return const [];
    final out = <OfflineEntry>[];
    final cutoff = DateTime.now().subtract(staleAfter);
    await for (final entity in root.list()) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last;
      if (name.endsWith('.part')) {
        // Left by a run that stopped mid-write.
        if (!busy && (await entity.lastModified()).isBefore(cutoff)) {
          await _delete(entity);
        }
        continue;
      }
      if (!name.endsWith('.json')) continue;
      final parts = name.substring(0, name.length - 5).split('@');
      if (parts.length != 2) continue;
      OfflineBook? offline;
      try {
        offline = await _read(entity, parts[0], parts[1]);
      } on OfflineDamaged {
        offline = null;
      }
      out.add((bookId: parts[0], revisionId: parts[1], offline: offline));
    }
    return out..sort((a, z) => a.bookId.compareTo(z.bookId));
  }

  Future<OfflineBook> _read(File file, String bookId, String revisionId) async {
    try {
      final json = asJson(jsonDecode(await file.readAsString()));
      final records = asJson(json['records']);
      if (json['format'] != 1 ||
          json['sha256'] != _sha(utf8.encode(jsonEncode(records)))) {
        throw const OfflineDamaged();
      }
      final offline = OfflineBook.fromRecords(
        records,
        DateTime.parse(json['downloaded_at']! as String),
      );
      if (offline.book.id != bookId ||
          offline.book.revisionId != revisionId ||
          !await pdfs.target(offline.pdfSha256).exists()) {
        throw const OfflineDamaged();
      }
      return offline;
    } on OfflineDamaged {
      rethrow;
    } on Object {
      throw const OfflineDamaged();
    }
  }

  /// Downloads [book]'s exact revision: [records] fetches the catalogue records, [pdf] the
  /// original PDF. Concurrent calls for the same revision share one download.
  Future<OfflineBook> download(
    Book book, {
    required Future<Map<String, Object?>> Function(
      void Function(int done, int total) progress,
    )
    records,
    required Future<Uint8List> Function(String assetPath) pdf,
    void Function(int done, int total)? progress,
  }) {
    if (!canKeepOffline(book)) {
      return Future.error(const ApiException(ApiErrorCode.rightsRestricted));
    }
    final k = key(book.id, book.revisionId!);
    return _inFlight[k] ??= _download(book, records, pdf, progress)
        .whenComplete(() {
          _inFlight.remove(k);
        });
  }

  Future<OfflineBook> _download(
    Book book,
    Future<Map<String, Object?>> Function(void Function(int, int)) records,
    Future<Uint8List> Function(String) pdf,
    void Function(int, int)? progress,
  ) async {
    var total = 1;
    final raw = await records((done, known) {
      total = known + 1; // + the PDF
      progress?.call(done, total);
    });
    final OfflineBook offline;
    try {
      offline = OfflineBook.fromRecords(raw, DateTime.now().toUtc());
    } on OfflineDamaged {
      throw const ApiException(ApiErrorCode.integrity);
    }
    if (offline.book.id != book.id ||
        offline.book.revisionId != book.revisionId ||
        offline.pdfSha256 != book.sourceSha256) {
      throw const ApiException(ApiErrorCode.integrity);
    }
    final file = _file(book.id, book.revisionId!);
    final body = utf8.encode(
      jsonEncode({
        'format': 1,
        'downloaded_at': offline.downloadedAt.toIso8601String(),
        'sha256': _sha(utf8.encode(jsonEncode(raw))),
        'records': raw,
      }),
    );
    final part = File(
      '${file.path}.$pid-${_counter++}-${DateTime.now().microsecondsSinceEpoch}.part',
    );
    try {
      await pdfs.file(offline.pdfSha256, () => pdf(offline.pdfAssetPath));
      await root.create(recursive: true);
      await _write(part, body);
      await part.rename(file.path);
    } on FileSystemException catch (e) {
      await _delete(part);
      // ENOSPC is 28 on Android (Linux), iOS and macOS.
      if (e.osError?.errorCode == 28) {
        throw const ApiException(ApiErrorCode.noSpace);
      }
      rethrow;
    }
    progress?.call(total, total);
    return offline;
  }

  /// Deletes one download, and any PDF no remaining download uses.
  Future<void> remove(String bookId, String revisionId) async {
    await _delete(_file(bookId, revisionId));
    await _dropUnusedPdfs();
  }

  Future<void> _dropUnusedPdfs() async {
    if (busy || !await pdfs.directory.exists()) return;
    final used = {
      for (final e in await entries())
        if (e.offline case final o?) pdfs.target(o.pdfSha256).path,
    };
    await for (final entity in pdfs.directory.list()) {
      if (entity is File && !used.contains(entity.path)) await _delete(entity);
    }
  }

  static Future<void> _delete(File file) async {
    try {
      await file.delete();
    } on FileSystemException {
      // Already gone.
    }
  }
}

/// Persistent storage for downloads (application support directory), set in `main`.
/// Null: this build keeps no downloads.
final offlineStorageProvider = Provider<Directory?>((ref) => null);

/// The signed-in learner's downloads. Each learner has a separate folder that sign-out
/// deletes; another account's folder (left by an interrupted sign-out) is deleted here
/// rather than shown.
final offlineLibraryProvider = Provider<OfflineLibrary?>((ref) {
  final base = ref.watch(offlineStorageProvider);
  final owner = ref.watch(sessionOwnerProvider);
  if (base == null || owner == null || !ref.watch(usesApiProvider)) return null;
  final name = _sha(utf8.encode(owner)).substring(0, 32);
  final parent = Directory('${base.path}/offline');
  unawaited(
    () async {
      if (!await parent.exists()) return;
      await for (final dir in parent.list()) {
        if (dir is Directory && dir.path.split('/').last != name) {
          await dir.delete(recursive: true);
        }
      }
    }().catchError((Object _) {}),
  );
  return OfflineLibrary(Directory('${parent.path}/$name'));
});

/// Deletes the learner's downloads; part of signing out.
Future<void> forgetDownloads(OfflineLibrary? library) async {
  if (library == null) return;
  try {
    await library.root.delete(recursive: true);
  } on FileSystemException {
    // Nothing downloaded.
  }
}

final offlineEntriesProvider = FutureProvider<List<OfflineEntry>>(
  (ref) async => await ref.watch(offlineLibraryProvider)?.entries() ?? const [],
);

@immutable
class DownloadProgress {
  const DownloadProgress(this.done, this.total, {this.error});

  final int done;
  final int total;

  /// Set when the download stopped; the learner can try again.
  final Object? error;

  double? get fraction => total == 0 ? null : done / total;
}

/// Downloads in progress or failed, by [OfflineLibrary.key]. In memory only.
class OfflineDownloads extends Notifier<Map<String, DownloadProgress>> {
  @override
  Map<String, DownloadProgress> build() {
    ref.watch(offlineLibraryProvider);
    return const {};
  }

  void _set(String key, DownloadProgress? value) {
    if (!ref.mounted) return;
    final next = {...state};
    value == null ? next.remove(key) : next[key] = value;
    state = next;
  }

  Future<void> download(Book book) async {
    final library = ref.read(offlineLibraryProvider);
    final api = switch (ref.read(contentRepositoryProvider)) {
      final OfflineAwareRepository r => r.api,
      final ApiContentRepository r => r,
      _ => null,
    };
    final revision = book.revisionId;
    if (library == null || api == null || revision == null) return;
    final key = OfflineLibrary.key(book.id, revision);
    _set(key, const DownloadProgress(0, 0));
    try {
      await library.download(
        book,
        records: (progress) => api.offlineRecords(book, progress: progress),
        pdf: api.sourcePdf,
        progress: (done, total) => _set(key, DownloadProgress(done, total)),
      );
      _set(key, null);
    } on Object catch (e) {
      _set(key, DownloadProgress(0, 0, error: e));
    }
    _changed();
  }

  Future<void> remove(String bookId, String revisionId) async {
    await ref.read(offlineLibraryProvider)?.remove(bookId, revisionId);
    _changed();
  }

  void _changed() {
    if (ref.mounted) ref.invalidate(offlineEntriesProvider);
  }
}

final offlineDownloadsProvider =
    NotifierProvider<OfflineDownloads, Map<String, DownloadProgress>>(
      OfflineDownloads.new,
    );

/// The backend catalogue, with downloaded revisions read from the device. Revisions are
/// immutable, so a pinned revision that is downloaded is served locally whether or not
/// there is a connection; only discovering the current book needs the network, and when
/// that fails the downloaded copy of the chosen book is offered instead, marked as such.
/// Online, every record comes from the catalogue, which applies the book's permission as it
/// stands now; the downloaded copy is used only when the catalogue cannot be reached. When
/// the catalogue says a downloaded revision is no longer available (its permission was
/// revoked, expired or narrowed), the copy is deleted from the device. A device that never
/// reconnects keeps its copy: that cannot be recalled.
class OfflineAwareRepository implements ContentRepository {
  OfflineAwareRepository(
    this.api,
    this.library,
    this._entries, {
    this.onWithdrawn,
  });

  final ApiContentRepository api;
  final OfflineLibrary library;

  /// The verified downloads, as [offlineEntriesProvider] read them.
  final Future<List<OfflineEntry>> _entries;

  /// Told when a copy was deleted because the server no longer serves it.
  final void Function()? onWithdrawn;

  final _withdrawn = <String>{};

  Future<List<OfflineBook>> _all() async => [
    for (final e in await _entries)
      if (e.offline case final o?)
        if (!_withdrawn.contains(o.book.revisionId)) o,
  ];

  Future<OfflineBook?> _at(String? revisionId) async {
    if (revisionId == null) return null;
    for (final b in await _all()) {
      if (b.book.revisionId == revisionId) return b;
    }
    return null;
  }

  static bool _unreachable(Object e) =>
      e is ApiException &&
      (e.code == ApiErrorCode.network || e.code == ApiErrorCode.timeout);

  /// The server answered that this record is not available to this learner now.
  static bool _refused(Object e) =>
      e is ApiException &&
      (e.code == ApiErrorCode.notFound || e.code == ApiErrorCode.forbidden);

  static Never _missing() => throw const ApiException(ApiErrorCode.notFound);

  Future<void> _withdraw(OfflineBook b) async {
    final revision = b.book.revisionId!;
    if (!_withdrawn.add(revision)) return;
    await library.remove(b.book.id, revision);
    await api.evictPdf(b.pdfSha256);
    onWithdrawn?.call();
  }

  /// The catalogue first; the downloaded copy of [revisionId] only when it is unreachable.
  Future<T> _read<T>(
    String? revisionId,
    Future<T> Function() online,
    T? Function(OfflineBook) stored,
  ) async {
    try {
      return await online();
    } on ApiException catch (e) {
      final b = await _at(revisionId);
      if (b == null) rethrow;
      if (_refused(e)) {
        await _withdraw(b);
        rethrow;
      }
      if (!_unreachable(e)) rethrow;
      return stored(b) ?? _missing();
    }
  }

  @override
  Future<Book> activeBook() async {
    try {
      return await api.activeBook();
    } on ApiException catch (e) {
      final choice = api.selection;
      if (!_unreachable(e) || choice == null) rethrow;
      for (final b in await _all()) {
        final book = b.book;
        if (book.subjectId == choice.subjectId &&
            book.medium == choice.medium &&
            book.editionId == api.editionId &&
            book.grades.contains(choice.grade)) {
          return book.asOfflineCopy(b.downloadedAt);
        }
      }
      rethrow;
    }
  }

  @override
  Future<List<Chapter>> chapters(String bookId, String? revisionId) => _read(
    revisionId,
    () => api.chapters(bookId, revisionId),
    (b) => b.book.id == bookId ? b.chapters : null,
  );

  @override
  Future<List<Section>> sections(String chapterId, String? revisionId) => _read(
    revisionId,
    () => api.sections(chapterId, revisionId),
    (b) => b.sections[chapterId],
  );

  @override
  Future<SourcePage> page(String pageId, String? revisionId) => _read(
    revisionId,
    () => api.page(pageId, revisionId),
    (b) => b.pages[pageId],
  );

  @override
  Future<Citation> citation(String citationId, String? revisionId) async {
    try {
      return await _read(
        revisionId,
        () => api.citation(citationId, revisionId),
        (b) => b.citations[citationId],
      );
    } on ApiException catch (e) {
      // A deep link names no revision: offline, any downloaded copy holding it will do.
      if (!_unreachable(e) || revisionId != null) rethrow;
      for (final b in await _all()) {
        if (b.citations[citationId] case final c?) return c;
      }
      rethrow;
    }
  }

  @override
  Future<Uint8List> sourcePdf(String assetPath) async {
    for (final b in await _all()) {
      if (b.pdfAssetPath == assetPath) {
        // Verified on every open; a damaged copy is fetched again when online.
        final file = await library.pdfs.file(
          b.pdfSha256,
          () => api.sourcePdf(assetPath),
        );
        return file.readAsBytes();
      }
    }
    return api.sourcePdf(assetPath);
  }

  @override
  Future<List<GlossaryEntry>> glossary() => api.glossary();
}
