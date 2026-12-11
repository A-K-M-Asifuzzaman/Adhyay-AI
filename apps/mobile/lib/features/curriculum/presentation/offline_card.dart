import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/models.dart';
import '../../../core/content/offline_library.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/adhyay_card.dart';
import '../../../shared/widgets/states.dart';

/// Download, progress, status and removal of the active book's offline copy.
class OfflineCard extends ConsumerWidget {
  const OfflineCard({super.key, required this.book});

  final Book book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(offlineLibraryProvider);
    if (library == null) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final revision = book.revisionId;
    final listing = ref.watch(offlineEntriesProvider).withoutRetainedData;
    final entries = listing.asData?.value ?? const <OfflineEntry>[];
    final downloads = ref.read(offlineDownloadsProvider.notifier);
    final progress = revision == null
        ? null
        : ref.watch(offlineDownloadsProvider)[OfflineLibrary.key(
            book.id,
            revision,
          )];
    final mine = [
      for (final e in entries)
        if (e.bookId == book.id && e.revisionId == revision) e,
    ].firstOrNull;
    final older = [
      for (final e in entries)
        if (e.bookId == book.id && e.revisionId != revision) e,
    ];
    String date(DateTime d) =>
        MaterialLocalizations.of(context).formatMediumDate(d.toLocal());
    Widget body(String message, {Color? color}) =>
        Text(message, style: text.bodyMedium!.copyWith(color: color));
    final children = <Widget>[
      Semantics(
        header: true,
        child: Text(l10n.offlineTitle, style: text.titleMedium),
      ),
      const SizedBox(height: Space.sm),
    ];
    if (book.offlineSince case final since?) {
      children.add(
        Semantics(
          liveRegion: true,
          child: body(l10n.offlineReading(date(since))),
        ),
      );
    } else if (library.ledger.trustLost) {
      children.add(body(l10n.offlineRevalidate));
    } else if (revision != null && library.ledger.isPending(revision)) {
      children.add(
        body(l10n.offlineWithdrawalPending, color: context.palette.danger),
      );
    } else if (!canKeepOffline(book)) {
      children.add(body(l10n.offlineRightsRestricted));
    } else if (progress != null && progress.error == null) {
      final fraction = progress.fraction;
      children.addAll([
        LinearProgressIndicator(
          value: fraction,
          semanticsLabel: l10n.offlineTitle,
          semanticsValue: fraction == null
              ? null
              : '${(fraction * 100).round()}%',
        ),
        const SizedBox(height: Space.sm),
        Semantics(
          liveRegion: true,
          child: body(
            progress.total == 0
                ? l10n.offlinePreparing
                : l10n.offlineDownloading(
                    localDigits(context, progress.done),
                    localDigits(context, progress.total),
                  ),
          ),
        ),
      ]);
    } else if (listing.isLoading) {
      children.add(Semantics(liveRegion: true, child: body(l10n.loading)));
    } else if (listing.hasError) {
      children.add(
        ErrorState(
          message: describeError(l10n, listing.error!),
          onRetry: () => ref.invalidate(offlineEntriesProvider),
        ),
      );
    } else if (mine?.offline case final offline?) {
      children.addAll([
        if (revision != null && library.ledger.isWithdrawn(revision))
          body(l10n.offlineAccessWithdrawn),
        body(l10n.offlineDownloaded(date(offline.downloadedAt))),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () => downloads.remove(book.id, revision!),
            icon: const Icon(Icons.delete_outline),
            label: Text(l10n.offlineRemove),
          ),
        ),
      ]);
    } else {
      final damaged = mine != null;
      children.addAll([
        if (progress?.error case final error?)
          Semantics(
            liveRegion: true,
            child: body(
              describeError(l10n, error),
              color: context.palette.danger,
            ),
          )
        else if (revision == null || !library.ledger.isWithdrawn(revision))
          body(damaged ? l10n.offlineDamaged : l10n.offlineExplain),
        const SizedBox(height: Space.sm),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.tonalIcon(
            onPressed: () => downloads.download(book),
            icon: const Icon(Icons.download),
            label: Text(
              older.isNotEmpty
                  ? l10n.offlineUpdateAction
                  : damaged || progress?.error != null
                  ? l10n.offlineDownloadAgain
                  : l10n.offlineDownload,
            ),
          ),
        ),
      ]);
    }
    // An older revision is kept until removed, but never shown in place of this one.
    if (book.offlineSince == null && older.isNotEmpty) {
      children.addAll([
        const SizedBox(height: Space.md),
        body(l10n.offlineUpdate),
        for (final e in older)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: () => downloads.remove(e.bookId, e.revisionId),
              child: Text(l10n.offlineRemoveOld),
            ),
          ),
      ]);
    }
    return AdhyayCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

/// Generic ledger information only. Never names a stored or previously selected book
/// when the current catalogue authorization has failed or is still being checked.
class OfflineLibraryNotice extends ConsumerWidget {
  const OfflineLibraryNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(offlineLibraryProvider);
    ref.watch(offlineEntriesProvider);
    if (library == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final ledger = library.ledger;
    final message = ledger.pendingDeletion.isNotEmpty
        ? l10n.offlineWithdrawalPending
        : ledger.trustLost
        ? l10n.offlineRevalidate
        : ledger.hasWithdrawals
        ? l10n.offlineAccessWithdrawn
        : null;
    return message == null
        ? const SizedBox.shrink()
        : AdhyayCard(child: Semantics(liveRegion: true, child: Text(message)));
  }
}
