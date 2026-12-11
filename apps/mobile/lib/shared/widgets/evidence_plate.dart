import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/palette.dart';
import '../../app/theme/theme.dart';
import '../../core/content/models.dart';
import '../../core/content/source_credit.dart';
import '../../core/navigation/routes.dart';
import '../../design/aurora/aurora_motion.dart';
import '../../design/aurora/aurora_v3_components.dart';
import '../../design/aurora/aurora_v3_motion.dart';
import '../../design/aurora/aurora_v3_tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../format.dart';
import 'source_credit.dart';

/// How a cited source may be shown. A citation that names no source kind counts as
/// demonstration only when it belongs to the answer's own demonstration book (credited
/// external text always names its kind; its credit is its own revision's).
Credit evidenceCredit(Citation c, Book? book) => creditFor(
  sourceKind: c.sourceKind,
  attribution: c.attribution,
  demonstrationBook:
      book != null && book.isDemonstration && book.id == c.bookId,
);

/// One cited textbook source: numbered badge, book & page metadata, verification state,
/// expandable passage excerpt, quick preview sheet, and direct original-page link.
class EvidencePlate extends StatelessWidget {
  const EvidencePlate({
    super.key,
    required this.number,
    required this.citation,
    this.book,
    this.onOpen,
    this.openLabel,
  });

  final int number;
  final Citation citation;

  /// The answer's book; its title is shown only when the citation belongs to it.
  final Book? book;
  final VoidCallback? onOpen;
  final String? openLabel;

