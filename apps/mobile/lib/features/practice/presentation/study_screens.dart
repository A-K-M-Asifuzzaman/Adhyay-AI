// F-05/F-06 Aurora 3.0 workspaces: Learning Intelligence, Study Planner,
// FSRS Flashcards, and Textbook-Linked Notes. Every statistic and schedule
// reflects server-recorded learner state without fabricated mastery or history.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/api/idempotency.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/study/learning_repository.dart';
import '../../../design/aurora/aurora_motion.dart';
import '../../../design/aurora/aurora_v3_components.dart';
import '../../../design/aurora/aurora_v3_motion.dart';
import '../../../design/aurora/aurora_v3_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/next_activity.dart';
import '../../../shared/widgets/states.dart';
import 'practice_screen.dart';

/// Compact Aurora 3.0 Study Hub placed on the Practice tab: 2-column tool grid
/// on normal text scales (1-column on compact/200% text) plus AppLink SMS/USSD strip.
class StudyHub extends StatelessWidget {
  const StudyHub({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final primaryTiles = [
      (
        icon: Icons.insights_rounded,
        title: l10n.insightsTitle,
        subtitle: l10n.insightsLink,
        route: Routes.insights,
        tone: v3.learningProgress,
      ),
      (
        icon: Icons.event_note_rounded,
        title: l10n.planTitle,
        subtitle: l10n.planLink,
        route: Routes.plan,
        tone: v3.warning,
      ),
      (
        icon: Icons.style_rounded,
        title: l10n.cardsTitle,
        subtitle: l10n.cardsLink,
        route: Routes.cards,
        tone: v3.aiContent,
      ),
      (
        icon: Icons.sticky_note_2_outlined,
        title: l10n.notesTitle,
        subtitle: l10n.notesLink,
        route: Routes.notes,
        tone: v3.verifiedEvidence,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final twoCol = constraints.maxWidth >= 340 && !auroraLargeText(context);
        final tileWidth = twoCol
            ? (constraints.maxWidth - AuroraSpace.sm) / 2
            : constraints.maxWidth;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: AuroraSpace.sm,
              runSpacing: AuroraSpace.sm,
              children: [
                for (final t in primaryTiles)
                  SizedBox(
                    width: tileWidth,
                    child: AuroraQuickActionButton(
                      label: t.title,
                      subtitle: t.subtitle,
                      icon: t.icon,
                      tone: t.tone,
                      compact: true,
                      onTap: () => context.push(t.route),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AuroraSpace.sm),
            AuroraLearningCard(
              variant: AuroraCardVariant.outlined,
              padding: const EdgeInsets.all(AuroraSpace.md),
              radius: AuroraRadius.md,
              onTap: () => context.push(Routes.connect),
              semanticLabel: '${l10n.connectTitle}. ${l10n.connectLink}',
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: v3.surfaceSubtle,
                      borderRadius: BorderRadius.circular(AuroraRadius.sm),
                      border: Border.all(color: v3.borderSubtle),
                    ),
                    child: Icon(
                      Icons.sms_outlined,
                      color: v3.textPrimary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: AuroraSpace.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.connectTitle,
                          style: v3.typography.titleSmall,
                        ),
                        Text(l10n.connectLink, style: v3.typography.caption),
                      ],
                    ),
                  ),
                  const SizedBox(width: AuroraSpace.xs),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: v3.textSecondary,
                    size: AuroraIconSize.md,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

// ============================================================================
// 1. Learning Analytics & Estimated Mastery Dashboard
// ============================================================================

class InsightsScreen extends ConsumerWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    return PracticePage(
      title: l10n.insightsTitle,
      children: [
        ArenaIntro(
          title: l10n.insightsTitle,
          description: l10n.insightsBasis,
          icon: Icons.insights_rounded,
          badge: l10n.insightsAccuracy,
        ),
        const NextActivityCard(gap: AuroraSpace.md),
        const SizedBox(height: AuroraSpace.lg),
        AsyncValueView(
          value: ref.watch(analyticsProvider),
          onRetry: () => ref.invalidate(analyticsProvider),
          data: (a) {
            final empty =
                a == null ||
                (a.answered == 0 &&
                    a.chaptersCompleted == 0 &&
                    a.mastery.isEmpty &&
                    a.attempts.isEmpty);
            if (empty) {
              return AuroraV3EmptyState(
                icon: Icons.insights_outlined,
                title: l10n.insightsEmptyTitle,
                message: l10n.insightsEmptyBody,
              );
            }
            final pct = a.answered > 0
                ? (a.correct * 100 / a.answered).round()
                : null;
            final known = [
              for (final m in a.mastery)
                if (m.enoughEvidence) m,
            ];
            final unknown = [
              for (final m in a.mastery)
                if (!m.enoughEvidence) m,
            ];
            final wide =
                MediaQuery.sizeOf(context).width >= Breakpoints.wide &&
                !auroraLargeText(context);

            final metricsRow = LayoutBuilder(
              builder: (context, constraints) {
                final single =
                    constraints.maxWidth < 360 || auroraLargeText(context);
                final accuracyCard = AuroraLearningCard(
                  variant: AuroraCardVariant.elevated,
                  padding: const EdgeInsets.all(AuroraSpace.md),
                  radius: AuroraRadius.md,
                  child: Row(
                    children: [
                      if (pct != null) ...[
                        AuroraV3ProgressRing(
                          value: a.correct / a.answered,
                          label: l10n.insightsAccuracy,
                          centerLabel: '${localDigits(context, pct)}%',
                          size: 60,
                          strokeWidth: 6,
                          tone: pct >= 70
                              ? v3.correct
                              : pct >= 50
                              ? v3.warning
                              : v3.mistake,
                        ),
                        const SizedBox(width: AuroraSpace.md),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.insightsAccuracy,
                              style: v3.typography.labelLarge,
                            ),
                            if (pct == null)
                              Text('—', style: v3.typography.numeric),
                            const SizedBox(height: 2),
                            Text(
                              l10n.insightsAnswered(
                                localDigits(context, a.correct),
                                localDigits(context, a.answered),
                              ),
                              style: v3.typography.caption,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
                final timeTile = AuroraMetricTile(
                  label: l10n.insightsTime,
                  value: l10n.minutes(
                    localDigits(context, a.practiceMinutes + a.reviewMinutes),
                  ),
                  subtitle: l10n.insightsTimeBasis,
                  icon: Icons.schedule_rounded,
                  tone: v3.aiContent,
                );
                final chaptersTile = AuroraMetricTile(
                  label: l10n.insightsChapters,
                  value: localDigits(context, a.chaptersCompleted),
                  subtitle: l10n.insightsChaptersBasis,
                  icon: Icons.menu_book_rounded,
                  tone: v3.verifiedEvidence,
                );
                if (single) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      accuracyCard,
                      const SizedBox(height: AuroraSpace.sm),
                      timeTile,
                      const SizedBox(height: AuroraSpace.sm),
                      chaptersTile,
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    accuracyCard,
                    const SizedBox(height: AuroraSpace.sm),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: timeTile),
                        const SizedBox(width: AuroraSpace.sm),
                        Expanded(child: chaptersTile),
                      ],
                    ),
                  ],
                );
              },
            );

            final chartsSection = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (a.weekly.isNotEmpty) ...[
                  WeeklyChart(points: a.weekly),
                  const SizedBox(height: AuroraSpace.md),
                ],
                if (a.byKind.isNotEmpty)
                  AuroraLearningCard(
                    variant: AuroraCardVariant.outlined,
                    padding: const EdgeInsets.all(AuroraSpace.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            l10n.insightsByKind,
                            style: v3.typography.title,
                          ),
                        ),
                        const SizedBox(height: AuroraSpace.md),
                        for (final (i, entry) in a.byKind.entries.indexed) ...[
                          if (i > 0) const SizedBox(height: AuroraSpace.sm),
                          Builder(
                            builder: (context) {
                              final total = entry.value[0];
                              final correct = entry.value[1];
                              final frac = total > 0 ? correct / total : 0.0;
                              final kindPct = total > 0
                                  ? '${localDigits(context, (frac * 100).round())}%'
                                  : '—';
                              return AuroraHorizontalBarMetric(
                                label: _kindName(l10n, entry.key),
                                valueLabel:
                                    '$kindPct · ${l10n.insightsAnswered(localDigits(context, correct), localDigits(context, total))}',
                                fraction: frac,
                                tone: frac >= 0.7
                                    ? v3.correct
                                    : frac >= 0.5
                                    ? v3.warning
                                    : v3.mistake,
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            );

            final masterySection = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (known.isNotEmpty) ...[
                  Semantics(
                    header: true,
                    child: Text(
                      l10n.insightsMastery,
                      style: v3.typography.titleLarge,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(l10n.insightsMasteryBasis, style: v3.typography.caption),
                  const SizedBox(height: AuroraSpace.sm),
                  AuroraLearningCard(
                    variant: AuroraCardVariant.elevated,
                    padding: const EdgeInsets.all(AuroraSpace.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, m) in known.indexed) ...[
                          if (i > 0) ...[
                            const SizedBox(height: AuroraSpace.sm),
                            Divider(color: v3.divider, height: 1),
                            const SizedBox(height: AuroraSpace.sm),
                          ],
                          MasteryBar(mastery: m),
                        ],
                      ],
                    ),
                  ),
                ],
                if (unknown.isNotEmpty) ...[
                  const SizedBox(height: AuroraSpace.md),
                  AuroraLearningCard(
                    variant: AuroraCardVariant.subtle,
                    padding: const EdgeInsets.all(AuroraSpace.md),
                    radius: AuroraRadius.md,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: AuroraSpace.xs,
                          runSpacing: AuroraSpace.xs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Icon(
                              Icons.hourglass_bottom_rounded,
                              size: 16,
                              color: v3.textSecondary,
                            ),
                            Text(
                              l10n.insightsNotEnough,
                              style: v3.typography.titleSmall,
                            ),
                          ],
                        ),
                        const SizedBox(height: AuroraSpace.xs),
                        for (final m in unknown)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              l10n.insightsNotEnoughItem(
                                conceptName(m.conceptId),
                                localDigits(context, m.answers),
                              ),
                              style: v3.typography.bodySmall,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                if (a.attempts.isNotEmpty) ...[
                  const SizedBox(height: AuroraSpace.lg),
                  Semantics(
                    header: true,
                    child: Text(
                      l10n.insightsHistory,
                      style: v3.typography.titleLarge,
                    ),
                  ),
                  const SizedBox(height: AuroraSpace.sm),
                  for (final (i, item) in a.attempts.take(10).indexed) ...[
                    if (i > 0) const SizedBox(height: AuroraSpace.xs),
                    Builder(
                      builder: (context) {
                        final score = item.score ?? 0;
                        final frac = item.total > 0 ? score / item.total : 0.0;
                        final tone = item.score == null
                            ? v3.learningProgress
                            : frac >= 0.7
                            ? v3.correct
                            : frac >= 0.5
                            ? v3.warning
                            : v3.mistake;
                        return AuroraLearningCard(
                          variant: AuroraCardVariant.outlined,
                          padding: const EdgeInsets.all(AuroraSpace.md),
                          radius: AuroraRadius.md,
                          child: Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: tone.surface,
                                  borderRadius: BorderRadius.circular(
                                    AuroraRadius.xs,
                                  ),
                                  border: Border.all(color: tone.border),
                                ),
                                child: Icon(
                                  item.exam
                                      ? Icons.timer_outlined
                                      : Icons.quiz_outlined,
                                  color: tone.foreground,
                                  size: 18,
                                ),
                              ),
                              const SizedBox(width: AuroraSpace.sm),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.exam
                                          ? l10n.insightsExam
                                          : l10n.insightsPractice,
                                      style: v3.typography.titleSmall,
                                    ),
                                    Text(
                                      practiceDate(context, item.at),
                                      style: v3.typography.caption,
                                    ),
                                  ],
                                ),
                              ),
                              if (item.score != null)
                                AuroraBadge(
                                  label:
                                      '${localDigits(context, item.score!)}/${localDigits(context, item.total)}',
                                  tone: tone,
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

            if (wide) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  metricsRow,
                  const SizedBox(height: AuroraSpace.lg),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 5, child: chartsSection),
                      const SizedBox(width: AuroraSpace.lg),
                      Expanded(flex: 5, child: masterySection),
                    ],
                  ),
                ],
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                metricsRow,
                const SizedBox(height: AuroraSpace.lg),
                chartsSection,
                const SizedBox(height: AuroraSpace.lg),
                masterySection,
              ],
            );
          },
        ),
      ],
    );
  }
}

