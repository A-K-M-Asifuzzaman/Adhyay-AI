import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/palette.dart';
import '../../app/theme/theme.dart';
import '../../core/content/models.dart';
import '../../core/content/source_credit.dart';
import '../../core/navigation/routes.dart';
import '../../design/aurora/aurora_motion.dart';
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

/// One source: where it is, what it says, whether it was matched, and the way to open it.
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final book = this.book;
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
    final credit = evidenceCredit(citation, book);
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MergeSemantics(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Space.sm,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: p.signal,
                    borderRadius: BorderRadius.circular(Radii.control),
                  ),
                  child: Text(
                    n,
                    semanticsLabel: l10n.teacherSourceMark(n),
                    style: text.labelLarge!.copyWith(color: p.onSignal),
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        where.isEmpty ? l10n.sourceNoPdfPage : where,
                        style: text.titleSmall,
                      ),
                      if (book != null &&
                          book.id == citation.bookId &&
                          book.revisionId == citation.revisionId)
                        Text(book.title, style: text.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.sm),
          if (credit == Credit.unavailable)
            Text(l10n.sourceUnavailableTitle, style: text.bodyMedium),
          const SizedBox(height: Space.sm),
          if (credit == Credit.credited) ...[
            SourceCredit(citation.attribution!),
            const SizedBox(height: Space.sm),
          ],
          Row(
            children: [
              Icon(
                matched ? Icons.verified_outlined : Icons.help_outline,
                size: 18,
                color: matched ? p.success : p.textSecondary,
              ),
              const SizedBox(width: Space.xs),
              Expanded(
                child: Text(
                  matched
                      ? l10n.teacherStatusMatched
                      : l10n.teacherStatusUnverified,
                  style: text.bodySmall!.copyWith(
                    color: matched ? p.success : p.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          if (credit != Credit.unavailable) ...[
            ExpansionTile(
              expansionAnimationStyle: auroraReducedMotion(context)
                  ? AnimationStyle.noAnimation
                  : null,
              shape: const Border(),
              collapsedShape: const Border(),
              tilePadding: EdgeInsets.zero,
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              title: Text(l10n.teacherInspectEvidence, style: text.labelLarge),
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.sm),
                  child: Text(
                    citation.quote,
                    style: readingStyle(p).copyWith(fontSize: 17),
                  ),
                ),
              ],
            ),
            OutlinedButton.icon(
              onPressed:
                  onOpen ?? () => context.push(Routes.citation(citation.id)),
              icon: const Icon(Icons.description_outlined),
              label: Text(
                openLabel ?? l10n.teacherOpenPage(page),
                semanticsLabel: l10n.teacherOpenPageSemantics(n, page),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
