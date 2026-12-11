import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/theme.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/progress/reader_position.dart';
import '../../../design/aurora/aurora_motion.dart';
import '../../../design/aurora/aurora_v3_components.dart';
import '../../../design/aurora/aurora_v3_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/states.dart';
import '../data/practice_repository.dart';
import 'practice_screen.dart';

/// What the server recorded for this learner: reading, practice scores and the chapters
/// their latest practice suggests revising. Evidence counts only, never a mastery claim.
class ProgressScreen extends ConsumerWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return PracticePage(
      title: l10n.practiceProgressLink,
      children: [
        ArenaIntro(
          title: l10n.progressWorkspace,
          description: l10n.progressBasis,
          icon: Icons.insights_outlined,
          badge: l10n.progressOverview,
        ),
        const SizedBox(height: AuroraSpace.lg),
        AsyncValueView(
          value: ref.watch(progressProvider).withoutRetainedData,
          onRetry: () => ref.invalidate(progressProvider),
          data: (report) => report == null || report.isEmpty
              ? AuroraV3EmptyState(
                  icon: Icons.insights_outlined,
                  title: l10n.progressEmptyTitle,
                  message: l10n.progressEmptyBody,
                )
              : _Report(report: report),
        ),
      ],
    );
  }
}

class _Report extends ConsumerWidget {
  const _Report({required this.report});

  final ProgressReport report;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final outline = ref.watch(currentOutlineProvider).asData?.value;
    final position = ref.watch(readerPositionProvider);

    String? firstSection(ReadingEvent event) {
      if (outline == null ||
          outline.book.id != event.bookId ||
          outline.book.revisionId != event.revisionId) {
        return null;
      }
      final sections = outline.chapters
          .where((c) => c.$1.id == event.chapterId)
          .firstOrNull
          ?.$2;
      if (position?.chapterId == event.chapterId &&
          sections?.any((section) => section.id == position?.sectionId) ==
              true) {
        return position?.sectionId;
      }
      return sections?.firstOrNull?.id;
    }

    bool inBook(WeakChapter topic, Suggestion suggestion) =>
        outline?.book.id == topic.bookId &&
        outline?.book.revisionId == topic.revisionId &&
        (outline?.chapters.any(
              (chapter) =>
                  chapter.$1.id == topic.chapterId &&
                  chapter.$2.any(
                    (section) => section.id == suggestion.sectionId,
                  ),
            ) ??
            false);

    Widget heading(String label) => Padding(
      padding: const EdgeInsets.only(
        top: AuroraSpace.xl,
        bottom: AuroraSpace.sm,
      ),
      child: Semantics(
        header: true,
        child: Text(label, style: v3.typography.titleLarge),
      ),
    );

    final continueReading = report.continueReading;
    final topics = report.weak
        .where(
          (topic) =>
              topic.total > 0 &&
              topic.correct >= 0 &&
              topic.correct <= topic.total,
        )
        .toList();