  void _openPreviewSheet(
    BuildContext context, {
    required String where,
    required String page,
    required String n,
    required bool matched,
    required Credit credit,
  }) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final p = context.palette;
    final matchingBook =
        book != null &&
            book!.id == citation.bookId &&
            book!.revisionId == citation.revisionId
        ? book
        : null;
    AuroraHaptics.trigger(AuroraHapticKind.selection);
    showAuroraV3BottomSheet<void>(
      context,
      title: where.isEmpty ? l10n.sourceTitle : where,
      subtitle: matchingBook?.title,
      builder: (sheetContext) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: AuroraSpace.xs,
            runSpacing: AuroraSpace.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AuroraBadge(
                label: l10n.teacherSourceMark(n),
                icon: Icons.menu_book_rounded,
                tone: v3.verifiedEvidence,
              ),
              AuroraBadge(
                label: matched
                    ? l10n.teacherStatusMatched
                    : l10n.teacherStatusUnverified,
                icon: matched ? Icons.verified_outlined : Icons.help_outline,
                tone: matched ? v3.verifiedEvidence : v3.warning,
              ),
            ],
          ),
          if (credit == Credit.credited) ...[
            const SizedBox(height: AuroraSpace.sm),
            SourceCredit(citation.attribution!),
          ],
          const SizedBox(height: AuroraSpace.md),
          Container(
            padding: const EdgeInsets.fromLTRB(
              AuroraSpace.md,
              AuroraSpace.sm,
              AuroraSpace.md,
              AuroraSpace.sm,
            ),
            decoration: BoxDecoration(
              color: v3.surfaceSubtle,
              borderRadius: BorderRadius.circular(AuroraRadius.md),
              border: Border(
                left: BorderSide(
                  color: matched
                      ? v3.verifiedEvidence.accent
                      : v3.warning.accent,
                  width: 3,
                ),
              ),
            ),
            child: SelectableText(
              citation.quote,
              style: readingStyle(p).copyWith(fontSize: 17),
            ),
          ),
          const SizedBox(height: AuroraSpace.xs),
          Text(
            l10n.teacherEvidenceId(citation.id),
            style: v3.typography.caption,
          ),
          const SizedBox(height: AuroraSpace.lg),
          AuroraAnimatedButton(
            label: openLabel ?? l10n.teacherOpenPage(page),
            icon: Icons.description_outlined,
            style: AuroraAnimatedButtonStyle.primary,
            expand: true,
            onPressed: () {
              Navigator.of(sheetContext).pop();
              if (onOpen != null) {
                onOpen!();
              } else {
                context.push(Routes.citation(citation.id));
              }
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final currentBook = book;
    final n = localDigits(context, number);
    final printed = citation.printedPageLabel;
    final index = citation.pdfPageIndex;
    final page = localDigits(
      context,
      printed ?? (index == null ? '?' : index + 1),
    );
    final where = [
      if (printed != null) l10n.pageLabel(localDigits(context, printed)),
      if (index != null) l10n.pdfPageLabel(localDigits(context, index + 1)),
    ].join(', ');
    final matched = citation.isVerifiedExcerpt;
    final credit = evidenceCredit(citation, currentBook);
    final matchingBook =
        currentBook != null &&
            currentBook.id == citation.bookId &&
            currentBook.revisionId == citation.revisionId
        ? currentBook
        : null;

    return Container(
      padding: const EdgeInsets.all(AuroraSpace.md),
      decoration: BoxDecoration(
        color: v3.surface,
        borderRadius: BorderRadius.circular(AuroraRadius.lg),
        border: Border.all(
          color: matched ? v3.verifiedEvidence.border : v3.borderSubtle,
        ),
        boxShadow: v3.elevation.subtle,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MergeSemantics(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AuroraSpace.xs,
                    vertical: 3,
                  ),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: v3.actionPrimary,
                    borderRadius: BorderRadius.circular(AuroraRadius.xs),
                  ),
                  child: Text(
                    n,
                    semanticsLabel: l10n.teacherSourceMark(n),
                    style: v3.typography.label.copyWith(
                      color: v3.onActionPrimary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(width: AuroraSpace.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        where.isEmpty ? l10n.sourceNoPdfPage : where,
                        style: v3.typography.titleSmall.copyWith(
                          color: v3.textPrimary,
                        ),
                      ),
                      if (matchingBook != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          matchingBook.title,
                          style: v3.typography.caption.copyWith(
                            color: v3.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AuroraSpace.sm),
          if (credit == Credit.unavailable)
            Padding(
              padding: const EdgeInsets.only(bottom: AuroraSpace.xs),
              child: Text(l10n.sourceUnavailableTitle, style: text.bodyMedium),
            ),
          if (credit == Credit.credited) ...[
            SourceCredit(citation.attribution!),
            const SizedBox(height: AuroraSpace.sm),
          ],
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AuroraSpace.sm,
              vertical: AuroraSpace.xxs,
            ),
            decoration: BoxDecoration(
              color: matched ? v3.verifiedEvidence.surface : v3.surfaceSubtle,
              borderRadius: BorderRadius.circular(AuroraRadius.sm),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  matched ? Icons.verified_outlined : Icons.help_outline,
                  size: 16,
                  color: matched
                      ? v3.verifiedEvidence.foreground
                      : v3.textSecondary,
                ),
                const SizedBox(width: AuroraSpace.xs),
                Flexible(
                  child: Text(
                    matched
                        ? l10n.teacherStatusMatched
                        : l10n.teacherStatusUnverified,
                    style: v3.typography.caption.copyWith(
                      color: matched
                          ? v3.verifiedEvidence.foreground
                          : v3.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (credit != Credit.unavailable) ...[
            ExpansionTile(
              expansionAnimationStyle: AuroraMotion.feedback.style(context),
              shape: const Border(),
              collapsedShape: const Border(),
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: AuroraSpace.sm),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              title: Text(
                l10n.teacherInspectEvidence,
                style: v3.typography.labelLarge.copyWith(color: v3.actionText),
              ),
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(
                    AuroraSpace.md,
                    AuroraSpace.sm,
                    AuroraSpace.md,
                    AuroraSpace.sm,
                  ),
                  decoration: BoxDecoration(
                    color: v3.surfaceSubtle,
                    borderRadius: BorderRadius.circular(AuroraRadius.md),
                    border: Border(
                      left: BorderSide(
                        color: matched
                            ? v3.verifiedEvidence.accent
                            : v3.warning.accent,
                        width: 3,
                      ),
                    ),
                  ),
                  child: Text(
                    citation.quote,
                    style: readingStyle(p).copyWith(fontSize: 17),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AuroraSpace.xxs),
            Wrap(
              spacing: AuroraSpace.xs,
              runSpacing: AuroraSpace.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed:
                      onOpen ??
                      () => context.push(Routes.citation(citation.id)),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(
                      AuroraV3Theme.minTouchTarget,
                      AuroraV3Theme.minTouchTarget,
                    ),
                    foregroundColor: v3.actionText,
                    side: BorderSide(color: v3.borderStrong),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AuroraRadius.pill),
                    ),
                  ),
                  icon: const Icon(Icons.description_outlined, size: 18),
                  label: Text(
                    openLabel ?? l10n.teacherOpenPage(page),
                    semanticsLabel: l10n.teacherOpenPageSemantics(n, page),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _openPreviewSheet(
                    context,
                    where: where,
                    page: page,
                    n: n,
                    matched: matched,
                    credit: credit,
                  ),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(
                      AuroraV3Theme.minTouchTarget,
                      AuroraV3Theme.minTouchTarget,
                    ),
                    foregroundColor: v3.textSecondary,
                  ),
                  icon: const Icon(Icons.preview_outlined, size: 18),
                  label: Text(l10n.sourceQuoteTitle),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
