import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/api/idempotency.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/models.dart';
import '../../../core/content/scope.dart';
import '../../../core/navigation/routes.dart';
import '../../../design/aurora/aurora_motion.dart';
import '../../../design/aurora/aurora_v3_components.dart';
import '../../../design/aurora/aurora_v3_motion.dart';
import '../../../design/aurora/aurora_v3_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/catalogue_problem.dart';
import '../../../shared/widgets/next_activity.dart';
import '../../../shared/widgets/notices.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/tab_page.dart';
import '../data/practice_repository.dart';
import 'study_screens.dart';

/// Shared Aurora 3.0 frame for pushed Practice, Attempt, Result, Progress, and Study routes.
/// Wide layouts get a generous two-column measure; phones keep crisp reading padding.
class PracticePage extends StatelessWidget {
  const PracticePage({
    super.key,
    required this.title,
    required this.children,
    this.controller,
  });

  final String title;
  final List<Widget> children;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: v3.canvas,
      appBar: AppBar(
        backgroundColor: v3.canvas,
        surfaceTintColor: Colors.transparent,
        title: Text(title, style: v3.typography.titleLarge),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final measure = constraints.maxWidth >= Breakpoints.wide
              ? Breakpoints.mainColumn + Space.xxl + Breakpoints.asideColumn
              : Space.maxContentWidth;
          final side = math.max(
            Space.gutter,
            (constraints.maxWidth - measure) / 2,
          );
          return ListView(
            controller: controller,
            padding: EdgeInsets.fromLTRB(
              side,
              AuroraSpace.md,
              side,
              bottom + AuroraSpace.xxxl,
            ),
            children: children,
          );
        },
      ),
    );
  }
}

String practiceDate(BuildContext context, DateTime at) =>
    MaterialLocalizations.of(context).formatMediumDate(at.toLocal());

Widget? practiceAccessProblem(BuildContext context, Object error) {
  if (error is! ApiException ||
      !const {
        ApiErrorCode.notFound,
        ApiErrorCode.forbidden,
        ApiErrorCode.versionMismatch,
      }.contains(error.code)) {
    return null;
  }
  final l10n = AppLocalizations.of(context);
  return AuroraV3EmptyState(
    icon: Icons.lock_outline_rounded,
    title: l10n.practiceHistoryUnavailable,
    message: l10n.sourceUnavailableBody,
  );
}

/// Editorial Aurora 3.0 Deep Forest hero banner for Practice Arena and Study workspaces.
class ArenaIntro extends StatelessWidget {
  const ArenaIntro({
    super.key,
    required this.title,
    required this.description,
    required this.icon,
    this.badge,
    this.meta,
    this.trailing,
  });