    final summaryCards = LayoutBuilder(
      builder: (context, constraints) {
        final single = constraints.maxWidth < 360 || auroraLargeText(context);
        final tiles = [
          AuroraMetricTile(
            label: l10n.progressCompletedCount,
            value: localDigits(context, report.completed.length),
            icon: Icons.check_circle_outline_rounded,
            tone: v3.correct,
          ),
          AuroraMetricTile(
            label: l10n.progressAttemptCount,
            value: localDigits(context, report.recent.length),
            icon: Icons.assignment_turned_in_outlined,
            tone: v3.learningProgress,
          ),
        ];
        if (single) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              tiles[0],
              const SizedBox(height: AuroraSpace.sm),
              tiles[1],
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: tiles[0]),
            const SizedBox(width: AuroraSpace.sm),
            Expanded(child: tiles[1]),
          ],
        );
      },
    );

    final evidence = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l10n.progressOverview, style: v3.typography.titleLarge),
        ),
        const SizedBox(height: AuroraSpace.sm),
        summaryCards,
        if (continueReading != null) ...[
          heading(l10n.progressContinue),
          Builder(
            builder: (context) {
              final sectionId = firstSection(continueReading);
              return AuroraLearningCard(
                variant: AuroraCardVariant.tinted,
                tone: v3.verifiedEvidence,
                padding: const EdgeInsets.all(AuroraSpace.md),
                onTap: sectionId == null
                    ? null
                    : () => context.push(
                        Routes.section(continueReading.chapterId, sectionId),
                      ),
                semanticLabel: continueReading.chapterTitle,
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: v3.surface,
                        borderRadius: BorderRadius.circular(AuroraRadius.sm),
                        border: Border.all(color: v3.verifiedEvidence.border),
                      ),
                      child: Icon(
                        Icons.menu_book_rounded,
                        color: v3.verifiedEvidence.foreground,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: AuroraSpace.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            continueReading.chapterTitle,
                            style: v3.typography.titleSmall,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            practiceDate(context, continueReading.at),
                            style: v3.typography.caption,
                          ),
                        ],
                      ),
                    ),
                    if (sectionId != null)
                      Icon(
                        Icons.chevron_right_rounded,
                        color: v3.verifiedEvidence.foreground,
                      ),
                  ],
                ),
              );
            },
          ),
        ],
        heading(l10n.progressRecent),
        if (report.recent.isEmpty)
          AuroraV3EmptyState(
            icon: Icons.history_rounded,
            title: l10n.progressEvidenceTitle,
            message: l10n.progressNoEvidence,
          )
        else
          for (final (i, attempt) in report.recent.indexed) ...[
            if (i > 0) const SizedBox(height: AuroraSpace.xs),
            AttemptTile(attempt: attempt),
          ],
        if (report.completed.isNotEmpty) ...[
          heading(l10n.progressCompleted),
          for (final (i, chapter) in report.completed.indexed) ...[
            if (i > 0) const SizedBox(height: AuroraSpace.xs),
            AuroraLearningCard(
              variant: AuroraCardVariant.outlined,
              padding: const EdgeInsets.all(AuroraSpace.md),
              radius: AuroraRadius.md,
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle_rounded,
                    color: v3.correct.foreground,
                    size: 20,
                  ),
                  const SizedBox(width: AuroraSpace.sm),
                  Expanded(
                    child: Text(
                      chapter.chapterTitle,
                      style: v3.typography.titleSmall,
                    ),
                  ),
                  const SizedBox(width: AuroraSpace.xs),
                  Text(
                    practiceDate(context, chapter.at),
                    style: v3.typography.caption,
                  ),
                ],
              ),
            ),
          ],
        ],
      ],
    );

    final revise = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l10n.progressRevise, style: v3.typography.titleLarge),
        ),
        const SizedBox(height: AuroraSpace.sm),
        if (topics.isEmpty)
          AuroraV3EmptyState(
            icon: Icons.check_circle_outline_rounded,
            title: l10n.progressRevise,
            message: l10n.progressNoRevision,
          )
        else
          for (final (i, topic) in topics.indexed) ...[
            if (i > 0) const SizedBox(height: AuroraSpace.sm),
            Builder(
              builder: (context) {
                final fraction = topic.correct / topic.total;
                final matching = [
                  for (final s in report.suggestions)
                    if (s.chapterId == topic.chapterId && inBook(topic, s)) s,
                ];
                return AuroraLearningCard(
                  variant: AuroraCardVariant.elevated,
                  padding: const EdgeInsets.all(AuroraSpace.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AuroraHorizontalBarMetric(
                        label: topic.title,
                        valueLabel:
                            '${localDigits(context, topic.correct)} / ${localDigits(context, topic.total)}',
                        fraction: fraction,
                        tone: fraction >= 0.6
                            ? v3.learningProgress
                            : v3.warning,
                        detail: l10n.progressWeak(
                          localDigits(context, topic.correct),
                          localDigits(context, topic.total),
                        ),
                      ),
                      if (topic.total < 3) ...[
                        const SizedBox(height: AuroraSpace.xs),
                        AuroraBadge(
                          label: l10n.progressLimitedEvidence,
                          icon: Icons.info_outline_rounded,
                          tone: v3.warning,
                        ),
                      ],
                      if (matching.isNotEmpty) ...[
                        const SizedBox(height: AuroraSpace.md),
                        Wrap(
                          spacing: AuroraSpace.xs,
                          runSpacing: AuroraSpace.xs,
                          children: [
                            for (final s in matching)
                              ActionChip(
                                avatar: Icon(
                                  Icons.menu_book_outlined,
                                  size: 16,
                                  color: v3.verifiedEvidence.foreground,
                                ),
                                label: Text(
                                  l10n.progressSuggestion(
                                    s.sectionTitle,
                                    localDigits(context, s.missed),
                                  ),
                                ),
                                onPressed: () => context.push(
                                  Routes.section(s.chapterId, s.sectionId),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ],
        if (report.history.isNotEmpty) ...[
          heading(l10n.progressHistory),
          for (final (i, event) in report.history.indexed) ...[
            if (i > 0) const SizedBox(height: AuroraSpace.xs),
            Builder(
              builder: (context) {
                final sectionId = firstSection(event);
                final completed = event.kind == 'chapter_completed';
                return AuroraLearningCard(
                  variant: AuroraCardVariant.outlined,
                  padding: const EdgeInsets.all(AuroraSpace.md),
                  radius: AuroraRadius.md,
                  onTap: sectionId == null
                      ? null
                      : () => context.push(
                          Routes.section(event.chapterId, sectionId),
                        ),
                  child: Row(
                    children: [
                      Icon(
                        completed
                            ? Icons.task_alt_rounded
                            : Icons.auto_stories_outlined,
                        color: completed
                            ? v3.correct.foreground
                            : v3.textSecondary,
                        size: 20,
                      ),
                      const SizedBox(width: AuroraSpace.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              event.chapterTitle,
                              style: v3.typography.titleSmall,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${completed ? l10n.progressMarkedRead : l10n.progressOpened} · ${practiceDate(context, event.at)}',
                              style: v3.typography.caption,
                            ),
                          ],
                        ),
                      ),
                      if (sectionId != null)
                        Icon(
                          Icons.chevron_right_rounded,
                          color: v3.textTertiary,
                        ),
                    ],
                  ),
                );
              },
            ),
          ],
        ],
      ],
    );

    final wide =
        MediaQuery.sizeOf(context).width >= Breakpoints.wide &&
        !auroraLargeText(context);
    if (wide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 6, child: evidence),
          const SizedBox(width: AuroraSpace.lg),
          Expanded(flex: 4, child: revise),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        evidence,
        const SizedBox(height: AuroraSpace.xl),
        revise,
      ],
    );
  }
}
