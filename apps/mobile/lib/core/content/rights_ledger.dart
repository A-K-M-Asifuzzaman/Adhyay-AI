import 'dart:convert';
import 'dart:io';

/// What this learner's device must remember about rights, across restarts. Only
/// `OfflineLibrary` changes it; everything else reads it.
///
/// - **withdrawn** revisions: the server said a downloaded or cached copy may no longer be
///   kept. Recorded *before* anything is deleted, so a deletion that fails can never make the
///   copy readable again. `deleted` is set only once every file is confirmed gone; until
///   then deletion is retried. A tombstone is lifted only when a new download is authorized
///   for offline use, never because the book may be displayed online again.
/// - **pdfs**: which book revision each PDF kept for rendering belongs to, so it can be
///   found and evicted after a restart, and orphans removed.
/// - **signed_out**: the learner signed out and their files are being deleted; nothing in
///   the folder is readable, and deletion is finished on the next start.
///
/// One small JSON file in the learner's own folder, written atomically (write, then rename)
/// and synchronously. A record that cannot be read, or that is missing next to protected
/// files, is lost trust: no downloaded copy is read offline until the server has confirmed
/// each one again.
class RightsLedger {
  RightsLedger._(
    this.file,
    this._withdrawn,
    this._pdfs, {
    required this.trustLost,
    required this.signedOut,
    this.installId,
    this.account,
  });

  /// [protectedFiles]: the folder holds downloads or cached PDFs. Without a readable record
  /// they cannot be trusted; with no files at all, a missing record is a first start.
  ///
  /// [installId] and [account] bind the record to this installation and this learner's
  /// folder. A record written under another installation (restored from a backup or
  /// transferred from another device), for another account, or before records were bound,
  /// is not trusted: its downloaded copies stay unreadable, offline too, until the server
  /// confirms each of them again. Its tombstones are kept. Null skips that check (builds
  /// without storage and tests that do not exercise it).
  factory RightsLedger.open(
    File file, {
    bool protectedFiles = false,
    String? installId,
    String? account,
  }) {
    if (!file.existsSync()) {
      final ledger = RightsLedger._(
        file,
        {},
        {},
        trustLost: protectedFiles,
        signedOut: false,
        installId: installId,
        account: account,
      );
      if (protectedFiles) ledger._save();
      return ledger;
    }
    try {
      final json = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
      if (json['format'] != 1) throw const FormatException('format');
      Map<String, Map<String, Object?>> table(String key) => {
        for (final MapEntry(:key, :value) in (json[key]! as Map).entries)
          key as String: (value as Map).cast<String, Object?>(),
      };
      final foreign =
          (installId != null && json['install_id'] != installId) ||
          (account != null && json['account'] != account);
      final ledger = RightsLedger._(
        file,
        table('withdrawn'),
        table('pdfs'),
        trustLost: json['trust_lost'] == true || foreign,
        signedOut: json['signed_out'] == true,
        installId: installId ?? json['install_id'] as String?,
        account: account ?? json['account'] as String?,
      );
      // Bound to this installation from now on, with trust lost until reconciled.
      if (foreign) ledger._save();
      return ledger;
    } on Object {
      final ledger = RightsLedger._(
        file,
        {},
        {},
        trustLost: true,
        signedOut: false,
        installId: installId,
        account: account,
      );
      ledger._save();
      return ledger;
    }
  }

  /// The installation and the learner's folder this record belongs to.
  final String? installId;
  final String? account;

  final File file;
  final Map<String, Map<String, Object?>> _withdrawn;
  final Map<String, Map<String, Object?>> _pdfs;

  /// The record could not be read: downloaded copies are unverified until reconciled.
  bool trustLost;

  /// Sign-out began and did not finish: nothing here may be read.
  bool signedOut;

  bool isWithdrawn(String? revisionId) =>
      revisionId != null && _withdrawn.containsKey(revisionId);

  bool get hasWithdrawals => _withdrawn.isNotEmpty;

  /// Withdrawn revisions whose files are not yet confirmed deleted.
  Iterable<String> get pendingDeletion => [
    for (final MapEntry(:key, :value) in _withdrawn.entries)
      if (value['deleted'] != true) key,
  ];