  final String title;
  final String description;
  final IconData icon;
  final String? badge;
  final String? meta;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    return AuroraLearningCard(
      variant: AuroraCardVariant.hero,
      padding: const EdgeInsets.all(AuroraSpace.xl),
      radius: AuroraRadius.xl,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: v3.heroAccent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(AuroraRadius.sm),
                  border: Border.all(
                    color: v3.heroAccent.withValues(alpha: 0.36),
                  ),
                ),
                child: Icon(icon, color: v3.heroAccent, size: 22),
              ),
              const SizedBox(width: AuroraSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (badge != null) ...[
                      AuroraBadge(label: badge!, onHero: true),
                      const SizedBox(height: AuroraSpace.xs),
                    ],
                    Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: v3.typography.headline.copyWith(
                          color: v3.heroText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: AuroraSpace.sm),
                trailing!,
              ],
            ],
          ),
          const SizedBox(height: AuroraSpace.sm),
          Text(
            description,
            style: v3.typography.body.copyWith(color: v3.heroMuted),
          ),
          if (meta != null) ...[
            const SizedBox(height: AuroraSpace.md),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AuroraSpace.sm,
                vertical: 6,
              ),
              decoration: BoxDecoration(
                color: v3.heroText.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(AuroraRadius.sm),
                border: Border.all(color: v3.heroBorder),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.menu_book_rounded, size: 15, color: v3.heroAccent),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      meta!,
                      style: v3.typography.caption.copyWith(
                        color: v3.heroText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Practice generated from the learner's own copy of an official book. Off by default, like
/// the server's ADHYAY_GENERATED_PRACTICE, until the owner confirms the rights boundary:
/// build with `--dart-define=ADHYAY_GENERATED_PRACTICE=true` to show it.
final generatedPracticeProvider = Provider<bool>(
  (ref) => const bool.fromEnvironment('ADHYAY_GENERATED_PRACTICE'),
);

/// The practice notice: generated or AI-generated questions say so; anything else, including
/// an unknown provenance, keeps the demonstration notice.
String practiceNotice(
  AppLocalizations l10n, {
  required bool aiGenerated,
  bool autoGenerated = false,
}) => autoGenerated
    ? l10n.practiceGeneratedNotice
    : aiGenerated
    ? l10n.practiceAiNotice
    : l10n.practiceDemoNotice;

/// Aurora 3.0 Practice Arena: structured hub for chapter drills, timed examinations,
/// recommended next steps, learning analytics, study planner, flashcards, and notes.
class PracticeScreen extends ConsumerWidget {
  const PracticeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final repository = ref.watch(practiceRepositoryProvider);
    final outline = ref.watch(currentOutlineProvider);
    final history = ref.watch(practiceHistoryProvider);
    final activeBook = outline.asData?.value.book;
    final generationEnabled = ref.watch(generatedPracticeProvider);
    final readyChapters = [
      if (outline.asData?.value case final data?)
        for (final (chapter, _) in data.chapters)
          if (generationEnabled ||
              data.book.isDemonstration ||
              chapter.hasPracticeQuestions != false)
            chapter,
    ];
    final recent = history.asData?.value ?? const <AttemptSummary>[];
    final inProgress = recent
        .where(
          (a) =>
              !a.submitted &&
              a.chapterTitles.any((title) => title.trim().isNotEmpty),
        )
        .toList();

    return TabPage(
      title: l10n.practiceTitle,
      children: [
        const SizedBox(height: AuroraSpace.md),
        ArenaIntro(
          title: l10n.practiceArenaTitle,
          description: l10n.practiceArenaIntro,
          icon: Icons.quiz_rounded,
          badge: activeBook == null || activeBook.grades.isEmpty
              ? l10n.practiceWorkspace
              : l10n.bookMeta(
                  localDigits(context, activeBook.grades.first),
                  localDigits(context, activeBook.editionYear),
                ),
          meta: activeBook?.title,
        ),
        if (repository == null) ...[
          const SizedBox(height: AuroraSpace.lg),
          AuroraV3EmptyState(
            icon: Icons.quiz_outlined,
            title: l10n.practiceEmptyTitle,
            message: l10n.practiceEmptyBody,
          ),
        ] else ...[
          const SizedBox(height: AuroraSpace.md),
          if (activeBook != null && readyChapters.isNotEmpty)
            DemoNotice(
              practiceNotice(
                l10n,
                aiGenerated: !activeBook.isDemonstration && !generationEnabled,
                autoGenerated: !activeBook.isDemonstration && generationEnabled,
              ),
            ),
          const NextActivityCard(gap: AuroraSpace.md),
          if (inProgress.isNotEmpty) ...[
            const SizedBox(height: AuroraSpace.md),
            _ContinuePracticeSpotlight(attempt: inProgress.first),
          ],
          const SizedBox(height: AuroraSpace.lg),
          const StudyHub(),
          const SizedBox(height: AuroraSpace.xl),
          Wrap(
            spacing: AuroraSpace.sm,
            runSpacing: AuroraSpace.xs,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                header: true,
                child: Text(
                  l10n.practiceChaptersTitle,
                  style: v3.typography.titleLarge,
                ),
              ),
              AuroraAnimatedButton(
                label: l10n.practiceProgressLink,
                icon: Icons.analytics_outlined,
                style: AuroraAnimatedButtonStyle.secondary,
                compact: true,
                onPressed: () => context.push(Routes.progress),
              ),
            ],
          ),
          const SizedBox(height: AuroraSpace.sm),
          AsyncValueView(
            value: outline,
            error: catalogueProblem,
            onRetry: () => ref.invalidate(currentOutlineProvider),
            data: (data) => readyChapters.isEmpty
                ? AuroraV3EmptyState(
                    icon: Icons.menu_book_outlined,
                    title: l10n.practiceEmptyTitle,
                    message: l10n.practiceNoQuestions,
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, chapter) in readyChapters.indexed) ...[
                        if (i > 0) const SizedBox(height: AuroraSpace.sm),
                        _ChapterPractice(
                          key: ValueKey(
                            '${data.book.revisionId}:${chapter.id}',
                          ),
                          book: data.book,
                          chapter: chapter,
                          index: i + 1,
                        ),
                      ],
                    ],
                  ),
          ),
          const SizedBox(height: AuroraSpace.xl),
          Semantics(
            header: true,
            child: Text(
              l10n.practiceHistoryTitle,
              style: v3.typography.titleLarge,
            ),
          ),
          const SizedBox(height: AuroraSpace.sm),
          AsyncValueView(
            value: history,
            onRetry: () => ref.invalidate(practiceHistoryProvider),
            data: (items) => items.isEmpty
                ? AuroraV3EmptyState(
                    icon: Icons.history_rounded,
                    title: l10n.practiceHistoryTitle,
                    message: l10n.practiceHistoryEmpty,
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < items.length; i++) ...[
                        if (i > 0) const SizedBox(height: AuroraSpace.xs),
                        AttemptTile(attempt: items[i]),
                      ],
                    ],
                  ),
          ),
        ],
      ],
    );
  }
}