String _kindName(AppLocalizations l10n, String kind) => switch (kind) {
  'true_false' => l10n.kindTrueFalse,
  'numeric' => l10n.kindNumeric,
  'fill_blank' => l10n.kindFill,
  'short_answer' => l10n.kindShort,
  _ => l10n.kindMcq,
};

/// Estimated concept mastery row built on [AuroraMasteryIndicator].
/// Distinguishes probabilistic mastery estimates from insufficient evidence.
class MasteryBar extends StatelessWidget {
  const MasteryBar({super.key, required this.mastery});

  final Mastery mastery;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (label, level) = switch (mastery.label) {
      'secure' => (l10n.masterySecure, AuroraMasteryLevel.secure),
      'developing' => (l10n.masteryDeveloping, AuroraMasteryLevel.developing),
      _ => (l10n.masteryNeedsPractice, AuroraMasteryLevel.needsPractice),
    };
    return AuroraMasteryIndicator(
      title: conceptName(mastery.conceptId),
      statusLabel: label,
      level: level,
      progress: mastery.estimate.clamp(0.0, 1.0),
      detail: l10n.insightsAnswered(
        localDigits(context, mastery.correct),
        localDigits(context, mastery.answers),
      ),
    );
  }
}

/// Weekly practice accuracy chart powered by [AuroraChartContainer] with
/// genuine server-recorded weekly totals (never fabricated historical values).
class WeeklyChart extends StatelessWidget {
  const WeeklyChart({super.key, required this.points});

