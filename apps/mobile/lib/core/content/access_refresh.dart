import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import 'cited_sources.dart';
import 'content_repository.dart';
import 'offline_library.dart';

/// The longest an open screen of online content goes without the server confirming access
/// again while the app is in the foreground. Opening a section or page, and returning to
/// the app, check at once; this bounds content left open without navigation. It is not
/// instant revocation: a revoked book can stay on an open screen for up to this long.
const accessFreshness = Duration(minutes: 5);

/// Checks access with the server again: every catalogue record is fetched anew (whatever
/// is refused disappears, with its answers), the open answer's sources are confirmed (or
/// the answer is taken off the screen: refused, or not confirmed because of a server
/// error), and downloads are reconciled. Only a server that cannot be reached at all
/// leaves things as they are, under the offline policy.
Future<void> refreshAccess(WidgetRef ref) async {
  if (!ref.read(usesApiProvider)) return; // the bundled demonstration book only
  ref.read(catalogueEpochProvider.notifier).bump();
  final repository = ref.read(contentRepositoryProvider);
  final cited = {
    for (final s in ref.read(citedSourcesProvider).values)
      if (s.cited.revisionId case final revision?) (s.cited.bookId, revision),
  };
  for (final (book, revision) in cited) {
    try {
      await repository.chapters(book, revision);
    } on ApiException catch (e) {
      if (!e.serverUnreachable) {
        ref.read(refusedRevisionsProvider.notifier).add(revision);
      }
    }
  }
  if (repository is OfflineAwareRepository) {
    try {
      await repository.reconcile();
    } on Object {
      // Nothing confirmed, nothing withdrawn: tried again on the next refresh.
    }
  }
}
