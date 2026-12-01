import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/progress/reader_position.dart';
import '../../../design/aurora/aurora_motion.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/adhyay_card.dart';
import '../../../shared/widgets/states.dart';
import '../data/practice_repository.dart';
import 'practice_screen.dart';
import '../../../core/navigation/routes.dart';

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
        ),
        const SizedBox(height: Space.lg),
        AsyncValueView(
          value: ref.watch(progressProvider).withoutRetainedData,
          onRetry: () => ref.invalidate(progressProvider),
          data: (report) => report == null || report.isEmpty
              ? EmptyState(
                  icon: Icons.insights_outlined,
                  title: l10n.progressEmptyTitle,
                  body: l10n.progressEmptyBody,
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
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    // Sections of the active book, to link a chapter or suggestion to the reader.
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
      padding: const EdgeInsets.only(top: Space.xl, bottom: Space.sm),
      child: Semantics(
        header: true,
        child: Text(label, style: text.titleLarge),
      ),
    );
    final continueReading = report.continueReading;
    final topics = report.weak.where(
      (topic) =>
          topic.total > 0 && topic.correct >= 0 && topic.correct <= topic.total,
    );
    final evidence = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l10n.progressOverview, style: text.titleLarge),
        ),
        const SizedBox(height: Space.sm),
        AdhyayCard(
          child: Wrap(
            spacing: Space.xl,
            runSpacing: Space.md,
            children: [
              _Count(
                localDigits(context, report.completed.length),
                l10n.progressCompletedCount,
              ),
              _Count(
                localDigits(context, report.recent.length),
                l10n.progressAttemptCount,
              ),
            ],
          ),
        ),
        heading(l10n.progressEvidenceTitle),
        if (topics.isEmpty)
          AdhyayCard(
            child: Text(
              report.recent.isEmpty
                  ? l10n.progressNoEvidence
                  : l10n.progressNoRevision,
            ),
          ),
        if (topics.isNotEmpty) ...[
          heading(l10n.progressRevise),
          for (final w in topics)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: AdhyayCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(w.title, style: text.titleMedium),
                    Text(
                      l10n.progressLimitedEvidence,
                      style: text.bodySmall?.copyWith(color: p.textSecondary),
                    ),
                    const SizedBox(height: Space.md),
                    Text(
                      l10n.progressWeak(
                        localDigits(context, w.correct),
                        localDigits(context, w.total),
                      ),
                      style: text.bodyMedium,
                    ),
                    const SizedBox(height: Space.sm),
                    ExcludeSemantics(
                      child: LinearProgressIndicator(
                        value: w.correct / w.total,
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(6),
                        backgroundColor: p.actionSoft,
                        color: p.action,
                      ),
                    ),
                    const SizedBox(height: Space.sm),
                    Text(
                      practiceDate(context, w.at),
                      style: text.bodySmall?.copyWith(color: p.textSecondary),
                    ),
                    for (final s in report.suggestions)
                      if (s.chapterId == w.chapterId)
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton.icon(
                            onPressed: inBook(w, s)
                                ? () => context.go(
                                    Routes.section(s.chapterId, s.sectionId),
                                  )
                                : null,
                            icon: const Icon(Icons.replay),
                            label: Text(
                              l10n.progressSuggestion(
                                s.sectionTitle,
                                localDigits(context, s.missed),
                              ),
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            ),
        ],
        if (report.recent.isNotEmpty) ...[
          heading(l10n.progressRecent),
          for (final a in report.recent) AttemptTile(attempt: a),
        ],
      ],
    );
    final reading = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (continueReading != null) ...[
          heading(l10n.progressContinue),
          AdhyayCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(continueReading.chapterTitle, style: text.titleLarge),
                const SizedBox(height: Space.xs),
                Text(
                  practiceDate(context, continueReading.at),
                  style: text.bodySmall,
                ),
                if (firstSection(continueReading) case final section?) ...[
                  const SizedBox(height: Space.md),
                  FilledButton.icon(
                    onPressed: () => context.go(
                      Routes.section(continueReading.chapterId, section),
                    ),
                    icon: const Icon(Icons.menu_book_outlined),
                    label: Text(l10n.homeContinueAction),
                  ),
                ],
              ],
            ),
          ),
        ],
        if (report.completed.isNotEmpty) ...[
          heading(l10n.progressCompleted),
          for (final e in report.completed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.task_alt, color: p.success),
              title: Text(e.chapterTitle),
              subtitle: Text(practiceDate(context, e.at)),
            ),
        ],
        if (report.history.isNotEmpty) ...[
          heading(l10n.progressHistory),
          for (final e in report.history)
            Card(
              color: p.surface,
              child: ListTile(
                leading: Icon(
                  e.kind == ReadingEvent.completed
                      ? Icons.task_alt
                      : Icons.menu_book_outlined,
                  color: p.actionInk,
                ),
                title: Text(e.chapterTitle),
                subtitle: Text(
                  '${e.kind == ReadingEvent.completed ? l10n.progressMarkedRead : l10n.progressOpened} · ${practiceDate(context, e.at)}',
                ),
              ),
            ),
        ],
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 600 && !auroraLargeText(context)) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 5, child: evidence),
              const SizedBox(width: Space.lg),
              Expanded(flex: 4, child: reading),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [evidence, reading],
        );
      },
    );
  }
}

class _Count extends StatelessWidget {
  const _Count(this.count, this.label);

  final String count, label;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      label: '$label, $count',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            count,
            style: text.headlineMedium?.copyWith(
              color: context.palette.actionInk,
            ),
          ),
          Text(label, style: text.bodyMedium),
        ],
      ),
    );
  }
}