  bool isPending(String revisionId) =>
      _withdrawn[revisionId] != null &&
      _withdrawn[revisionId]!['deleted'] != true;

  /// PDFs (SHA-256) of withdrawn revisions: never opened from a download again.
  Set<String> get withdrawnPdfs => _pdfsWhere((_) => true);

  /// PDFs of withdrawn revisions whose deletion is not confirmed: not opened at all.
  Set<String> get pendingPdfs => _pdfsWhere(isPending);

  Set<String> _pdfsWhere(bool Function(String revision) test) => {
    for (final MapEntry(:key, :value) in _withdrawn.entries)
      if (test(key)) ..._namedBy(value),
    for (final MapEntry(:key, :value) in _pdfs.entries)
      if (value['revision_id'] case final String revision
          when isWithdrawn(revision) && test(revision))
        key,
  };

  /// PDFs recorded for [revisionId].
  Set<String> pdfsOf(String revisionId) => {
    for (final MapEntry(:key, :value) in _pdfs.entries)
      if (value['revision_id'] == revisionId) key,
    ...?switch (_withdrawn[revisionId]) {
      final w? => _namedBy(w),
      null => null,
    },
  };

  static Set<String> _namedBy(Map<String, Object?> withdrawn) => {
    if (withdrawn['pdf_sha256'] case final String sha) sha,
    for (final sha in (withdrawn['pdfs'] as List?) ?? const []) sha as String,
  };

  /// Remembers, with [revisionId]'s tombstone, every PDF found to belong to it.
  void notePdfs(String revisionId, Iterable<String> shas) {
    final w = _withdrawn[revisionId];
    if (w == null) return;
    final known = _namedBy(w);
    final more = shas.where((s) => !known.contains(s)).toList();
    if (more.isEmpty) return;
    w['pdfs'] = [...((w['pdfs'] as List?) ?? const []), ...more];
    _save();
  }

  bool knowsPdf(String sha256) => _pdfs.containsKey(sha256);

  /// Records [revisionId] as withdrawn, deletion pending. Repeating it for a revision
  /// already withdrawn keeps what is known and makes deletion pending again.
  void withdraw(String revisionId, {String? bookId, String? pdfSha256}) {
    final before = _withdrawn[revisionId];
    _withdrawn[revisionId] = {
      'book_id': ?(bookId ?? before?['book_id']),
      'pdf_sha256': ?(pdfSha256 ?? before?['pdf_sha256']),
      'pdfs': ?before?['pdfs'],
      'at': before?['at'] ?? DateTime.now().toUtc().toIso8601String(),
      'deleted': false,
    };
    _save();
  }

  /// Called only once every file of [revisionId] has been confirmed gone.
  void markDeleted(String revisionId) {
    final w = _withdrawn[revisionId];
    if (w == null || w['deleted'] == true) return;
    w['deleted'] = true;
    _save();
  }

  /// A new download of [revisionId] has just been authorized for offline use by the server.
  /// Lifts the tombstone only once its old files are confirmed deleted; returns whether the
  /// revision may now be kept.
  bool restoreForDownload(String revisionId) {
    final w = _withdrawn[revisionId];
    if (w == null) return true;
    if (w['deleted'] != true) return false;
    _withdrawn.remove(revisionId);
    _save();
    return true;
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

  /// Written before the first protected file is published, so that a record missing next
  /// to protected files can only mean it was lost.
  void ensureSaved() {
    if (!file.existsSync()) _save();
  }

  /// First step of sign-out: from now on nothing in this folder is readable.
  void beginSignOut() {
    signedOut = true;
    _save();
  }

  /// The folder was emptied after an unfinished sign-out: a fresh record for the learner
  /// who signed in again.
  void reset() {
    _withdrawn.clear();
    _pdfs.clear();
    trustLost = false;
    signedOut = false;
    _save();
  }

  void _save() {
    file.parent.createSync(recursive: true);
    final part = File('${file.path}.part');
    part.writeAsStringSync(
      jsonEncode({
        'format': 1,
        'install_id': ?installId,
        'account': ?account,
        'trust_lost': trustLost,
        'signed_out': signedOut,
        'withdrawn': _withdrawn,
        'pdfs': _pdfs,
      }),
      flush: true,
    );
    part.renameSync(file.path);
  }
}
