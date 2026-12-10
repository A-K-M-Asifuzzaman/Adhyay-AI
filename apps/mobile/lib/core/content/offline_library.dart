import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../auth/auth.dart';
import 'content_repository.dart';
import 'install_identity.dart';
import 'models.dart';
import 'pdf_page_renderer.dart';
import 'rights_ledger.dart';

/// Rights under which a copy may be kept on the device. Books whose rights are `unknown`
/// or `source_link_only` are read online only.
const offlineRights = {'synthetic', 'rehosting_authorized', 'learner_copy'};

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
/// root/render/              PDFs of pages viewed online, kept while being rendered
/// root/rights.json          withdrawn revisions and what each cached PDF belongs to
/// ```
///
/// A withdrawn revision is never read again, whether or not its files could be deleted;
/// failed deletions are retried on the next start, and cached PDFs no record accounts for
/// are removed then too. Sign-out deletes the whole folder.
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
    Future<void> Function(File file)? delete,
    void Function(File file)? deleteSync,
    String? installId,
    String? account,
  }) : _write = write ?? ((f, b) => f.writeAsBytes(b, flush: true)),
       _deleteFile = delete ?? ((f) => f.delete()),
       ledger = RightsLedger.open(
         File('${root.path}/rights.json'),
         protectedFiles: _holdsProtectedFiles(root),
         installId: installId,
         account: account,
       ) {
    // A download's PDF is never opened once its revision is withdrawn, nor while trust in
    // the record is lost or a sign-out is unfinished.
    pdfs = PdfCache(
      Directory('${root.path}/pdf'),
      write: write,
      refuse: (sha) =>
          _closed || ledger.trustLost || ledger.withdrawnPdfs.contains(sha),
      deleteSync: deleteSync,
    );
    // A PDF kept for pages viewed online is used only with a page record the server has
    // just served; it is refused while its withdrawn revision's deletion is unconfirmed.
    render = PdfCache(
      Directory('${root.path}/render'),
      write: write,
      refuse: (sha) => _closed || ledger.pendingPdfs.contains(sha),
      deleteSync: deleteSync,
    );
  }

  /// Downloads, PDFs or temporary files: anything a lost record would leave unaccounted for.
  static bool _holdsProtectedFiles(Directory root) {
    if (!root.existsSync()) return false;
    for (final e in root.listSync(recursive: true)) {
      if (e is! File) continue;
      final name = e.uri.pathSegments.last;
      if (name != 'rights.json' && name != 'rights.json.part') return true;
    }
    return false;
  }

  /// Signed out (possibly unfinished): nothing here may be read or written.
  bool get _closed => ledger.signedOut;

  final Directory root;
  final Duration staleAfter;
  late final PdfCache pdfs;

  /// PDFs of pages viewed online, scoped to this learner and recorded in [ledger].
  late final PdfCache render;
  final RightsLedger ledger;
  final Future<void> Function(File file) _deleteFile;
  bool _recovered = false;
  final Future<void> Function(File file, List<int> bytes) _write;
  final _inFlight = <String, Future<OfflineBook>>{};

  /// Per revision, the tail of a chain of exclusive operations: publishing a download and
  /// purging a withdrawn revision never interleave. Other revisions are not held up.
  final _locks = <String, Future<void>>{};

  /// Per revision, bumped synchronously by every withdrawal. A download publishes only if
  /// the generation it was authorized under is still current.
  final _generation = <String, int>{};

  /// Per revision, downloads still running. Deletion is never recorded as complete while
  /// one of them could still leave a file behind.
  final _active = <String, int>{};

  /// Runs [body] once every earlier exclusive operation on [revision] has finished.
  Future<T> _exclusive<T>(String revision, Future<T> Function() body) {
    final previous = _locks[revision] ?? Future<void>.value();
    final done = Completer<void>();
    _locks[revision] = done.future;
    return previous.then((_) => body()).whenComplete(() {
      done.complete();
      if (identical(_locks[revision], done.future)) _locks.remove(revision);
    });
  }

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

  /// Every stored download, verified. Damaged copies are listed with no book. Withdrawn
  /// revisions are never listed. While the rights record is lost, nothing is listed unless
  /// [unverified] (reconciliation, which asks the server about each copy).
  Future<List<OfflineEntry>> entries({bool unverified = false}) async {
    if (!await root.exists()) return const [];
    if (!_recovered) {
      _recovered = true;
      await recover();
    }
    if (_closed) return const [];
    // While trust is lost nothing is listed (reconciliation asks the server about each
    // copy first); stale temporary files are removed either way.
    final listed = !ledger.trustLost || unverified;
    final out = <OfflineEntry>[];
    final cutoff = DateTime.now().subtract(staleAfter);
    await for (final entity in root.list()) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last;
      if (name.endsWith('.part')) {
        // The ledger owns its staging file. A download part may have been renamed
        // after the directory enumerated it, so missing metadata is expected.
        if (!busy && name != 'rights.json.part') {
          final info = await entity.stat();
          if (!busy &&
              info.type == FileSystemEntityType.file &&
              info.modified.isBefore(cutoff)) {
            await _tryDelete(entity);
          }
        }
        continue;
      }
      if (!listed || !name.endsWith('.json')) continue;
      final parts = name.substring(0, name.length - 5).split('@');
      if (parts.length != 2 || ledger.isWithdrawn(parts[1])) continue;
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
  ///
  /// [allowed] asks the server whether a copy may be kept: before starting, and again just
  /// before the copy is published, so a permission withdrawn mid-download (or a withdrawal
  /// recorded meanwhile) leaves nothing usable behind.
  Future<OfflineBook> download(
    Book book, {
    required Future<Map<String, Object?>> Function(
      void Function(int done, int total) progress,
    )
    records,
    required Future<Uint8List> Function(String assetPath) pdf,
    void Function(int done, int total)? progress,
    Future<bool> Function()? allowed,
  }) {
    if (!canKeepOffline(book)) {
      return Future.error(const ApiException(ApiErrorCode.rightsRestricted));
    }
    final k = key(book.id, book.revisionId!);
    return _inFlight[k] ??= _download(book, records, pdf, progress, allowed)
        .whenComplete(() {
          _inFlight.remove(k);
        });
  }

  Future<OfflineBook> _download(
    Book book,
    Future<Map<String, Object?>> Function(void Function(int, int)) records,
    Future<Uint8List> Function(String) pdf,
    void Function(int, int)? progress,
    Future<bool> Function()? allowed,
  ) async {
    const refused = ApiException(ApiErrorCode.rightsRestricted);
    final revision = book.revisionId!;
    if (_closed) throw refused;
    if (allowed != null) {
      if (!await allowed()) throw refused;
      // Authorized for offline use just now: a withdrawn revision may be kept again once
      // its old files are confirmed gone (deletion is retried first).
      final restored = await _exclusive(revision, () async {
        if (ledger.isPending(revision)) await _purge(revision);
        return ledger.restoreForDownload(revision);
      });
      if (!restored) throw refused;
    } else if (ledger.isWithdrawn(revision)) {
      throw refused;
    }
    // The authorization this download publishes under; any withdrawal from now on ends it.
    final generation = _generation[revision] ?? 0;
    _active.update(revision, (n) => n + 1, ifAbsent: () => 1);
    try {
      return await _fetchAndPublish(
        book,
        records,
        pdf,
        progress,
        allowed,
        generation,
      );
    } finally {
      if (_active.update(revision, (n) => n - 1) == 0) _active.remove(revision);
      // Withdrawn while this run was active: whatever it left is deleted now (its PDF
      // included, which no file on disk may name any more), and the deletion recorded
      // once nothing remains.
      if (ledger.isWithdrawn(revision)) {
        ledger.notePdfs(revision, {?book.sourceSha256});
        await _exclusive(revision, () => _purge(revision));
      }
    }
  }

  Future<OfflineBook> _fetchAndPublish(
    Book book,
    Future<Map<String, Object?>> Function(void Function(int, int)) records,
    Future<Uint8List> Function(String) pdf,
    void Function(int, int)? progress,
    Future<bool> Function()? allowed,
    int generation,
  ) async {
    const refused = ApiException(ApiErrorCode.rightsRestricted);
    final revision = book.revisionId!;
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
    bool superseded() =>
        (_generation[revision] ?? 0) != generation ||
        ledger.isWithdrawn(revision);
    // Withdrawn while the records arrived: nothing more is fetched or written.
    if (superseded()) throw refused;
    try {
      await pdfs.file(offline.pdfSha256, () => pdf(offline.pdfAssetPath));
      await root.create(recursive: true);
      ledger.ensureSaved();
      await _write(part, body);
      // Asked again at the last moment, then published only if no withdrawal happened
      // since this download was authorized: checked and renamed under the revision's lock,
      // which a withdrawal also takes, so the two never interleave.
      final stillAllowed =
          !superseded() && (allowed == null || await allowed());
      await _exclusive(revision, () async {
        if (!stillAllowed || _closed || superseded()) {
          await _tryDelete(part);
          throw refused;
        }
        await part.rename(file.path);
      });
    } on FileSystemException catch (e) {
      await _tryDelete(part);
      // ENOSPC is 28 on Android (Linux), iOS and macOS.
      if (e.osError?.errorCode == 28) {
        throw const ApiException(ApiErrorCode.noSpace);
      }
      rethrow;
    }
    progress?.call(total, total);
    return offline;
  }

  /// Deletes one download, and any PDF no remaining download uses. Throws when a file
  /// that should be gone is still there.
  Future<void> remove(String bookId, String revisionId) async {
    await _delete(_file(bookId, revisionId));
    await _dropUnusedPdfs();
  }

  /// The one way a copy stops being usable: the server refused [revisionId], or no longer
  /// lets this learner keep it. Recorded first (nothing of it is readable from then on),
  /// then every file of the revision found on disk is deleted and checked: its records and
  /// temporary files, its downloaded PDF and any PDF kept for rendering. Returns whether all
  /// are confirmed gone; only then is the deletion recorded as complete. Otherwise it stays
  /// pending, and is retried on the next start, the next withdrawal and before any new
  /// download of the revision.
  Future<bool> withdraw(
    String revisionId, {
    String? bookId,
    String? pdfSha256,
  }) async {
    if (!_safeId.hasMatch(revisionId)) {
      throw const ApiException(ApiErrorCode.integrity);
    }
    // Synchronously, before anything else can run: no read, and no download authorized
    // before this moment, can publish from now on.
    _generation.update(revisionId, (n) => n + 1, ifAbsent: () => 1);
    ledger.withdraw(revisionId, bookId: bookId, pdfSha256: pdfSha256);
    return _exclusive(revisionId, () => _purge(revisionId));
  }

  /// Files on disk that belong to [revisionId], whichever book they name and whether or not
  /// any listing would show them.
  List<File> _filesOf(String revisionId) => [
    if (root.existsSync())
      for (final f in root.listSync().whereType<File>())
        if (_revisionOfName(f.uri.pathSegments.last) == revisionId) f,
  ];

  /// The revision in `book@revision.json` or one of its temporary files.
  static String? _revisionOfName(String name) {
    if (name.startsWith('rights.json')) return null;
    final at = name.indexOf('@');
    final end = at < 0 ? -1 : name.indexOf('.json', at);
    return end < 0 ? null : name.substring(at + 1, end);
  }

  /// The PDF a stored record names, read without trusting the rest of it.
  static String? _pdfNamedBy(File f) {
    try {
      final json = asJson(jsonDecode(f.readAsStringSync()));
      return asJson(asJson(json['records'])['book'])['source_sha256']
          as String?;
    } on Object {
      return null;
    }
  }

  Future<bool> _purge(String revisionId) async {
    final files = _filesOf(revisionId);
    final shas = {
      ...ledger.pdfsOf(revisionId),
      for (final f in files) ?_pdfNamedBy(f),
    };
    // Kept with the tombstone: once the record naming a PDF is deleted, a PDF that could
    // not be deleted with it is still known, and its deletion is retried.
    ledger.notePdfs(revisionId, shas);
    var gone = true;
    for (final f in files) {
      try {
        await _delete(f);
      } on FileSystemException {
        gone = false;
      }
    }
    for (final sha in shas) {
      if (await render.evict(sha)) {
        ledger.forgetPdf(sha);
      } else {
        gone = false;
      }
      if (!_usedByAnother(sha, revisionId) && !await pdfs.evict(sha)) {
        gone = false;
      }
    }
    // Confirmed on disk, not inferred from the steps above, and only when no download of
    // the revision is still running (it would clean up after itself, then record this).
    if (gone &&
        _filesOf(revisionId).isEmpty &&
        !_active.containsKey(revisionId)) {
      ledger.markDeleted(revisionId);
    }
    return !ledger.isPending(revisionId);
  }

  bool _usedByAnother(String sha, String revisionId) {
    if (!root.existsSync()) return false;
    for (final f in root.listSync().whereType<File>()) {
      final name = f.uri.pathSegments.last;
      final rev = _revisionOfName(name);
      if (!name.endsWith('.json') || rev == null) continue;
      if (rev == revisionId || ledger.isWithdrawn(rev)) continue;
      if (_pdfNamedBy(f) == sha) return true;
    }
    return false;
  }

  /// On start: finish an interrupted sign-out, finish deletions a failure interrupted, and
  /// remove cached rendering PDFs no record accounts for (or whose withdrawn revision's
  /// deletion is unconfirmed). Temporary files are never readable; [entries] removes those
  /// old enough that no running download can own them.
  Future<void> recover() async {
    if (_closed) {
      // The learner signed in again after a sign-out that did not finish: their old files
      // are deleted first; the folder opens again only once it is empty.
      if (await _finishSignOut()) ledger.reset();
      return;
    }
    for (final revision in ledger.pendingDeletion.toList()) {
      await _exclusive(revision, () => _purge(revision));
    }
    for (final sha in render.cached()) {
      if (!ledger.knowsPdf(sha) || ledger.pendingPdfs.contains(sha)) {
        if (await render.evict(sha)) ledger.forgetPdf(sha);
      }
    }
  }

  /// Sign-out: the folder is closed at once (nothing readable), then every file is deleted,
  /// the rights record last. Returns whether the folder is gone. If not, it stays closed and
  /// the deletion is finished the next time this learner's folder is opened; another
  /// account deletes it on its own start (it never reads it).
  Future<bool> signOut() async {
    if (!root.existsSync()) return true;
    ledger.beginSignOut();
    return _finishSignOut();
  }

  Future<bool> _finishSignOut() async {
    if (!root.existsSync()) return true;
    var ok = true;
    for (final e in root.listSync(recursive: true)) {
      if (e is! File) continue;
      if (e.parent.path == root.path &&
          e.uri.pathSegments.last.startsWith('rights.json')) {
        continue; // the record goes last
      }
      try {
        await _delete(e);
      } on FileSystemException {
        ok = false;
      }
    }
    if (!ok) return false;
    try {
      for (final name in ['rights.json.part', 'rights.json']) {
        final f = File('${root.path}/$name');
        if (f.existsSync()) await _delete(f);
      }
      await root.delete(recursive: true);
    } on FileSystemException {
      return false;
    }
    return !root.existsSync();
  }

  Future<void> _dropUnusedPdfs() async {
    if (busy || !await pdfs.directory.exists()) return;
    final used = {
      for (final e in await entries(unverified: true))
        if (e.offline case final o?) pdfs.target(o.pdfSha256).path,
    };
    await for (final entity in pdfs.directory.list()) {
      if (entity is File && !used.contains(entity.path)) await _delete(entity);
    }
  }

  /// Deletes [file]; a file that is still there afterwards is a failure.
  Future<void> _delete(File file) async {
    try {
      await _deleteFile(file);
    } on FileSystemException {
      if (await file.exists()) rethrow;
    }
  }

  Future<void> _tryDelete(File file) async {
    try {
      await _delete(file);
    } on FileSystemException {
      // A temporary file: swept on the next start.
    }
  }
}

