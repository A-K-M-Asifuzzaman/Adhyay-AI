import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/models.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/notices.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/tab_page.dart';
import '../../../shared/widgets/jamdani.dart';
import 'offline_card.dart';
import '../../../shared/widgets/section_tile.dart';
import '../../../core/progress/reader_position.dart';
import '../../../shared/widgets/catalogue_problem.dart';
import '../../../core/navigation/routes.dart';

/// The library: the active book, its identity and provenance, and every section as a stop.
class LearnScreen extends ConsumerWidget {
  const LearnScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final outline = ref.watch(bookOutlineProvider);
    final position = ref.watch(readerPositionProvider);
    return TabPage(
      title: l10n.learnTitle,
      children: [
        const SizedBox(height: Space.lg),
        AsyncValueView(
          value: outline,
          onRetry: () => retryCatalogue(ref),
          error: catalogueProblem,
          data: (o) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BookIdentity(book: o.book),
              if (ref.watch(usesApiProvider)) ...[
                const SizedBox(height: Space.lg),
                OfflineCard(book: o.book),
              ],
              if (ref.watch(usesApiProvider))
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => context.push(Routes.choose),
                    icon: const Icon(Icons.swap_horiz),
                    label: Text(l10n.chooseChange),
                  ),
                ),
              for (final (chapter, sections) in o.chapters) ...[
                const SizedBox(height: Space.xl),
                Text(
                  l10n.chapterLabel(localDigits(context, chapter.order + 1)),
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                Semantics(
                  header: true,
                  child: Text(
                    chapter.title,
                    style: Theme.of(context).textTheme.headlineSmall,
                    textScaler: headingScaler(context),
                  ),
                ),
                const SizedBox(height: Space.sm),
                for (final s in sections)
                  SectionTile(section: s, current: s.id == position?.sectionId),
              ],
              const SizedBox(height: Space.xl),
              Text(
                l10n.learnMoreBooks,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Book title, class and edition, and a visible demonstration label when it applies.
class BookIdentity extends StatelessWidget {
  const BookIdentity({super.key, required this.book});

  final Book book;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    final wide = MediaQuery.sizeOf(context).width >= 380;
    final cover = HeroPanel(
      padding: EdgeInsets.all(wide ? Space.xl : Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                book.title,
                style: text.headlineSmall!.copyWith(color: p.onHero),
                textScaler: headingScaler(context),
              ),
              if (book.isDemonstration) const DemoBadge(),
            ],
          ),
          const SizedBox(height: Space.sm),
          Text(
            l10n.bookMeta(
              localDigits(context, book.grades.join(', ')),
              localDigits(context, book.editionYear),
            ),
            style: text.bodyMedium!.copyWith(
              color: p.onHero.withValues(alpha: 0.86),
            ),
          ),
          if (!book.isDemonstration)
            if (book.revisionId case final revision?)
              Text(
                l10n.readerRevision(book.editionId, revision),
                style: text.bodySmall!.copyWith(
                  color: p.onHero.withValues(alpha: 0.86),
                ),
              ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: Space.sm),
        SizedBox(width: double.infinity, child: cover),
        if (book.isDemonstration) ...[
          const SizedBox(height: Space.lg),
          DemoNotice(l10n.demoBookShort, details: demoBookDetails(l10n, book)),
        ],
      ],
    );
  }
}