class _ContinuePracticeSpotlight extends StatelessWidget {
  const _ContinuePracticeSpotlight({required this.attempt});

  final AttemptSummary attempt;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final title = attempt.chapterTitles
        .where((t) => t.trim().isNotEmpty)
        .join(', ');
    return AuroraLearningCard(
      variant: AuroraCardVariant.tinted,
      tone: v3.warning,
      padding: const EdgeInsets.all(AuroraSpace.md),
      onTap: () =>
          context.push(Routes.attempt(attempt.assessmentId, attempt.id)),
      semanticLabel: '$title, ${l10n.practiceContinue}',
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: v3.surface,
              borderRadius: BorderRadius.circular(AuroraRadius.sm),
              border: Border.all(color: v3.warning.border),
            ),
            child: Icon(
              Icons.play_arrow_rounded,
              color: v3.warning.foreground,
              size: 24,
            ),
          ),
          const SizedBox(width: AuroraSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AuroraBadge(
                  label: l10n.practiceInProgress,
                  icon: Icons.pending_actions_rounded,
                  tone: v3.warning,
                ),
                const SizedBox(height: 4),
                Text(title, style: v3.typography.titleSmall),
                Text(
                  '${l10n.practiceQuestionCount(localDigits(context, attempt.total))} · ${l10n.practiceContinue}',
                  style: v3.typography.caption,
                ),
              ],
            ),
          ),
          const SizedBox(width: AuroraSpace.xs),
          Icon(
            Icons.chevron_right_rounded,
            color: v3.warning.foreground,
            size: AuroraIconSize.md,
          ),
        ],
      ),
    );
  }
}

class AttemptTile extends StatelessWidget {
  const AttemptTile({super.key, required this.attempt});

