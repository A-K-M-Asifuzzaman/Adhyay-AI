import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/content/content_repository.dart';
import '../../../core/content/models.dart';
import '../../../core/content/scope.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/progress/reader_marks.dart';
import '../../../core/progress/reader_position.dart';
import '../../../core/study/learning_repository.dart';
import '../../../design/aurora/aurora_v3_components.dart';
import '../../../design/aurora/aurora_v3_motion.dart';
import '../../../design/aurora/aurora_v3_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/atlas_map.dart';
import '../../../shared/widgets/catalogue_problem.dart';
import '../../../shared/widgets/next_activity.dart';
import '../../../shared/widgets/notices.dart';
import '../../../shared/widgets/section_tile.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/tab_page.dart';
import 'book_search.dart';
import 'offline_card.dart';
import 'personal_pdf.dart';

/// Premium Learn dashboard & active textbook detail:
/// prioritizes the student's current book, truthful reading position, chapter journey,
/// offline availability, personal PDFs, and official NCTB catalogue discovery.
class LearnScreen extends ConsumerWidget {
  const LearnScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final bn = Localizations.localeOf(context).languageCode == 'bn';
    final outline = ref.watch(currentOutlineProvider);
    final position = ref.watch(readerPositionProvider);
    final api = ref.watch(usesApiProvider);
    final hasLearning = ref.watch(learningRepositoryProvider) != null;
    final personalPdfs =
        ref.watch(personalPdfsProvider).asData?.value ?? const <File>[];

