import 'dart:io';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A random identifier for this installation of the app, kept where device backups never
/// reach: Android's no-backup directory, or on iOS a folder excluded from backup. A rights
/// record carries the identifier it was written under; a record that comes back from a
/// backup, a device transfer or another installation carries a different one (or none) and
/// is not trusted (see `RightsLedger.open`).
///
/// It is not a secret and proves nothing on its own: it only tells a record written here
/// from one restored from elsewhere. When it cannot be stored, a new one is used for this
/// run, so every downloaded copy is confirmed with the server again: failing closed.
String installIdentity(Directory dir) {
  final file = File('${dir.path}/install-id');
  try {
    if (file.existsSync()) {
      final stored = file.readAsStringSync().trim();
      if (_valid.hasMatch(stored)) return stored;
    }
  } on FileSystemException {
    // Unreadable: a new identifier below.
  }
  final random = Random.secure();
  final id = [
    for (var i = 0; i < 16; i++)
      random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
  try {
    dir.createSync(recursive: true);
    file.writeAsStringSync(id, flush: true);
  } on FileSystemException {
    // Not kept: this run's identifier differs from the next, which only costs a
    // re-confirmation with the server.
  }
  return id;
}

final _valid = RegExp(r'^[a-f0-9]{32}$');

/// Where [installIdentity] is kept, given the application support directory. Android's
/// `getNoBackupFilesDir()` is `<data dir>/no_backup`, and application support is
/// `<data dir>/files`; on iOS the folder is excluded from backup at start.
Directory installIdentityDirectory(
  Directory applicationSupport, {
  required bool android,
}) => android
    ? Directory('${applicationSupport.parent.path}/no_backup/adhyay')
    : Directory('${applicationSupport.path}/install');

/// This installation's identifier, set in `main`. Null only where no downloads are kept
/// (tests and builds without storage).
final installIdProvider = Provider<String?>((ref) => null);
