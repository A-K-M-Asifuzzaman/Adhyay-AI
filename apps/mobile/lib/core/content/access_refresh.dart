import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'content_repository.dart';
import 'offline_library.dart';

/// The longest an open screen of online content goes without the server confirming access
/// again while the app is in the foreground. Opening a section or page, and returning to
/// the app, check at once; this bounds content left open without navigation. It is not
/// instant revocation: a revoked book can stay on an open screen for up to this long.
const accessFreshness = Duration(minutes: 5);

/// Checks access with the server again. Bumping the catalogue epoch fetches every record
/// anew (whatever is refused disappears) and makes the AI Teacher ask the server whether
/// the answer on screen may still be shown, under today's terms (TeacherController
/// .reverify). Downloads are then reconciled. Only a server that cannot be reached at all
/// leaves downloaded books readable, under the offline policy; it never keeps an answer
/// quoting an external holder's text.
Future<void> refreshAccess(WidgetRef ref) async {
  if (!ref.read(usesApiProvider)) return; // the bundled demonstration book only
  ref.read(catalogueEpochProvider.notifier).bump();
  final repository = ref.read(contentRepositoryProvider);
  if (repository is OfflineAwareRepository) {
    try {
      await repository.reconcile();
    } on Object {
      // Nothing confirmed, nothing withdrawn: tried again on the next refresh.
    }
  }
}