  final AttemptSummary attempt;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final a = attempt;
    final available = a.chapterTitles.any((title) => title.trim().isNotEmpty);
    final status = a.submitted && a.correct != null
        ? l10n.practiceScore(
            localDigits(context, a.correct!),
            localDigits(context, a.total),
          )
        : a.submitted
        ? l10n.practiceScoreUnavailable
        : l10n.practiceInProgress;
    final fraction = (a.submitted && a.correct != null && a.total > 0)
        ? a.correct! / a.total
        : null;
    final tone = !a.submitted
        ? v3.warning
        : fraction == null
        ? v3.learningProgress
        : fraction >= 0.7
        ? v3.correct
        : fraction >= 0.5
        ? v3.warning
        : v3.mistake;
    final title = available
        ? a.chapterTitles.where((t) => t.trim().isNotEmpty).join(', ')
        : l10n.practiceHistoryGeneric;
    final subtitleLines = [
      '$status · ${practiceDate(context, a.submittedAt ?? a.createdAt)}',
      l10n.practiceQuestionCount(localDigits(context, a.total)),
      if (available)
        a.submitted ? l10n.practiceReviewAction : l10n.practiceContinue
      else
        l10n.practiceHistoryUnavailable,
    ];

    return AuroraLearningCard(
      variant: AuroraCardVariant.outlined,
      padding: const EdgeInsets.all(AuroraSpace.md),
      radius: AuroraRadius.md,
      onTap: !available
          ? null
          : () => context.push(
              a.submitted
                  ? Routes.practiceResult(a.assessmentId, a.id)
                  : Routes.attempt(a.assessmentId, a.id),
            ),
      semanticLabel: '$title. ${subtitleLines.join('. ')}',
      child: Row(
        children: [
          if (fraction != null)
            AuroraV3ProgressRing(
              value: fraction,
              label: status,
              centerLabel: '${localDigits(context, (fraction * 100).round())}%',
              size: 46,
              strokeWidth: 4.5,
              tone: tone,
            )
          else
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: tone.surface,
                borderRadius: BorderRadius.circular(AuroraRadius.sm),
                border: Border.all(color: tone.border),
              ),
              child: Icon(
                a.submitted
                    ? Icons.check_circle_outline_rounded
                    : Icons.pending_outlined,
                color: tone.foreground,
                size: 20,
              ),
            ),
          const SizedBox(width: AuroraSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: v3.typography.titleSmall),
                const SizedBox(height: 2),
                Text(subtitleLines.join('\n'), style: v3.typography.caption),
              ],
            ),
          ),
          if (available && !auroraLargeText(context)) ...[
            const SizedBox(width: AuroraSpace.xs),
            Icon(
              Icons.chevron_right_rounded,
              color: v3.textSecondary,
              size: AuroraIconSize.md,
            ),
          ],
        ],
      ),
    );
  }
}

/// Starts a new practice set or timed examination for one chapter:
/// the server selects questions and keeps the answer key.
class _ChapterPractice extends ConsumerStatefulWidget {
  const _ChapterPractice({
    super.key,
    required this.book,
    required this.chapter,
    required this.index,
  });

  final Book book;
  final Chapter chapter;
  final int index;

  @override
  ConsumerState<_ChapterPractice> createState() => _ChapterPracticeState();
}

class _ChapterPracticeState extends ConsumerState<_ChapterPractice> {
  bool _busy = false;
  bool _showExamOverview = false;
  Object? _error;

  // One key per tap, kept across a retry of that tap's request.
  String? _setKey, _attemptKey;
  bool _exam = false;
  String _selection = 'random';

  /// Official books have no shared bank: with generation enabled, all their practice is
  /// generated from the learner's own copy on the server, in the chosen format.
  bool get _generated =>
      ref.watch(generatedPracticeProvider) && !widget.book.isDemonstration;

  /// The project's own demonstration book may always generate (its own work), next to its
  /// written bank.
  bool get _canGenerate => _generated || widget.book.isDemonstration;
  String _format = 'mixed';
  bool _generate = false;

