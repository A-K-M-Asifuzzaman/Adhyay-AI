import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/models.dart';
import '../../../design/aurora/aurora_glass.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/notices.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/tab_page.dart';
import '../../../shared/widgets/adhyay_card.dart';
import 'offline_card.dart';
import 'book_search.dart';
import '../../../core/progress/reader_marks.dart';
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
    final outline = ref.watch(currentOutlineProvider);
    final position = ref.watch(readerPositionProvider);
    final api = ref.watch(usesApiProvider);
    return TabPage(
      title: l10n.learnTitle,
      atmospheric: true,
      maxContentWidth: 1100,
      eyebrow: Text(
        l10n.libraryCollection,
        style: Theme.of(context).textTheme.labelLarge,
      ),
      children: [
        const SizedBox(height: Space.lg),
        if (api && !outline.hasValue) const OfflineLibraryNotice(),
        AsyncValueView(
          value: outline,
          onRetry: () => retryCatalogue(ref),
          error: (context, error) => AdhyayCard(
            child:
                catalogueProblem(context, error) ??
                ErrorState(
                  message: describeError(l10n, error),
                  onRetry: () => retryCatalogue(ref),
                ),
          ),
          data: (o) {
            final sections = o.chapters.expand((chapter) => chapter.$2);
            final resume = sections
                .where(
                  (s) =>
                      s.id == position?.sectionId &&
                      s.chapterId == position?.chapterId,
                )
                .firstOrNull;
            final next = resume ?? sections.firstOrNull;
            final marks = api ? ref.watch(readerMarksProvider) : const {};
            final revision = o.book.revisionId;
            final bookmarks = revision == null
                ? const <Section>[]
                : sections
                      .where(
                        (s) => marks.containsKey(bookmarkKey(revision, s.id)),
                      )
                      .toList();
            final identity = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BookIdentity(book: o.book),
                if (next != null) ...[
                  const SizedBox(height: Space.lg),
                  if (resume != null)
                    Text(
                      l10n.libraryReadingPosition,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  FilledButton.icon(
                    onPressed: () =>
                        context.go(Routes.section(next.chapterId, next.id)),
                    icon: const Icon(Icons.bookmark_outline),
                    label: Text(
                      resume != null
                          ? l10n.homeContinueAction
                          : l10n.homeStartAction,
                    ),
                  ),
                ],
                if (api) ...[
                  const SizedBox(height: Space.lg),
                  OfflineCard(book: o.book),
                  if (o.book.offlineSince == null && revision != null)
                    BookSearchButton(book: o.book),
                  if (bookmarks.isNotEmpty) ...[
                    Text(
                      l10n.libraryBookmarks,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    for (final section in bookmarks)
                      SectionTile(
                        section: section,
                        current: section.id == resume?.id,
                      ),
                  ],
                ],
                if (api)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: () => context.push(Routes.choose),
                      icon: const Icon(Icons.swap_horiz),
                      label: Text(l10n.chooseChange),
                    ),
                  ),
                if (api)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: () => context.push(Routes.official),
                      icon: const Icon(Icons.open_in_new),
                      label: Text(l10n.officialLink),
                    ),
                  ),
              ],
            );
            final contents = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (chapter, sections) in o.chapters)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Space.md),
                    child: AdhyayCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.chapterLabel(
                              localDigits(context, chapter.order + 1),
                            ),
                            style: Theme.of(context).textTheme.labelMedium,
                          ),
                          Semantics(
                            header: true,
                            child: Text(
                              chapter.title,
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                          ),
                          const SizedBox(height: Space.sm),
                          for (final section in sections)
                            SectionTile(
                              section: section,
                              current:
                                  section.id == resume?.id &&
                                  section.chapterId == resume?.chapterId,
                            ),
                        ],
                      ),
                    ),
                  ),
                AdhyayCard(
                  child: Text(
                    l10n.learnMoreBooks,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ],
            );
            return LayoutBuilder(
              builder: (context, box) {
                if (box.maxWidth >= 610 &&
                    MediaQuery.textScalerOf(context).scale(16) <= 22) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 5, child: identity),
                      const SizedBox(width: Space.xl),
                      Expanded(flex: 6, child: contents),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    identity,
                    const SizedBox(height: Space.xl),
                    contents,
                  ],
                );
              },
            );
          },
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
    final cover = AuroraGlassPanel(
      level: AuroraSurface.primary,
      frosted: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _BookCover(book: book),
          const SizedBox(height: Space.lg),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(book.title, style: text.headlineSmall),
              if (book.isDemonstration) const DemoBadge(),
            ],
          ),
          const SizedBox(height: Space.sm),
          Text(
            l10n.bookMeta(
              localDigits(context, book.grades.join(', ')),
              localDigits(context, book.editionYear),
            ),
            style: text.bodyMedium,
          ),
          if (book.medium == 'bangla' || book.medium == 'english')
            Text(
              book.medium == 'bangla' ? l10n.mediumBangla : l10n.mediumEnglish,
              style: text.bodyMedium,
            ),
          if (!book.isDemonstration)
            if (book.revisionId case final revision?)
              Text(
                l10n.readerRevision(book.editionId, revision),
                style: text.bodySmall,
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

/// A decorative, procedural jacket. Never a substitute for an official cover.
class _BookCover extends StatelessWidget {
  const _BookCover({required this.book});
  final Book book;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final category = book.subjectId ?? book.id;
    final pigment =
        palette.regions[category.codeUnits.fold(0, (sum, unit) => sum + unit) %
            palette.regions.length];
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox(
          height: 112,
          width: double.infinity,
          child: CustomPaint(
            painter: _JacketPainter(palette.hero, pigment, palette.onHero),
          ),
        ),
      ),
    );
  }
}

class _JacketPainter extends CustomPainter {
  const _JacketPainter(this.ground, this.pigment, this.rule);
  final Color ground, pigment, rule;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final jacket = RRect.fromRectAndRadius(bounds, const Radius.circular(14));
    canvas.clipRRect(jacket);
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          colors: [
            ground,
            Color.alphaBlend(pigment.withValues(alpha: .45), ground),
          ],
        ).createShader(bounds),
    );
    final line = Paint()
      ..color = rule.withValues(alpha: .32)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var ring = 0; ring < 9; ring++) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(size.width * .76, size.height * .76),
          width: 24 + ring * 21,
          height: 14 + ring * 16,
        ),
        line,
      );
    }
    canvas.drawLine(const Offset(15, 0), Offset(15, size.height), line);
    canvas.drawLine(const Offset(20, 0), Offset(20, size.height), line);
  }

  @override
  bool shouldRepaint(_JacketPainter oldDelegate) =>
      ground != oldDelegate.ground ||
      pigment != oldDelegate.pigment ||
      rule != oldDelegate.rule;
}
