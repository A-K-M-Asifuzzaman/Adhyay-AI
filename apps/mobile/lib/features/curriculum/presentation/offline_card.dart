import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/content/content_repository.dart';
import '../../../core/content/models.dart';
import '../../../core/content/offline_library.dart';
import '../../../design/aurora/aurora_v3_components.dart';
import '../../../design/aurora/aurora_v3_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/states.dart';

/// Download, progress, status, and removal of the active book's offline copy.
/// Preserves every rights, withdrawal, and revalidation contract verbatim.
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
    final v3 = AuroraV3Theme.of(context);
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
    Widget body(String message, {Color? color}) => Text(
      message,
      style: v3.typography.body.copyWith(color: color ?? v3.textSecondary),
    );

    final bool isReadingOffline = book.offlineSince != null;
    final bool isDownloaded = mine?.offline != null;
    final bool isWarning =
        library.ledger.trustLost ||
        (revision != null && library.ledger.isPending(revision)) ||
        progress?.error != null;

    final AuroraSemanticTone headerTone = isReadingOffline || isDownloaded
        ? v3.verifiedEvidence
        : isWarning
        ? v3.mistake
        : v3.learningProgress;

    final IconData headerIcon = isReadingOffline || isDownloaded
        ? Icons.offline_pin_outlined
        : isWarning
        ? Icons.warning_amber_rounded
        : Icons.download_for_offline_outlined;

    final children = <Widget>[
      Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: headerTone.surface,
              borderRadius: BorderRadius.circular(AuroraRadius.sm),
              border: Border.all(color: headerTone.border),
            ),
            child: Icon(headerIcon, size: 18, color: headerTone.foreground),
          ),
          const SizedBox(width: AuroraSpace.sm),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                l10n.offlineTitle,
                style: v3.typography.title.copyWith(color: v3.textPrimary),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: AuroraSpace.sm),
    ];

    if (book.offlineSince case final since?) {
      children.add(
        Semantics(
          liveRegion: true,
          child: body(
            l10n.offlineReading(date(since)),
            color: v3.verifiedEvidence.foreground,
          ),
        ),
      );
    } else if (library.ledger.trustLost) {
      children.add(body(l10n.offlineRevalidate, color: v3.warning.foreground));
    } else if (revision != null && library.ledger.isPending(revision)) {
      children.add(
        body(l10n.offlineWithdrawalPending, color: v3.mistake.foreground),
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
        const SizedBox(height: AuroraSpace.xs),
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
          body(l10n.offlineAccessWithdrawn, color: v3.warning.foreground),
        body(
          l10n.offlineDownloaded(date(offline.downloadedAt)),
          color: v3.verifiedEvidence.foreground,
        ),
        const SizedBox(height: AuroraSpace.xs),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () => downloads.remove(book.id, revision!),
            style: TextButton.styleFrom(
              minimumSize: const Size(AuroraV3Theme.minTouchTarget, 48),
              foregroundColor: v3.mistake.foreground,
            ),
            icon: const Icon(Icons.delete_outline, size: 18),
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
              color: v3.mistake.foreground,
            ),
          )
        else if (revision == null || !library.ledger.isWithdrawn(revision))
          body(damaged ? l10n.offlineDamaged : l10n.offlineExplain),
        const SizedBox(height: AuroraSpace.sm),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.tonalIcon(
            onPressed: () => downloads.download(book),
            style: FilledButton.styleFrom(
              minimumSize: const Size(AuroraV3Theme.minTouchTarget, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AuroraRadius.pill),
              ),
            ),
            icon: const Icon(Icons.download_rounded, size: 18),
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
        const SizedBox(height: AuroraSpace.sm),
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
    return AuroraLearningCard(
      variant: isReadingOffline
          ? AuroraCardVariant.tinted
          : AuroraCardVariant.elevated,
      tone: isReadingOffline ? v3.verifiedEvidence : null,
      padding: const EdgeInsets.all(AuroraSpace.md),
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
    final v3 = AuroraV3Theme.of(context);
    final ledger = library.ledger;
    final message = ledger.pendingDeletion.isNotEmpty
        ? l10n.offlineWithdrawalPending
        : ledger.trustLost
        ? l10n.offlineRevalidate
        : ledger.hasWithdrawals
        ? l10n.offlineAccessWithdrawn
        : null;
    if (message == null) return const SizedBox.shrink();
    return AuroraLearningCard(
      variant: AuroraCardVariant.tinted,
      tone: v3.warning,
      padding: const EdgeInsets.all(AuroraSpace.md),
      child: Semantics(
        liveRegion: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded, color: v3.warning.foreground),
            const SizedBox(width: AuroraSpace.sm),
            Expanded(
              child: Text(
                message,
                style: v3.typography.body.copyWith(
                  color: v3.warning.foreground,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
