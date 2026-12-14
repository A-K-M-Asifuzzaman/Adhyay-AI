import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

export 'access_policy.dart' show accessDeadline, accessFreshness;

import 'access_policy.dart';
import 'content_repository.dart';
import 'offline_library.dart';

/// Checks access with the server again. Bumping the catalogue epoch fetches every record
/// anew (whatever is refused disappears) and makes the AI Teacher ask the server whether
/// the answer on screen may still be shown, under today's terms (TeacherController
/// .reverify). Downloads are then reconciled. Only a server that cannot be reached at all
/// leaves downloaded books readable, under the offline policy; it never keeps an answer
/// quoting an external holder's text.
///
/// Completes once the server has answered for the catalogue (or could not be reached
/// within [accessDeadline]), so the privacy cover can wait for it on resume.
Future<void> refreshAccess(WidgetRef ref) => refreshAccessWith(ref.read);

/// [refreshAccess] for any reader of providers (a widget's or a provider's `ref.read`);
/// the network status uses it when the server is reachable again.
Future<void> refreshAccessWith(
  T Function<T>(ProviderListenable<T> provider) read,
) async {
  if (!read(usesApiProvider)) return; // the bundled demonstration book only
  read(catalogueEpochProvider.notifier).bump();
  try {
    await read(activeBookProvider.future);
  } on Object {
    // Refused or unreachable: the screens show that; nothing more to wait for here.
  }
  final repository = read(contentRepositoryProvider);
  if (repository is OfflineAwareRepository) {
    try {
      await repository.reconcile();
    } on Object {
      // Nothing confirmed, nothing withdrawn: tried again on the next refresh.
    }
  }
}