/// Keeps [offline] (downloads, their PDFs, rendering PDFs and the rights record) out of
/// device backups, so a restore never brings back a copy without the server's current
/// permission. iOS: `isExcludedFromBackup` through `adhyay/storage`. Android: declared in
/// `res/xml/backup_rules.xml` and `data_extraction_rules.xml`, nothing to do at run time.
/// A failure is reported and never stops the app; reconciliation still applies.
Future<void> excludeFromBackup(
  Directory offline, {
  bool ios = false,
  MethodChannel channel = const MethodChannel('adhyay/storage'),
}) async {
  if (!ios) return;
  try {
    await channel.invokeMethod<void>('excludeFromBackup', offline.path);
  } on Object catch (e) {
    debugPrint('Downloads could not be excluded from backup: $e');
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
      // Never read by this account (each folder is keyed by its own learner); retried on
      // every start until it is gone.
    }().catchError((Object e) {
      debugPrint('Another account\'s files remain: $e');
    }),
  );
  // PDFs earlier versions kept in the shared temporary folder, for any account.
  unawaited(_sweepShared());
  // Bound to this installation and this learner: a folder restored from a backup or
  // carried over from elsewhere is not trusted until the server confirms its copies.
  return OfflineLibrary(
    Directory('${parent.path}/$name'),
    installId: ref.watch(installIdProvider),
    account: name,
  );
});

