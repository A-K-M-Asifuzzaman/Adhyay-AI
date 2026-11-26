import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/content/content_repository.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/adhyay_card.dart';
import '../../../shared/widgets/jamdani.dart';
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
        AsyncValueView(
          value: ref.watch(progressProvider),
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
    final outline = ref.watch(bookOutlineProvider).value;
    String? firstSection(String chapterId) => outline?.chapters
        .where((c) => c.$1.id == chapterId)
        .firstOrNull
        ?.$2
        .firstOrNull
        ?.id;
    bool inBook(String sectionId) =>
        outline?.chapters.any((c) => c.$2.any((s) => s.id == sectionId)) ??
        false;
    Widget heading(String label) => Padding(
      padding: const EdgeInsets.only(top: Space.xl, bottom: Space.sm),
      child: Semantics(
        header: true,
        child: Text(label, style: text.titleLarge),
      ),
    );
    final continueReading = report.continueReading;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.progressBasis,
          style: text.bodyMedium!.copyWith(color: p.textSecondary),
        ),
        if (continueReading != null) ...[
          heading(l10n.progressContinue),
          HeroPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  continueReading.chapterTitle,
                  style: text.headlineSmall!.copyWith(color: p.onHero),
                  textScaler: headingScaler(context),
                ),
                const SizedBox(height: Space.xs),
                Text(
                  practiceDate(context, continueReading.at),
                  style: text.bodyMedium!.copyWith(
                    color: p.onHero.withValues(alpha: 0.86),
                  ),
                ),
                if (firstSection(continueReading.chapterId)
                    case final section?) ...[
                  const SizedBox(height: Space.lg),
                  FilledButton.icon(
                    onPressed: () => context.go(
                      Routes.section(continueReading.chapterId, section),
                    ),
                    icon: const Icon(Icons.menu_book),
                    label: Text(l10n.homeContinueAction),
                  ),
                ],
              ],
            ),
          ),
        ],
        if (report.weak.isNotEmpty) ...[
          heading(l10n.progressRevise),
          for (final w in report.weak)
            AdhyayCard(
              emphasis: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(w.title, style: text.titleMedium),
                  const SizedBox(height: Space.sm),
                  DiamondTally(total: w.total, filled: w.correct, size: 16),
                  const SizedBox(height: Space.sm),
                  Text(
                    l10n.progressWeak(
                      localDigits(context, w.correct),
                      localDigits(context, w.total),
                    ),
                    style: text.bodyMedium,
                  ),
                  for (final s in report.suggestions)
                    if (s.chapterId == w.chapterId)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          onPressed: inBook(s.sectionId)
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
        ],
        if (report.recent.isNotEmpty) ...[
          heading(l10n.progressRecent),
          for (final a in report.recent) AttemptTile(attempt: a),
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
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(e.chapterTitle),
              subtitle: Text(
                '${e.kind == ReadingEvent.completed ? l10n.progressMarkedRead : l10n.progressOpened} · ${practiceDate(context, e.at)}',
              ),
            ),
        ],
      ],
    );
  }
}