  final List<WeekPoint> points;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final totalCorrect = points.fold<int>(0, (sum, p) => sum + p.correct);
    final totalAnswered = points.fold<int>(0, (sum, p) => sum + p.answered);
    final values = [
      for (final pt in points)
        pt.answered > 0 ? (pt.correct * 100.0 / pt.answered) : 0.0,
    ];
    final labels = [
      for (final pt in points)
        '${localDigits(context, pt.weekStart.day)}/${localDigits(context, pt.weekStart.month)}',
    ];
    return AuroraChartContainer(
      title: l10n.insightsTrend,
      summary: l10n.insightsAnswered(
        localDigits(context, totalCorrect),
        localDigits(context, totalAnswered),
      ),
      values: values,
      labels: labels,
      accentColor: v3.learningProgress.accent,
      trailing: points.isNotEmpty
          ? AuroraBadge(
              label:
                  '${localDigits(context, points.last.correct)}/${localDigits(context, points.last.answered)}',
              icon: Icons.trending_up_rounded,
              tone: v3.learningProgress,
            )
          : null,
    );
  }
}

// ============================================================================
// 2. Personalized Study Planner
// ============================================================================

class PlanScreen extends ConsumerStatefulWidget {
  const PlanScreen({super.key, this.now = DateTime.now});

  /// The clock; tests pass a fixed one so "today" does not move.
  final DateTime Function() now;