Future<void> _sweepShared() async {
  for (final sha in PdfCache.shared.cached()) {
    await PdfCache.shared.evict(sha);
  }
}

/// Deletes the learner's downloads and cached PDFs; part of signing out. Returns whether
/// everything is gone. If not, the folder stays closed (nothing in it is readable) and the
/// deletion is finished on the next start, by this learner or by any other account.
Future<bool> forgetDownloads(OfflineLibrary? library) async {
  await _sweepShared();
  if (library == null) return true;
  final gone = await library.signOut();
  if (!gone) {
    debugPrint('Sign-out: some downloaded files could not be deleted yet.');
  }
  return gone;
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
        // Asked before starting and again just before the copy is kept.
        allowed: () async => (await api.availability(revision)).offlineCopy,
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

/// The backend catalogue, with downloaded revisions as a fallback. Online, every record comes
/// from the catalogue, which applies the book's permission as it stands now; the downloaded
/// copy is used only when no response arrives at all. Downloads are reconciled with the
/// server after the first successful catalogue read and on every access refresh; a copy the
/// server no longer lets this learner keep is withdrawn. A device that never reconnects
/// keeps its copy: that cannot be recalled.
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

  bool _reconciled = false;

  Future<List<OfflineBook>> _all() async => [
    for (final e in await _entries)
      if (e.offline case final o?)
        if (!_withdrawn.contains(o.book.revisionId) &&
            !library.ledger.isWithdrawn(o.book.revisionId))
          o,
  ];

  Future<OfflineBook?> _at(String? revisionId) async {
    if (revisionId == null) return null;
    for (final b in await _all()) {
      if (b.book.revisionId == revisionId) return b;
    }
    return null;
  }

  static bool _unreachable(Object e) =>
      e is ApiException && e.serverUnreachable;

  /// The server answered that this record is not available to this learner now.
  static bool _refused(Object e) =>
      e is ApiException &&
      (e.code == ApiErrorCode.notFound || e.code == ApiErrorCode.forbidden);

  static Never _missing() => throw const ApiException(ApiErrorCode.notFound);

  Future<void> _withdraw(OfflineBook b) async {
    final revision = b.book.revisionId!;
    if (!_withdrawn.add(revision)) return;
    // Recorded before deletion: a copy that cannot be deleted is still never read.
    await library.withdraw(revision, bookId: b.book.id, pdfSha256: b.pdfSha256);
    onWithdrawn?.call();
  }

  /// Asks the server about every downloaded revision, exactly, and withdraws each one it
  /// no longer lets this learner keep. A failed question (no connection, a server error)
  /// withdraws nothing and proves nothing: absence from a catalogue listing is never read
  /// as revocation. Returns how many copies were withdrawn.
  Future<int> reconcile() async {
    final stored = library.ledger.trustLost
        ? [
            for (final e in await library.entries(unverified: true))
              (e.bookId, e.revisionId, e.offline?.pdfSha256),
          ]
        : [
            for (final e in await _entries)
              (e.bookId, e.revisionId, e.offline?.pdfSha256),
          ];
    var withdrawn = 0;
    var confirmed = true;
    for (final (bookId, revision, sha) in stored) {
      if (_withdrawn.contains(revision)) continue;
      try {
        final a = await api.availability(revision);
        if (a.available && a.offlineCopy) continue;
        _withdrawn.add(revision);
        await library.withdraw(revision, bookId: bookId, pdfSha256: sha);
        withdrawn++;
      } on ApiException {
        confirmed = false;
      }
    }
    if (confirmed) library.ledger.restoreTrust();
    if (withdrawn > 0) onWithdrawn?.call();
    return withdrawn;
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

  /// Once per repository, whenever the server has answered (with the book or without it,
  /// as when it was withdrawn from the catalogue): check every download with it.
  Future<void> _reconcileOnce() async {
    if (_reconciled) return;
    _reconciled = true;
    await reconcile();
  }

  @override
  Future<Book> activeBook() async {
    try {
      final book = await api.activeBook();
      await _reconcileOnce();
      return book;
    } on ApiException catch (e) {
      final choice = api.selection;
      if (!_unreachable(e)) {
        await _reconcileOnce();
        rethrow;
      }
      if (choice == null) rethrow;
      for (final b in await _all()) {
        final book = b.book;
        if (book.subjectId == choice.subjectId &&
            (choice.bookId == null || book.id == choice.bookId) &&
            (choice.revisionId == null ||
                book.revisionId == choice.revisionId) &&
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