  Future<void> _start({
    bool exam = false,
    String selection = 'random',
    bool generate = false,
  }) async {
    final repository = ref.read(practiceRepositoryProvider);
    if (repository == null || _busy) return;
    generate = generate || _generated;
    if (exam != _exam || selection != _selection || generate != _generate) {
      _setKey = _attemptKey = null; // a different kind of set
    }
    _exam = exam;
    _selection = selection;
    _generate = generate;
    _setKey ??= newIdempotencyKey('set');
    _attemptKey ??= newIdempotencyKey('attempt');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final set = await repository.createSet(
        scopeFor(ref, widget.book, widget.chapter),
        _setKey!,
        exam: exam,
        selection: selection,
        generate: generate ? _format : null,
      );
      if (!mounted) return;
      final current = ref.read(currentOutlineProvider).asData?.value.book;
      if (current == null ||
          current.id != widget.book.id ||
          current.revisionId != widget.book.revisionId ||
          current.offlineSince != null) {
        return;
      }
      final attempt = await repository.start(set.id, _attemptKey!);
      _setKey = _attemptKey = null;
      if (mounted) {
        ref.invalidate(practiceHistoryProvider);
        context.push(Routes.attempt(set.id, attempt)).ignore();
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final examMins = localDigits(context, PracticeRepository.examMinutes);

    return AuroraLearningCard(
      variant: AuroraCardVariant.elevated,
      padding: const EdgeInsets.all(AuroraSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: v3.learningProgress.surface,
                  borderRadius: BorderRadius.circular(AuroraRadius.sm),
                  border: Border.all(color: v3.learningProgress.border),
                ),
                child: Text(
                  localDigits(context, widget.index),
                  style: v3.typography.labelLarge.copyWith(
                    color: v3.learningProgress.foreground,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: AuroraSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.chapter.title, style: v3.typography.title),
                    const SizedBox(height: 2),
                    Text(widget.book.title, style: v3.typography.caption),
                  ],
                ),
              ),
              IconButton(
                tooltip: l10n.practiceStartExam(examMins),
                onPressed: () {
                  AuroraHaptics.trigger(AuroraHapticKind.selection);
                  setState(() => _showExamOverview = !_showExamOverview);
                },
                icon: Icon(
                  _showExamOverview
                      ? Icons.expand_less_rounded
                      : Icons.timer_outlined,
                  color: _showExamOverview
                      ? v3.warning.foreground
                      : v3.textSecondary,
                ),
              ),
            ],
          ),
          if (_canGenerate) ...[
            const SizedBox(height: AuroraSpace.md),
            Text(l10n.practiceFormatLabel, style: v3.typography.caption),
            const SizedBox(height: AuroraSpace.xs),
            SegmentedButton<String>(
              key: const ValueKey('practice-format'),
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: 'mcq',
                  label: Text(l10n.practiceFormatMcq),
                ),
                ButtonSegment(
                  value: 'fill_blank',
                  label: Text(l10n.practiceFormatFill),
                ),
                ButtonSegment(
                  value: 'mixed',
                  label: Text(l10n.practiceFormatMixed),
                ),
              ],
              selected: {_format},
              onSelectionChanged: _busy
                  ? null
                  : (v) => setState(() {
                      _format = v.single;
                      _setKey = _attemptKey = null; // a different set
                    }),
            ),
            const SizedBox(height: AuroraSpace.xs),
            Text(l10n.practiceGeneratedNotice, style: v3.typography.caption),
            if (!_generated) ...[
              const SizedBox(height: AuroraSpace.sm),
              FilledButton.tonalIcon(
                onPressed: _busy ? null : () => _start(generate: true),
                icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                label: Text(l10n.practiceGenerate),
              ),
            ],
          ],
          const SizedBox(height: AuroraSpace.md),
          Wrap(
            spacing: AuroraSpace.sm,
            runSpacing: AuroraSpace.sm,
            children: [
              FilledButton.icon(
                onPressed: _busy ? null : () => _start(),
                icon: _busy && !_exam && _selection == 'random'
                    ? SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          value: auroraLoadingValue(context),
                        ),
                      )
                    : const Icon(Icons.play_arrow_rounded, size: 20),
                label: Text(
                  _generated ? l10n.practiceGenerate : l10n.practiceStart,
                ),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _start(exam: true),
                icon: const Icon(Icons.timer_outlined, size: 18),
                label: Text(l10n.practiceStartExam(examMins)),
              ),
            ],
          ),
          const SizedBox(height: AuroraSpace.sm),
          Wrap(
            spacing: AuroraSpace.xs,
            runSpacing: AuroraSpace.xs,
            children: [
              ActionChip(
                avatar: Icon(
                  Icons.auto_awesome_rounded,
                  size: 16,
                  color: v3.aiContent.foreground,
                ),
                label: Text(l10n.practiceAdaptive),
                onPressed: _busy ? null : () => _start(selection: 'adaptive'),
              ),
              ActionChip(
                avatar: Icon(
                  Icons.track_changes_rounded,
                  size: 16,
                  color: v3.warning.foreground,
                ),
                label: Text(l10n.practiceWeak),
                onPressed: _busy ? null : () => _start(selection: 'weak'),
              ),
              ActionChip(
                avatar: Icon(
                  Icons.history_edu_rounded,
                  size: 16,
                  color: v3.mistake.foreground,
                ),
                label: Text(l10n.practiceMistakes),
                onPressed: _busy ? null : () => _start(selection: 'mistakes'),
              ),
            ],
          ),
          if (_showExamOverview) ...[
            const SizedBox(height: AuroraSpace.md),
            AuroraLearningCard(
              variant: AuroraCardVariant.tinted,
              tone: v3.warning,
              padding: const EdgeInsets.all(AuroraSpace.md),
              radius: AuroraRadius.md,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: AuroraSpace.xs,
                    runSpacing: AuroraSpace.xs,
                    children: [
                      AuroraBadge(
                        label: l10n.insightsExam,
                        icon: Icons.timer_rounded,
                        tone: v3.warning,
                      ),
                      AuroraBadge(
                        label: l10n.minutes(examMins),
                        icon: Icons.schedule_rounded,
                        tone: v3.learningProgress,
                      ),
                      AuroraBadge(
                        label: l10n.practiceQuestionCount(
                          localDigits(context, 10),
                        ),
                        icon: Icons.format_list_numbered_rounded,
                        tone: v3.verifiedEvidence,
                      ),
                    ],
                  ),
                  const SizedBox(height: AuroraSpace.xs),
                  Text(
                    l10n.practiceResultNote,
                    style: v3.typography.bodySmall.copyWith(
                      color: v3.textPrimary,
                    ),
                  ),
                  const SizedBox(height: AuroraSpace.xs),
                  Text(
                    l10n.practiceReviewUnanswered,
                    style: v3.typography.caption,
                  ),
                ],
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: AuroraSpace.md),
            // "No questions" (or nothing to review) is the content's state, not a failure:
            // a calm empty state, with no retry that could never succeed.
            if (_error is ApiException &&
                (_error! as ApiException).code == ApiErrorCode.notFound)
              AuroraV3EmptyState(
                icon: Icons.menu_book_outlined,
                title: l10n.practiceEmptyTitle,
                message: _selection == 'mistakes'
                    ? l10n.practiceNothingToReview
                    : l10n.practiceNoQuestions,
              )
            else
              AuroraV3ErrorState(
                title: l10n.errorTitle,
                message: describeError(l10n, _error!),
                retryLabel: l10n.retry,
                onRetry: () => _start(
                  exam: _exam,
                  selection: _selection,
                  generate: _generate,
                ),
              ),
          ],
        ],
      ),
    );
  }
}