  @override
  ConsumerState<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends ConsumerState<PlanScreen> {
  late DateTime _exam = widget.now().add(const Duration(days: 14));
  double _minutes = 45;
  final Set<String> _chapters = {};
  bool _creating = false;
  bool _busy = false;
  Object? _error;

  Future<void> _save(String revisionId, List<String> allChapters) async {
    final repo = ref.read(learningRepositoryProvider);
    if (repo == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await repo.createPlan(
        revisionId: revisionId,
        chapterIds: _chapters.isEmpty ? allChapters : _chapters.toList(),
        examDate: _exam,
        dailyMinutes: _minutes.round(),
      );
      ref
        ..invalidate(studyPlanProvider)
        ..invalidate(recommendationsProvider);
      if (mounted) {
        AuroraHaptics.trigger(AuroraHapticKind.success);
        setState(() => _creating = false);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _act(Future<StudyPlan> Function() call) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await call();
      AuroraHaptics.trigger(AuroraHapticKind.selection);
      ref
        ..invalidate(studyPlanProvider)
        ..invalidate(recommendationsProvider);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final outline = ref.watch(currentOutlineProvider).asData?.value;
    final repo = ref.watch(learningRepositoryProvider);
    final plan = ref.watch(studyPlanProvider);

    return PracticePage(
      title: l10n.planTitle,
      children: [
        ArenaIntro(
          title: l10n.planTitle,
          description: l10n.planBasis,
          icon: Icons.event_note_rounded,
          badge: outline?.book.title,
        ),
        const SizedBox(height: AuroraSpace.lg),
        if (_error != null) ...[
          AuroraV3ErrorState(
            title: l10n.errorTitle,
            message: describeError(l10n, _error!),
            retryLabel: l10n.retry,
            onRetry: () => setState(() => _error = null),
          ),
          const SizedBox(height: AuroraSpace.md),
        ],
        AsyncValueView(
          value: plan,
          onRetry: () => ref.invalidate(studyPlanProvider),
          data: (p) {
            if (p == null || _creating) {
              final chapters = outline?.chapters ?? const [];
              return AuroraLearningCard(
                variant: AuroraCardVariant.elevated,
                padding: const EdgeInsets.all(AuroraSpace.lg),
                radius: AuroraRadius.xl,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.planExamDate,
                                style: v3.typography.labelLarge,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                practiceDate(context, _exam),
                                style: v3.typography.title,
                              ),
                            ],
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: _busy
                              ? null
                              : () async {
                                  final picked = await showDatePicker(
                                    context: context,
                                    firstDate: widget.now(),
                                    lastDate: widget.now().add(
                                      const Duration(days: 365),
                                    ),
                                    initialDate: _exam,
                                  );
                                  if (picked != null) {
                                    setState(() => _exam = picked);
                                  }
                                },
                          icon: const Icon(
                            Icons.calendar_today_rounded,
                            size: 16,
                          ),
                          label: Text(l10n.planPickDate),
                        ),
                      ],
                    ),
                    const SizedBox(height: AuroraSpace.lg),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            l10n.planDailyMinutes(
                              localDigits(context, _minutes.round()),
                            ),
                            style: v3.typography.labelLarge,
                          ),
                        ),
                        AuroraBadge(
                          label: l10n.minutes(
                            localDigits(context, _minutes.round()),
                          ),
                          tone: v3.learningProgress,
                        ),
                      ],
                    ),
                    Slider(
                      value: _minutes,
                      min: 15,
                      max: 180,
                      divisions: 11,
                      label: localDigits(context, _minutes.round()),
                      onChanged: _busy
                          ? null
                          : (v) => setState(() => _minutes = v),
                    ),
                    if (chapters.isNotEmpty) ...[
                      const SizedBox(height: AuroraSpace.sm),
                      Text(l10n.planChapters, style: v3.typography.labelLarge),
                      const SizedBox(height: AuroraSpace.xs),
                      for (final (ch, _) in chapters)
                        Material(
                          type: MaterialType.transparency,
                          child: CheckboxListTile(
                            value:
                                _chapters.isEmpty || _chapters.contains(ch.id),
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            title: Text(ch.title, style: v3.typography.body),
                            onChanged: _busy
                                ? null
                                : (v) => setState(() {
                                    if (_chapters.isEmpty) {
                                      _chapters.addAll(
                                        chapters.map((c) => c.$1.id),
                                      );
                                    }
                                    if (v ?? false) {
                                      _chapters.add(ch.id);
                                    } else if (_chapters.length > 1) {
                                      _chapters.remove(ch.id);
                                    }
                                  }),
                          ),
                        ),
                    ],
                    const SizedBox(height: AuroraSpace.lg),
                    Wrap(
                      spacing: AuroraSpace.sm,
                      runSpacing: AuroraSpace.sm,
                      children: [
                        FilledButton.icon(
                          onPressed: _busy || outline?.book.revisionId == null
                              ? null
                              : () => _save(outline!.book.revisionId!, [
                                  for (final (c, _) in chapters) c.id,
                                ]),
                          icon: const Icon(
                            Icons.auto_fix_high_rounded,
                            size: 18,
                          ),
                          label: Text(l10n.planCreate),
                        ),
                        if (p != null)
                          OutlinedButton(
                            onPressed: _busy
                                ? null
                                : () => setState(() => _creating = false),
                            child: Text(l10n.practiceCancel),
                          ),
                      ],
                    ),
                  ],
                ),
              );
            }

            final byDay = <DateTime, List<PlanActivity>>{};
            for (final a in p.activities) {
              (byDay[DateTime(a.day.year, a.day.month, a.day.day)] ??= []).add(
                a,
              );
            }
            final days = byDay.keys.toList()..sort();
            final today = DateUtils.dateOnly(widget.now());
            final daysLeft = p.examDate.difference(today).inDays.clamp(0, 999);
            final doneCount = p.activities
                .where((a) => a.status == 'done')
                .length;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AuroraLearningCard(
                  variant: AuroraCardVariant.elevated,
                  padding: const EdgeInsets.all(AuroraSpace.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: AuroraSpace.xs,
                        runSpacing: AuroraSpace.xs,
                        children: [
                          AuroraBadge(
                            label: l10n.planDailyMinutes(
                              localDigits(context, p.dailyMinutes),
                            ),
                            icon: Icons.schedule_rounded,
                            tone: v3.learningProgress,
                          ),
                          AuroraBadge(
                            label:
                                '${localDigits(context, doneCount)} / ${localDigits(context, p.activities.length)}',
                            icon: Icons.check_circle_outline_rounded,
                            tone: v3.correct,
                          ),
                        ],
                      ),
                      const SizedBox(height: AuroraSpace.sm),
                      Text(
                        l10n.planSummary(
                          practiceDate(context, p.examDate),
                          localDigits(context, daysLeft),
                        ),
                        style: v3.typography.title,
                      ),
                      if (p.unscheduledMinutes > 0) ...[
                        const SizedBox(height: AuroraSpace.sm),
                        Container(
                          padding: const EdgeInsets.all(AuroraSpace.sm),
                          decoration: BoxDecoration(
                            color: v3.warning.surface,
                            borderRadius: BorderRadius.circular(
                              AuroraRadius.sm,
                            ),
                            border: Border.all(color: v3.warning.border),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.info_outline_rounded,
                                size: 18,
                                color: v3.warning.foreground,
                              ),
                              const SizedBox(width: AuroraSpace.xs),
                              Expanded(
                                child: Text(
                                  l10n.planUnscheduled(
                                    localDigits(context, p.unscheduledMinutes),
                                  ),
                                  style: v3.typography.bodySmall.copyWith(
                                    color: v3.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: AuroraSpace.md),
                      Wrap(
                        spacing: AuroraSpace.sm,
                        runSpacing: AuroraSpace.sm,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _busy || repo == null
                                ? null
                                : () => _act(repo.recalculate),
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: Text(l10n.planRecalculate),
                          ),
                          TextButton.icon(
                            onPressed: _busy
                                ? null
                                : () => setState(() => _creating = true),
                            icon: const Icon(Icons.tune_rounded, size: 18),
                            label: Text(l10n.planCreate),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                for (final d in days.take(21)) ...[
                  const SizedBox(height: AuroraSpace.lg),
                  Builder(
                    builder: (context) {
                      final isToday = d == today;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Semantics(
                                header: true,
                                child: Text(
                                  isToday
                                      ? l10n.planToday
                                      : practiceDate(context, d),
                                  style: v3.typography.title,
                                ),
                              ),
                              if (isToday) ...[
                                const SizedBox(width: AuroraSpace.xs),
                                AuroraBadge(
                                  label: practiceDate(context, d),
                                  tone: v3.learningProgress,
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: AuroraSpace.sm),
                          for (final (ai, a) in byDay[d]!.indexed) ...[
                            if (ai > 0) const SizedBox(height: AuroraSpace.xs),
                            _PlanActivityCard(
                              activity: a,
                              isToday: isToday,
                              busy: _busy,
                              onDone: repo == null
                                  ? null
                                  : () => _act(
                                      () => repo.updateActivity(
                                        a.id,
                                        status: 'done',
                                      ),
                                    ),
                              onSkip: repo == null
                                  ? null
                                  : () => _act(
                                      () => repo.updateActivity(
                                        a.id,
                                        status: 'skipped',
                                      ),
                                    ),
                              onTomorrow: repo == null
                                  ? null
                                  : () => _act(
                                      () => repo.updateActivity(
                                        a.id,
                                        day: a.day.add(const Duration(days: 1)),
                                      ),
                                    ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

class _PlanActivityCard extends StatelessWidget {
  const _PlanActivityCard({
    required this.activity,
    required this.isToday,
    required this.busy,
    this.onDone,
    this.onSkip,
    this.onTomorrow,
  });

  final PlanActivity activity;
  final bool isToday;
  final bool busy;
  final VoidCallback? onDone;
  final VoidCallback? onSkip;
  final VoidCallback? onTomorrow;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final a = activity;
    final done = a.status == 'done';
    final skipped = a.status == 'skipped';
    final concept = conceptName(a.conceptId);
    final title = switch (a.kind) {
      'learn' => l10n.planLearn(concept),
      'practice' => l10n.planPractice(concept),
      'revise' => l10n.planRevise(concept),
      _ => l10n.planMock,
    };
    final (icon, tone) = switch (a.kind) {
      'learn' => (Icons.menu_book_rounded, v3.verifiedEvidence),
      'practice' => (Icons.quiz_outlined, v3.learningProgress),
      'revise' => (Icons.refresh_rounded, v3.warning),
      _ => (Icons.timer_outlined, v3.aiContent),
    };
    final cardTone = done ? v3.correct : tone;

    return AuroraLearningCard(
      variant: isToday && !done && !skipped
          ? AuroraCardVariant.elevated
          : AuroraCardVariant.outlined,
      padding: const EdgeInsets.all(AuroraSpace.md),
      radius: AuroraRadius.md,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: cardTone.surface,
                  borderRadius: BorderRadius.circular(AuroraRadius.sm),
                  border: Border.all(color: cardTone.border),
                ),
                child: Icon(
                  done
                      ? Icons.check_rounded
                      : skipped
                      ? Icons.skip_next_rounded
                      : icon,
                  color: cardTone.foreground,
                  size: 20,
                ),
              ),
              const SizedBox(width: AuroraSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: v3.typography.titleSmall.copyWith(
                        decoration: done ? TextDecoration.lineThrough : null,
                        color: done || skipped
                            ? v3.textSecondary
                            : v3.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: AuroraSpace.xs,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          l10n.minutes(localDigits(context, a.minutes)),
                          style: v3.typography.caption,
                        ),
                        if (skipped)
                          AuroraBadge(label: l10n.planSkip, tone: v3.warning),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!done && !skipped) ...[
            const SizedBox(height: AuroraSpace.sm),
            Wrap(
              spacing: AuroraSpace.xs,
              runSpacing: AuroraSpace.xs,
              children: [
                ActionChip(
                  avatar: Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: v3.correct.foreground,
                  ),
                  label: Text(l10n.planDone),
                  onPressed: busy ? null : onDone,
                ),
                ActionChip(
                  avatar: Icon(
                    Icons.schedule_send_outlined,
                    size: 16,
                    color: v3.learningProgress.foreground,
                  ),
                  label: Text(l10n.planTomorrow),
                  onPressed: busy ? null : onTomorrow,
                ),
                ActionChip(
                  avatar: Icon(
                    Icons.skip_next_rounded,
                    size: 16,
                    color: v3.textSecondary,
                  ),
                  label: Text(l10n.planSkip),
                  onPressed: busy ? null : onSkip,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ============================================================================
// 3. Premium Flashcards & FSRS Spaced Repetition
// ============================================================================

class CardsScreen extends ConsumerStatefulWidget {
  const CardsScreen({super.key});

  @override
  ConsumerState<CardsScreen> createState() => _CardsScreenState();
}

class _CardsScreenState extends ConsumerState<CardsScreen> {
  List<StudyCard>? _queue;
  int _index = 0;
  bool _revealed = false;
  DateTime _shownAt = DateTime.now();
  bool _busy = false;
  String? _notice;
  Object? _error;

  Future<void> _startReview() async {
    final repo = ref.read(learningRepositoryProvider);
    if (repo == null) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      final q = await repo.queue();
      if (!mounted) return;
      if (q.cards.isEmpty) {
        setState(() => _notice = AppLocalizations.of(context).cardsNoneDue);
      } else {
        setState(() {
          _queue = q.cards;
          _index = 0;
          _revealed = false;
          _shownAt = DateTime.now();
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rate(int rating) async {
    final repo = ref.read(learningRepositoryProvider);
    final cards = _queue;
    if (repo == null || cards == null || _busy) return;
    final card = cards[_index];
    final ms = DateTime.now()
        .difference(_shownAt)
        .inMilliseconds
        .clamp(0, 600000);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await repo.review(card.id, rating, ms);
      AuroraHaptics.trigger(
        rating >= 3 ? AuroraHapticKind.success : AuroraHapticKind.selection,
      );
      if (!mounted) return;
      if (_index + 1 >= cards.length) {
        ref
          ..invalidate(decksProvider)
          ..invalidate(recommendationsProvider);
        setState(() {
          _queue = null;
          _notice = AppLocalizations.of(
            context,
          ).cardsSessionDone(localDigits(context, cards.length));
        });
      } else {
        setState(() {
          _index++;
          _revealed = false;
          _shownAt = DateTime.now();
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _fromMistakes() async {
    final repo = ref.read(learningRepositoryProvider);
    final revision = ref
        .read(currentOutlineProvider)
        .asData
        ?.value
        .book
        .revisionId;
    if (repo == null || revision == null) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      final n = await repo.cardsFromMistakes(revision);
      ref.invalidate(decksProvider);
      if (mounted) {
        setState(
          () => _notice = AppLocalizations.of(
            context,
          ).cardsMade(localDigits(context, n)),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addCard() async {
    final l10n = AppLocalizations.of(context);
    final repo = ref.read(learningRepositoryProvider);
    if (repo == null) return;
    final front = TextEditingController();
    final back = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.cardsNew),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: front,
              decoration: InputDecoration(labelText: l10n.cardsFront),
            ),
            const SizedBox(height: AuroraSpace.sm),
            TextField(
              controller: back,
              decoration: InputDecoration(labelText: l10n.cardsBack),
              maxLines: 3,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.practiceCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.cardsSave),
          ),
        ],
      ),
    );
    if (saved == true &&
        front.text.trim().isNotEmpty &&
        back.text.trim().isNotEmpty) {
      try {
        final decks = await repo.decks();
        final deck =
            decks.where((d) => !d.mistakes).firstOrNull ??
            await repo.addDeck(newIdempotencyKey('deck'), l10n.cardsMyDeck);
        await repo.addCard(
          newIdempotencyKey('card'),
          deck.id,
          front.text.trim(),
          back.text.trim(),
        );
        ref.invalidate(decksProvider);
      } catch (e) {
        if (mounted) setState(() => _error = e);
      }
    }
    front.dispose();
    back.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final queue = _queue;

    if (queue != null) {
      final card = queue[_index];
      final ratings = [
        (1, l10n.cardsAgain, Icons.replay_rounded, v3.mistake),
        (2, l10n.cardsHard, Icons.fitness_center_rounded, v3.warning),
        (3, l10n.cardsGood, Icons.check_circle_outline_rounded, v3.correct),
        (4, l10n.cardsEasy, Icons.bolt_rounded, v3.aiContent),
      ];
      return PracticePage(
        title: l10n.cardsTitle,
        children: [
          AuroraLearningCard(
            variant: AuroraCardVariant.outlined,
            padding: const EdgeInsets.all(AuroraSpace.md),
            radius: AuroraRadius.lg,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AuroraReadingProgressBar(
                  progress: (_index + 1) / queue.length,
                  label: l10n.cardsProgress(
                    localDigits(context, _index + 1),
                    localDigits(context, queue.length),
                  ),
                  trailingLabel:
                      '${localDigits(context, _index + 1)} / ${localDigits(context, queue.length)}',
                  tone: v3.aiContent,
                  height: 7,
                ),
              ],
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: AuroraSpace.md),
            AuroraV3ErrorState(
              title: l10n.errorTitle,
              message: describeError(l10n, _error!),
              retryLabel: l10n.retry,
              onRetry: () => setState(() => _error = null),
            ),
          ],
          const SizedBox(height: AuroraSpace.lg),
          AuroraFlashcardSurface(
            revealed: _revealed,
            frontBadge: l10n.cardsFront,
            backBadge: l10n.cardsBack,
            weakBadge: card.weak ? l10n.cardsWeak : null,
            onTapReveal: _busy
                ? null
                : () {
                    AuroraHaptics.trigger(AuroraHapticKind.selection);
                    setState(() => _revealed = true);
                  },
            front: Text(
              card.front,
              style: v3.typography.headline.copyWith(
                color: v3.textPrimary,
                height: 1.4,
              ),
            ),
            back: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  card.front,
                  style: v3.typography.bodySmall.copyWith(
                    color: v3.textSecondary,
                  ),
                ),
                const SizedBox(height: AuroraSpace.sm),
                Divider(color: v3.divider, height: 1),
                const SizedBox(height: AuroraSpace.sm),
                SelectionArea(
                  child: Text(card.back, style: readingStyle(context.palette)),
                ),
              ],
            ),
          ),
          const SizedBox(height: AuroraSpace.lg),
          if (!_revealed)
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () {
                      AuroraHaptics.trigger(AuroraHapticKind.selection);
                      setState(() => _revealed = true);
                    },
              icon: const Icon(Icons.visibility_rounded, size: 18),
              label: Text(l10n.cardsShow),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final twoCol =
                    constraints.maxWidth >= 300 && !auroraLargeText(context);
                final w = twoCol
                    ? (constraints.maxWidth - AuroraSpace.sm) / 2
                    : constraints.maxWidth;
                return Wrap(
                  spacing: AuroraSpace.sm,
                  runSpacing: AuroraSpace.sm,
                  children: [
                    for (final (rating, label, icon, tone) in ratings)
                      SizedBox(
                        width: w,
                        child: AuroraLearningCard(
                          variant: AuroraCardVariant.tinted,
                          tone: tone,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AuroraSpace.md,
                            vertical: AuroraSpace.md,
                          ),
                          radius: AuroraRadius.md,
                          onTap: _busy ? null : () => _rate(rating),
                          semanticLabel: label,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(icon, size: 18, color: tone.foreground),
                              const SizedBox(width: AuroraSpace.xs),
                              Flexible(
                                child: Text(
                                  label,
                                  style: v3.typography.labelLarge.copyWith(
                                    color: tone.foreground,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          const SizedBox(height: AuroraSpace.md),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: _busy ? null : () => setState(() => _queue = null),
              icon: const Icon(Icons.close_rounded, size: 18),
              label: Text(l10n.cardsStopSession),
            ),
          ),
        ],
      );
    }

    return PracticePage(
      title: l10n.cardsTitle,
      children: [
        ArenaIntro(
          title: l10n.cardsTitle,
          description: l10n.cardsBasis,
          icon: Icons.style_rounded,
        ),
        const SizedBox(height: AuroraSpace.lg),
        Wrap(
          spacing: AuroraSpace.sm,
          runSpacing: AuroraSpace.sm,
          children: [
            FilledButton.icon(
              onPressed: _busy ? null : _startReview,
              icon: const Icon(Icons.play_arrow_rounded, size: 20),
              label: Text(l10n.cardsReview),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : _fromMistakes,
              icon: const Icon(Icons.history_edu_rounded, size: 18),
              label: Text(l10n.cardsFromMistakes),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : _addCard,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(l10n.cardsNew),
            ),
          ],
        ),
        if (_notice != null) ...[
          const SizedBox(height: AuroraSpace.md),
          AuroraLearningCard(
            variant: AuroraCardVariant.tinted,
            tone: v3.correct,
            padding: const EdgeInsets.all(AuroraSpace.md),
            radius: AuroraRadius.md,
            child: Row(
              children: [
                Icon(
                  Icons.check_circle_outline_rounded,
                  color: v3.correct.foreground,
                  size: 20,
                ),
                const SizedBox(width: AuroraSpace.xs),
                Expanded(child: Text(_notice!, style: v3.typography.body)),
              ],
            ),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: AuroraSpace.md),
          AuroraV3ErrorState(
            title: l10n.errorTitle,
            message: describeError(l10n, _error!),
            retryLabel: l10n.retry,
            onRetry: () => setState(() => _error = null),
          ),
        ],
        const SizedBox(height: AuroraSpace.lg),
        AsyncValueView(
          value: ref.watch(decksProvider),
          onRetry: () => ref.invalidate(decksProvider),
          data: (decks) => decks.isEmpty
              ? AuroraV3EmptyState(
                  icon: Icons.style_outlined,
                  title: l10n.cardsEmptyTitle,
                  message: l10n.cardsEmptyBody,
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, d) in decks.indexed) ...[
                      if (i > 0) const SizedBox(height: AuroraSpace.sm),
                      Builder(
                        builder: (context) {
                          final tone = d.mistakes ? v3.warning : v3.aiContent;
                          return AuroraLearningCard(
                            variant: AuroraCardVariant.elevated,
                            padding: const EdgeInsets.all(AuroraSpace.md),
                            radius: AuroraRadius.lg,
                            onTap: d.due > 0 && !_busy ? _startReview : null,
                            semanticLabel:
                                '${d.title}. ${l10n.cardsDeckCounts(localDigits(context, d.cards), localDigits(context, d.due))}',
                            child: Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: tone.surface,
                                    borderRadius: BorderRadius.circular(
                                      AuroraRadius.sm,
                                    ),
                                    border: Border.all(color: tone.border),
                                  ),
                                  child: Icon(
                                    d.mistakes
                                        ? Icons.history_edu_rounded
                                        : Icons.style_rounded,
                                    color: tone.foreground,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: AuroraSpace.sm),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (d.mistakes) ...[
                                        AuroraBadge(
                                          label: l10n.cardsMistakesDeck,
                                          tone: v3.warning,
                                        ),
                                        const SizedBox(height: 4),
                                      ],
                                      Text(
                                        d.title,
                                        style: v3.typography.titleSmall,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        l10n.cardsDeckCounts(
                                          localDigits(context, d.cards),
                                          localDigits(context, d.due),
                                        ),
                                        style: v3.typography.caption,
                                      ),
                                    ],
                                  ),
                                ),
                                if (d.due > 0) ...[
                                  const SizedBox(width: AuroraSpace.xs),
                                  AuroraBadge(
                                    label: localDigits(context, d.due),
                                    icon: Icons.bolt_rounded,
                                    tone: v3.learningProgress,
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

// ============================================================================
// 4. Notes & Textbook-Linked Highlights Workspace
// ============================================================================

class NotesScreen extends ConsumerStatefulWidget {
  const NotesScreen({super.key});

  @override
  ConsumerState<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends ConsumerState<NotesScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _edit(BuildContext context, {Note? note}) async {
    final l10n = AppLocalizations.of(context);
    final repo = ref.read(learningRepositoryProvider);
    final outline = ref.read(currentOutlineProvider).asData?.value;
    if (repo == null) return;
    final body = TextEditingController(text: note?.body ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(note == null ? l10n.notesNew : l10n.notesEdit),
        content: TextField(
          controller: body,
          maxLines: 5,
          decoration: InputDecoration(labelText: l10n.notesBody),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.practiceCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.cardsSave),
          ),
        ],
      ),
    );
    if (ok == true) {
      if (note == null &&
          outline?.book.revisionId != null &&
          outline!.chapters.isNotEmpty) {
        await repo.addNote(
          id: newIdempotencyKey('note'),
          revisionId: outline.book.revisionId!,
          chapterId: outline.chapters.first.$1.id,
          body: body.text.trim(),
        );
      } else if (note != null) {
        await repo.editNote(note.id, body.text.trim());
      }
      ref.invalidate(notesProvider);
    }
    body.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    return PracticePage(
      title: l10n.notesTitle,
      children: [
        ArenaIntro(
          title: l10n.notesTitle,
          description: l10n.notesLink,
          icon: Icons.sticky_note_2_rounded,
        ),
        const SizedBox(height: AuroraSpace.lg),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: TextField(
                controller: _search,
                onChanged: (q) => ref.read(notesQueryProvider.notifier).set(q),
                onTapOutside: (_) => FocusScope.of(context).unfocus(),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded),
                  labelText: l10n.notesSearch,
                  filled: true,
                  fillColor: v3.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AuroraRadius.md),
                    borderSide: BorderSide(color: v3.borderSubtle),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AuroraRadius.md),
                    borderSide: BorderSide(color: v3.borderSubtle),
                  ),
                ),
              ),
            ),
            const SizedBox(width: AuroraSpace.sm),
            FilledButton.icon(
              onPressed: () => _edit(context),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(l10n.notesNew),
            ),
          ],
        ),
        const SizedBox(height: AuroraSpace.lg),
        AsyncValueView(
          value: ref.watch(notesProvider),
          onRetry: () => ref.invalidate(notesProvider),
          data: (notes) => notes.isEmpty
              ? AuroraV3EmptyState(
                  icon: Icons.sticky_note_2_outlined,
                  title: l10n.notesEmptyTitle,
                  message: l10n.notesEmptyBody,
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, n) in notes.indexed) ...[
                      if (i > 0) const SizedBox(height: AuroraSpace.sm),
                      AuroraLearningCard(
                        variant: AuroraCardVariant.elevated,
                        padding: const EdgeInsets.all(AuroraSpace.lg),
                        onTap: () => _edit(context, note: n),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Wrap(
                                    spacing: AuroraSpace.xs,
                                    runSpacing: AuroraSpace.xs,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      AuroraBadge(
                                        label: n.pageLabel == null
                                            ? n.chapterTitle
                                            : l10n.notesWhere(
                                                n.chapterTitle,
                                                n.pageLabel!,
                                              ),
                                        icon: Icons.menu_book_rounded,
                                        tone: v3.verifiedEvidence,
                                      ),
                                      Text(
                                        practiceDate(context, n.updatedAt),
                                        style: v3.typography.caption,
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: l10n.notesDelete,
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    color: v3.textSecondary,
                                  ),
                                  onPressed: () async {
                                    await ref
                                        .read(learningRepositoryProvider)
                                        ?.deleteNote(n.id);
                                    ref.invalidate(notesProvider);
                                  },
                                ),
                              ],
                            ),
                            if (n.quote case final q?) ...[
                              const SizedBox(height: AuroraSpace.sm),
                              Container(
                                padding: const EdgeInsets.fromLTRB(
                                  AuroraSpace.sm,
                                  AuroraSpace.xs,
                                  AuroraSpace.sm,
                                  AuroraSpace.xs,
                                ),
                                decoration: BoxDecoration(
                                  color: v3.warning.surface.withValues(
                                    alpha: 0.55,
                                  ),
                                  borderRadius: const BorderRadius.horizontal(
                                    right: Radius.circular(AuroraRadius.sm),
                                  ),
                                  border: Border(
                                    left: BorderSide(
                                      color: v3.warning.accent,
                                      width: 3,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  '“$q”',
                                  style: readingStyle(
                                    context.palette,
                                  ).copyWith(fontStyle: FontStyle.italic),
                                ),
                              ),
                            ],
                            if (n.body.isNotEmpty) ...[
                              const SizedBox(height: AuroraSpace.sm),
                              Text(n.body, style: v3.typography.bodyLarge),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}
