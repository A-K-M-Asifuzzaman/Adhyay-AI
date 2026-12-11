import 'dart:io';

import 'package:adhyay/core/content/offline_library.dart';
import 'package:flutter_test/flutter_test.dart';

/// Delivers a real directory snapshot after an atomic publisher has already moved
/// one of its entries. This makes the filesystem interleaving independent of timing.
class _SnapshotDirectory implements Directory {
  _SnapshotDirectory(this.delegate, this.afterSnapshot);

  final Directory delegate;
  final void Function() afterSnapshot;

  @override
  String get path => delegate.path;

  @override
  bool existsSync() => delegate.existsSync();

  @override
  Future<bool> exists() => delegate.exists();

  @override
  List<FileSystemEntity> listSync({
    bool recursive = false,
    bool followLinks = true,
  }) => delegate.listSync(recursive: recursive, followLinks: followLinks);

  @override
  Stream<FileSystemEntity> list({
    bool recursive = false,
    bool followLinks = true,
  }) async* {
    final snapshot = listSync(recursive: recursive, followLinks: followLinks);
    afterSnapshot();
    yield* Stream.fromIterable(snapshot);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final name in ['rights.json.part', 'demo@rev.older.part']) {
    test('offline inventory survives atomic publication of $name', () async {
      final root = Directory.systemTemp.createTempSync('offline-scan-');
      addTearDown(() => root.deleteSync(recursive: true));
      final publishing = File('${root.path}/$name');
      final library = OfflineLibrary(
        _SnapshotDirectory(root, () {
          publishing.renameSync('${root.path}/published-marker');
        }),
      );
      publishing.writeAsStringSync('{}');
      final stale = File('${root.path}/stale-download.part')
        ..writeAsStringSync('old temporary bytes')
        ..setLastModifiedSync(DateTime.utc(2020));

      expect(await library.entries(), isEmpty);
      expect(publishing.existsSync(), isFalse);
      expect(File('${root.path}/published-marker').existsSync(), isTrue);
      expect(
        stale.existsSync(),
        isFalse,
        reason: 'ordinary abandoned work is still removed',
      );
      expect(library.ledger.pendingDeletion, isEmpty);
    });
  }
}
