import 'dart:convert';
import 'dart:io';

/// What this learner's device must remember about rights, across restarts:
///
/// - **withdrawn** revisions: the server said a downloaded or cached copy may no longer be
///   kept. Recorded *before* anything is deleted, so a deletion that fails can never make the
///   copy readable again; deletions still pending are retried on the next start.
/// - **pdfs**: which book revision each PDF kept for rendering belongs to, so it can be
///   found and evicted after a restart, and orphans removed.
///
/// One small JSON file in the learner's own folder, written atomically (write, then rename)
/// and synchronously. A file that cannot be read is treated as lost trust: no downloaded
/// copy is read offline until the server has confirmed each one again.
class RightsLedger {
  RightsLedger._(this.file, this._withdrawn, this._pdfs, this.trustLost);

  factory RightsLedger.open(File file) {
    if (!file.existsSync()) return RightsLedger._(file, {}, {}, false);
    try {
      final json = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
      if (json['format'] != 1) throw const FormatException('format');
      Map<String, Map<String, Object?>> table(String key) => {
        for (final MapEntry(:key, :value) in (json[key]! as Map).entries)
          key as String: (value as Map).cast<String, Object?>(),
      };
      return RightsLedger._(
        file,
        table('withdrawn'),
        table('pdfs'),
        json['trust_lost'] == true,
      );
    } on Object {
      return RightsLedger._(file, {}, {}, true);
    }
  }

  final File file;
  final Map<String, Map<String, Object?>> _withdrawn;
  final Map<String, Map<String, Object?>> _pdfs;

  /// The record could not be read: downloaded copies are unverified until reconciled.
  bool trustLost;

  bool isWithdrawn(String? revisionId) =>
      revisionId != null && _withdrawn.containsKey(revisionId);

  /// Withdrawn revisions whose files are not yet confirmed deleted.
  Iterable<String> get pendingDeletion => [
    for (final MapEntry(:key, :value) in _withdrawn.entries)
      if (value['deleted'] != true) key,
  ];

  /// PDFs (SHA-256) of withdrawn revisions: never opened again.
  Set<String> get withdrawnPdfs => {
    for (final w in _withdrawn.values)
      if (w['pdf_sha256'] case final String sha) sha,
    for (final MapEntry(:key, :value) in _pdfs.entries)
      if (isWithdrawn(value['revision_id'] as String?)) key,
  };

  /// PDFs recorded for [revisionId].
  Set<String> pdfsOf(String revisionId) => {
    for (final MapEntry(:key, :value) in _pdfs.entries)
      if (value['revision_id'] == revisionId) key,
  };

  bool knowsPdf(String sha256) => _pdfs.containsKey(sha256);

  String? bookOf(String revisionId) =>
      _withdrawn[revisionId]?['book_id'] as String? ??
      _pdfs.values
          .where((p) => p['revision_id'] == revisionId)
          .map((p) => p['book_id'] as String?)
          .firstOrNull;

  void withdraw(String bookId, String revisionId, {String? pdfSha256}) {
    _withdrawn[revisionId] = {
      'book_id': bookId,
      'pdf_sha256': ?pdfSha256,
      'at': DateTime.now().toUtc().toIso8601String(),
      'deleted': false,
    };
    _save();
  }

  void markDeleted(String revisionId) {
    final w = _withdrawn[revisionId];
    if (w == null) return;
    w['deleted'] = true;
    _save();
  }

  /// The server serves [revisionId] again (re-granted): copies may be kept once more. Only
  /// once its old files are confirmed deleted, so a copy a failed deletion left behind can
  /// never reappear; until then it stays withdrawn and deletion is retried on start.
  void restore(String revisionId) {
    if (_withdrawn[revisionId]?['deleted'] != true) return;
    _withdrawn.remove(revisionId);
    _save();
  }

  void recordPdf(String sha256, String bookId, String revisionId) {
    final now = _pdfs[sha256];
    if (now?['revision_id'] == revisionId) return;
    _pdfs[sha256] = {
      'book_id': bookId,
      'revision_id': revisionId,
      'at': DateTime.now().toUtc().toIso8601String(),
    };
    _save();
  }

  void forgetPdf(String sha256) {
    if (_pdfs.remove(sha256) != null) _save();
  }

  void restoreTrust() {
    if (!trustLost) return;
    trustLost = false;
    _save();
  }

  void _save() {
    file.parent.createSync(recursive: true);
    final part = File('${file.path}.part');
    part.writeAsStringSync(
      jsonEncode({
        'format': 1,
        'trust_lost': trustLost,
        'withdrawn': _withdrawn,
        'pdfs': _pdfs,
      }),
      flush: true,
    );
    part.renameSync(file.path);
  }
}