    return TabPage(
      title: l10n.learnTitle,
      atmospheric: false,
      maxContentWidth: 1120,
      eyebrow: Text(
        l10n.libraryCollection,
        style: v3.typography.labelLarge.copyWith(color: v3.actionText),
      ),
      children: [
        const SizedBox(height: AuroraSpace.md),
        if (api && !outline.hasValue) const OfflineLibraryNotice(),
        AsyncValueView(
          value: outline,
          onRetry: () => retryCatalogue(ref),
          error: (context, error) => AuroraLearningCard(
            variant: AuroraCardVariant.elevated,
            padding: const EdgeInsets.all(AuroraSpace.md),
            child:
                catalogueProblem(context, error) ??
                ErrorState(
                  message: describeError(l10n, error),
                  onRetry: () => retryCatalogue(ref),
                ),
          ),
          data: (o) {
            final sections = o.chapters
                .expand((chapter) => chapter.$2)
                .toList();
            final resumeIndex = sections.indexWhere(
              (s) =>
                  s.id == position?.sectionId &&
                  s.chapterId == position?.chapterId,
            );
            final resume = resumeIndex >= 0 ? sections[resumeIndex] : null;
            final next = resume ?? sections.firstOrNull;
            final activeChapter =
                o.chapters
                    .where((c) => c.$1.id == (next?.chapterId ?? ''))
                    .map((c) => c.$1)
                    .firstOrNull ??
                o.chapters.firstOrNull?.$1;
            final marks = api ? ref.watch(readerMarksProvider) : const {};
            final revision = o.book.revisionId;
            final bookmarks = revision == null
                ? const <Section>[]
                : sections
                      .where(
                        (s) => marks.containsKey(bookmarkKey(revision, s.id)),
                      )
                      .toList();

            final canAskTeacher =
                activeChapter != null && o.book.offlineSince == null;

            final identity = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BookIdentity(
                  book: o.book,
                  totalSections: sections.length,
                  currentStopIndex: resumeIndex >= 0 ? resumeIndex : null,
                ),
                if (next != null) ...[
                  const SizedBox(height: AuroraSpace.md),
                  AuroraLearningCard(
                    variant: AuroraCardVariant.elevated,
                    padding: const EdgeInsets.all(AuroraSpace.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (resume != null) ...[
                          Material(
                            type: MaterialType.transparency,
                            borderRadius: BorderRadius.circular(
                              AuroraRadius.sm,
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () {
                                AuroraHaptics.trigger(
                                  AuroraHapticKind.selection,
                                );
                                context.go(
                                  Routes.section(next.chapterId, next.id),
                                );
                              },
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    l10n.libraryReadingPosition,
                                    style: v3.typography.label.copyWith(
                                      color: v3.learningProgress.foreground,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    resume.title,
                                    style: v3.typography.title.copyWith(
                                      color: v3.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: AuroraSpace.xs),
                                  if (sections.isNotEmpty)
                                    AuroraReadingProgressBar(
                                      progress:
                                          (resumeIndex + 1) / sections.length,
                                      trailingLabel:
                                          '${localDigits(context, resumeIndex + 1)} / ${localDigits(context, sections.length)}',
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: AuroraSpace.sm),
                        ],
                        Wrap(
                          spacing: AuroraSpace.xs,
                          runSpacing: AuroraSpace.xs,
                          children: [
                            FilledButton.icon(
                              onPressed: () {
                                AuroraHaptics.trigger(
                                  AuroraHapticKind.selection,
                                );
                                context.go(
                                  Routes.section(next.chapterId, next.id),
                                );
                              },
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(
                                  AuroraV3Theme.minTouchTarget,
                                  48,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    AuroraRadius.pill,
                                  ),
                                ),
                              ),
                              icon: const Icon(
                                Icons.menu_book_rounded,
                                size: 18,
                              ),
                              label: Text(
                                resume != null
                                    ? l10n.homeContinueAction
                                    : l10n.homeStartAction,
                              ),
                            ),
                            if (canAskTeacher)
                              OutlinedButton.icon(
                                onPressed: () {
                                  AuroraHaptics.trigger(
                                    AuroraHapticKind.selection,
                                  );
                                  ref
                                      .read(askAboutProvider.notifier)
                                      .ask(
                                        scopeFor(ref, o.book, activeChapter),
                                      );
                                  context.go(Routes.teacher);
                                },
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(
                                    AuroraV3Theme.minTouchTarget,
                                    48,
                                  ),
                                  foregroundColor: v3.aiContent.foreground,
                                  side: BorderSide(color: v3.aiContent.border),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      AuroraRadius.pill,
                                    ),
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.auto_awesome_outlined,
                                  size: 18,
                                ),
                                label: Text(l10n.homeAskAction),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                if (api) ...[
                  const SizedBox(height: AuroraSpace.md),
                  AuroraLearningCard(
                    variant: AuroraCardVariant.elevated,
                    padding: const EdgeInsets.all(AuroraSpace.sm),
                    child: Wrap(
                      spacing: AuroraSpace.xs,
                      runSpacing: AuroraSpace.xs,
                      children: [
                        TextButton.icon(
                          onPressed: () => context.push(Routes.choose),
                          style: TextButton.styleFrom(
                            minimumSize: const Size(
                              AuroraV3Theme.minTouchTarget,
                              48,
                            ),
                          ),
                          icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                          label: Text(l10n.chooseChange),
                        ),
                        TextButton.icon(
                          onPressed: () => context.push(Routes.official),
                          style: TextButton.styleFrom(
                            minimumSize: const Size(
                              AuroraV3Theme.minTouchTarget,
                              48,
                            ),
                          ),
                          icon: const Icon(Icons.open_in_new_rounded, size: 18),
                          label: Text(l10n.officialLink),
                        ),
                        if (o.book.offlineSince == null && revision != null)
                          BookSearchButton(book: o.book),
                        const ImportPdfButton(),
                      ],
                    ),
                  ),
                  const SizedBox(height: AuroraSpace.md),
                  OfflineCard(book: o.book),
                  if (hasLearning) ...[
                    const SizedBox(height: AuroraSpace.md),
                    const _LearnStudyLinks(),
                  ],
                  if (bookmarks.isNotEmpty) ...[
                    const SizedBox(height: AuroraSpace.md),
                    AuroraLearningCard(
                      variant: AuroraCardVariant.elevated,
                      padding: const EdgeInsets.all(AuroraSpace.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.bookmark_rounded,
                                size: 18,
                                color: v3.warning.foreground,
                              ),
                              const SizedBox(width: AuroraSpace.xs),
                              Expanded(
                                child: Semantics(
                                  header: true,
                                  child: Text(
                                    l10n.libraryBookmarks,
                                    style: v3.typography.title.copyWith(
                                      color: v3.textPrimary,
                                    ),
                                  ),
                                ),
                              ),
                              AuroraBadge(
                                label: localDigits(context, bookmarks.length),
                                tone: v3.warning,
                              ),
                            ],
                          ),
                          const SizedBox(height: AuroraSpace.xs),
                          for (final section in bookmarks)
                            SectionTile(
                              section: section,
                              current: section.id == resume?.id,
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
                if (personalPdfs.isNotEmpty) ...[
                  const SizedBox(height: AuroraSpace.md),
                  AuroraLearningCard(
                    variant: AuroraCardVariant.elevated,
                    padding: const EdgeInsets.all(AuroraSpace.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                bn
                                    ? 'ব্যক্তিগত পিডিএফ'
                                    : 'Personal PDFs on device',
                                style: v3.typography.title.copyWith(
                                  color: v3.textPrimary,
                                ),
                              ),
                            ),
                            AuroraAvailabilityPill(
                              status: AuroraBookAccessStatus.localOnly,
                              label: l10n.importDeviceOnly,
                            ),
                          ],
                        ),
                        const SizedBox(height: AuroraSpace.xs),
                        for (final file in personalPdfs.take(3))
                          Material(
                            type: MaterialType.transparency,
                            child: ListTile(
                              contentPadding: EdgeInsets.zero,
                              minTileHeight: 48,
                              leading: Icon(
                                Icons.picture_as_pdf_outlined,
                                color: v3.actionText,
                              ),
                              title: Text(
                                file.uri.pathSegments.last
                                    .replaceAll('.pdf', '')
                                    .substring(
                                      0,
                                      file.uri.pathSegments.last
                                                  .replaceAll('.pdf', '')
                                                  .length >
                                              10
                                          ? 10
                                          : file.uri.pathSegments.last
                                                .replaceAll('.pdf', '')
                                                .length,
                                    ),
                                style: v3.typography.bodyLarge.copyWith(
                                  color: v3.textPrimary,
                                ),
                              ),
                              trailing: const Icon(Icons.chevron_right_rounded),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => LocalPdfReader(file: file),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            );

            final stops = [
              for (var i = 0; i < sections.length; i++)
                localDigits(context, i + 1),
            ];
            final contents = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (chapter, chapterSections) in o.chapters)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AuroraSpace.md),
                    child: _ChapterCard(
                      chapter: chapter,
                      sections: chapterSections,
                      resume: resume,
                    ),
                  ),
                if (stops.isNotEmpty) ...[
                  AuroraLearningCard(
                    variant: AuroraCardVariant.elevated,
                    padding: EdgeInsets.zero,
                    child: SizedBox(
                      height: 118,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(AuroraRadius.lg),
                        child: AtlasMap(
                          stops: stops,
                          current: resumeIndex >= 0 ? resumeIndex : null,
                          semanticLabel: resume != null
                              ? l10n.homeMapLabel(resume.title)
                              : l10n.homeMapLabelStart,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AuroraSpace.md),
                ],
                AuroraLearningCard(
                  variant: AuroraCardVariant.outlined,
                  padding: const EdgeInsets.all(AuroraSpace.md),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.auto_stories_outlined,
                        size: 18,
                        color: v3.textSecondary,
                      ),
                      const SizedBox(width: AuroraSpace.sm),
                      Expanded(
                        child: Text(
                          l10n.learnMoreBooks,
                          style: v3.typography.body.copyWith(
                            color: v3.textSecondary,
                          ),
                        ),
                      ),
                    ],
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
                      const SizedBox(width: AuroraSpace.xl),
                      Expanded(flex: 6, child: contents),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    identity,
                    const SizedBox(height: AuroraSpace.lg),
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

class _LearnStudyLinks extends ConsumerWidget {
  const _LearnStudyLinks();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final hasRecs =
        (ref.watch(recommendationsProvider).asData?.value ?? const [])
            .isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasRecs) ...[
          const NextActivityCard(),
          const SizedBox(height: AuroraSpace.sm),
        ],
        AuroraLearningCard(
          variant: AuroraCardVariant.elevated,
          padding: const EdgeInsets.all(AuroraSpace.sm),
          child: Wrap(
            spacing: AuroraSpace.xs,
            runSpacing: AuroraSpace.xs,
            children: [
              TextButton.icon(
                onPressed: () => context.go(Routes.practice),
                style: TextButton.styleFrom(
                  minimumSize: const Size(AuroraV3Theme.minTouchTarget, 48),
                ),
                icon: const Icon(Icons.quiz_outlined, size: 18),
                label: Text(l10n.tabPractice),
              ),
              TextButton.icon(
                onPressed: () => context.push(Routes.notes),
                style: TextButton.styleFrom(
                  minimumSize: const Size(AuroraV3Theme.minTouchTarget, 48),
                ),
                icon: const Icon(Icons.sticky_note_2_outlined, size: 18),
                label: Text(l10n.notesTitle),
              ),
              TextButton.icon(
                onPressed: () => context.push(Routes.cards),
                style: TextButton.styleFrom(
                  minimumSize: const Size(AuroraV3Theme.minTouchTarget, 48),
                ),
                icon: const Icon(Icons.style_outlined, size: 18),
                label: Text(l10n.cardsTitle),
              ),
              TextButton.icon(
                onPressed: () => context.push(Routes.plan),
                style: TextButton.styleFrom(
                  minimumSize: const Size(AuroraV3Theme.minTouchTarget, 48),
                ),
                icon: const Icon(Icons.calendar_today_outlined, size: 18),
                label: Text(l10n.planTitle),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ChapterCard extends StatelessWidget {
  const _ChapterCard({
    required this.chapter,
    required this.sections,
    required this.resume,
  });

  final Chapter chapter;
  final List<Section> sections;
  final Section? resume;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final isCurrentChapter = resume != null && resume!.chapterId == chapter.id;

    return AuroraLearningCard(
      variant: AuroraCardVariant.elevated,
      padding: EdgeInsets.zero,
      child: Container(
        decoration: BoxDecoration(
          border: isCurrentChapter
              ? Border(
                  left: BorderSide(
                    color: v3.learningProgress.accent,
                    width: 3.5,
                  ),
                )
              : null,
        ),
        padding: const EdgeInsets.all(AuroraSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(
                  child: AuroraBadge(
                    label: l10n.chapterLabel(
                      localDigits(context, chapter.order + 1),
                    ),
                    tone: isCurrentChapter
                        ? v3.learningProgress
                        : v3.verifiedEvidence,
                  ),
                ),
                const SizedBox(width: AuroraSpace.xs),
                Text(
                  localDigits(context, sections.length),
                  style: v3.typography.caption.copyWith(
                    color: v3.textSecondary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AuroraSpace.xs),
            Semantics(
              header: true,
              child: Text(
                chapter.title,
                style: v3.typography.headline.copyWith(color: v3.textPrimary),
              ),
            ),
            const SizedBox(height: AuroraSpace.sm),
            for (var i = 0; i < sections.length; i++) ...[
              if (i > 0) const SizedBox(height: AuroraSpace.xxs),
              SectionTile(
                section: sections[i],
                current:
                    sections[i].id == resume?.id &&
                    sections[i].chapterId == resume?.chapterId,
                indexLabel: localDigits(context, i + 1),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Book title, subject illustration, class/edition provenance, and demonstration badge.
class BookIdentity extends StatelessWidget {
  const BookIdentity({
    super.key,
    required this.book,
    this.totalSections,
    this.currentStopIndex,
  });

  final Book book;
  final int? totalSections;
  final int? currentStopIndex;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final gradeText = book.grades.isNotEmpty
        ? l10n.chooseClassValue(localDigits(context, book.grades.join(', ')))
        : null;

    final cover = AuroraLearningCard(
      variant: AuroraCardVariant.elevated,
      padding: const EdgeInsets.all(AuroraSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AuroraBookJacket(
            subjectKey: book.subjectId ?? book.id,
            gradeLabel: gradeText,
            height: 118,
          ),
          const SizedBox(height: AuroraSpace.md),
          Wrap(
            spacing: AuroraSpace.xs,
            runSpacing: AuroraSpace.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                book.title,
                style: v3.typography.headline.copyWith(color: v3.textPrimary),
              ),
              if (book.isDemonstration) const DemoBadge(),
            ],
          ),
          const SizedBox(height: AuroraSpace.xs),
          Wrap(
            spacing: AuroraSpace.xs,
            runSpacing: AuroraSpace.xxs,
            children: [
              AuroraBadge(
                label: l10n.bookMeta(
                  localDigits(context, book.grades.join(', ')),
                  localDigits(context, book.editionYear),
                ),
                tone: v3.verifiedEvidence,
              ),
              if (book.medium == 'bangla' || book.medium == 'english')
                AuroraBadge(
                  label: book.medium == 'bangla'
                      ? l10n.mediumBangla
                      : l10n.mediumEnglish,
                  tone: v3.simulation,
                ),
              if (book.offlineSince != null)
                AuroraAvailabilityPill(
                  status: AuroraBookAccessStatus.localOnly,
                  label: l10n.offlineTitle,
                ),
            ],
          ),
          if (!book.isDemonstration)
            if (book.revisionId case final revision?) ...[
              const SizedBox(height: AuroraSpace.xs),
              Text(
                l10n.readerRevision(book.editionId, revision),
                style: v3.typography.caption.copyWith(color: v3.textSecondary),
              ),
            ],
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        cover,
        if (book.isDemonstration) ...[
          const SizedBox(height: AuroraSpace.sm),
          DemoNotice(l10n.demoBookShort, details: demoBookDetails(l10n, book)),
        ],
      ],
    );
  }
}
