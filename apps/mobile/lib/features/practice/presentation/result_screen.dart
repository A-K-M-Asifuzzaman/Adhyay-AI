import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/api/idempotency.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/source_credit.dart';
import '../../../core/navigation/routes.dart';
import '../../../design/aurora/aurora_motion.dart';
import '../../../design/aurora/aurora_v3_components.dart';
import '../../../design/aurora/aurora_v3_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/evidence_plate.dart';
import '../../../shared/widgets/notices.dart';
import '../../../shared/widgets/source_credit.dart';
import '../../../shared/widgets/states.dart';
import '../data/practice_repository.dart';
import 'practice_screen.dart';

/// The server's grading of one attempt, with each answer's explanation and source page.
class ResultScreen extends ConsumerWidget {
  const ResultScreen({
    super.key,
    required this.assessmentId,
    required this.attemptId,
  });

  final String assessmentId;
  final String attemptId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final result = ref
        .watch(practiceResultProvider(attemptId))
        .withoutRetainedData;
    final set = ref
        .watch(practiceSetProvider(assessmentId))
        .withoutRetainedData;
    final attempt = ref
        .watch(practiceAttemptProvider(attemptId))
        .withoutRetainedData;
    return PracticePage(
      title: l10n.practiceResultTitle,
      children: [
        AsyncValueView(
          error: practiceAccessProblem,
          value: switch ((result, set, attempt)) {
            (
              AsyncData(value: final r),
              AsyncData(value: final s),
              AsyncData(value: final a),
            )
                when a.submitted && a.assessmentId == s.id =>
              AsyncData((r, s)),
            (AsyncError(:final error, :final stackTrace), _, _) ||
            (_, AsyncError(:final error, :final stackTrace), _) ||
            (
              _,
              _,
              AsyncError(:final error, :final stackTrace),
            ) => AsyncError<(PracticeResult, PracticeSet)>(error, stackTrace),
            (AsyncData(), AsyncData(), AsyncData()) =>
              AsyncError<(PracticeResult, PracticeSet)>(
                const ApiException(ApiErrorCode.notFound),
                StackTrace.current,
              ),
            _ => const AsyncLoading<(PracticeResult, PracticeSet)>(),
          },
          onRetry: () => ref
            ..invalidate(practiceAttemptProvider(attemptId))
            ..invalidate(practiceResultProvider(attemptId))
            ..invalidate(practiceSetProvider(assessmentId)),
          data: (value) => _Result(
            result: value.$1,
            set: value.$2,
            assessmentId: assessmentId,
          ),
        ),
      ],
    );
  }
}

class _Result extends StatelessWidget {
  const _Result({
    required this.result,
    required this.set,
    required this.assessmentId,
  });

  final PracticeResult result;
  final PracticeSet set;
  final String assessmentId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final questions = {for (final q in set.questions) q.id: q};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ScoreSummary(result: result, isExam: set.timeLimitSeconds != null),
        const SizedBox(height: AuroraSpace.md),
        DemoNotice(practiceNotice(l10n, aiGenerated: set.aiGenerated)),
        const SizedBox(height: AuroraSpace.xl),
        Semantics(
          header: true,
          child: Text(
            l10n.practiceOutcomeSummary,
            style: v3.typography.titleLarge,
          ),
        ),
        const SizedBox(height: AuroraSpace.sm),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns =
                constraints.maxWidth >= 600 && !auroraLargeText(context)
                ? 2
                : 1;
            final width =
                (constraints.maxWidth - AuroraSpace.md * (columns - 1)) /
                columns;
            return Wrap(
              spacing: AuroraSpace.md,
              runSpacing: AuroraSpace.md,
              children: [
                for (final (i, item) in result.items.indexed)
                  if (questions[item.questionId] case final q?)
                    SizedBox(
                      width: width,
                      child: _Item(
                        number: i + 1,
                        question: q,
                        item: item,
                        set: set,
                        attemptId: result.attemptId,
                      ),
                    ),
              ],
            );
          },
        ),
        const SizedBox(height: AuroraSpace.xl),
        _Again(assessmentId: assessmentId),
      ],
    );
  }
}

class _ScoreSummary extends StatelessWidget {
  const _ScoreSummary({required this.result, required this.isExam});

  final PracticeResult result;
  final bool isExam;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final fraction = result.fraction;
    final unanswered = result.items.where((i) {
      final hasOption = i.selected != null && i.selected!.isNotEmpty;
      final hasTyped = i.given != null && i.given!.trim().isNotEmpty;
      return !hasOption && !hasTyped;
    }).length;
    final incorrect = (result.total - result.correct - unanswered).clamp(
      0,
      result.total,
    );
    final ringTone = fraction == null
        ? v3.learningProgress
        : fraction >= 0.7
        ? v3.correct
        : fraction >= 0.45
        ? v3.warning
        : v3.mistake;
    final pctLabel = fraction == null
        ? null
        : '${localDigits(context, (fraction * 100).round())}%';
    final scoreHeadline = fraction == null
        ? l10n.practiceScoreUnavailable
        : l10n.practiceScore(
            localDigits(context, result.correct),
            localDigits(context, result.total),
          );

    return AuroraLearningCard(
      variant: AuroraCardVariant.hero,
      padding: const EdgeInsets.all(AuroraSpace.xl),
      radius: AuroraRadius.xl,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Zero-question results must render no score ring or CircularProgressIndicator.
              if (fraction != null) ...[
                AuroraV3ProgressRing(
                  value: fraction,
                  label: scoreHeadline,
                  centerLabel: pctLabel,
                  size: 76,
                  strokeWidth: 7,
                  tone: ringTone,
                  onHero: true,
                ),
                const SizedBox(width: AuroraSpace.lg),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AuroraBadge(
                      label: isExam ? l10n.insightsExam : l10n.insightsPractice,
                      icon: isExam
                          ? Icons.timer_rounded
                          : Icons.fact_check_rounded,
                      onHero: true,
                    ),
                    const SizedBox(height: AuroraSpace.xs),
                    Semantics(
                      header: true,
                      child: Text(
                        scoreHeadline,
                        style: v3.typography.headline.copyWith(
                          color: v3.heroText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AuroraSpace.sm),
          Text(
            l10n.practiceResultNote,
            style: v3.typography.body.copyWith(color: v3.heroMuted),
          ),
          if (fraction != null) ...[
            const SizedBox(height: AuroraSpace.md),
            Wrap(
              spacing: AuroraSpace.xs,
              runSpacing: AuroraSpace.xs,
              children: [
                AuroraBreakdownPill(
                  icon: Icons.check_circle_rounded,
                  label:
                      '${l10n.practiceCorrect} · ${localDigits(context, result.correct)}',
                  tone: v3.correct,
                  onHero: true,
                ),
                AuroraBreakdownPill(
                  icon: Icons.cancel_rounded,
                  label:
                      '${l10n.practiceIncorrect} · ${localDigits(context, incorrect)}',
                  tone: v3.mistake,
                  onHero: true,
                ),
                if (unanswered > 0)
                  AuroraBreakdownPill(
                    icon: Icons.remove_circle_outline_rounded,
                    label:
                        '${l10n.practiceUnanswered} · ${localDigits(context, unanswered)}',
                    tone: v3.warning,
                    onHero: true,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Item extends ConsumerWidget {
  const _Item({
    required this.number,
    required this.question,
    required this.item,
    required this.set,
    required this.attemptId,
  });

  final int number;
  final PracticeQuestion question;
  final GradedItem item;
  final PracticeSet set;
  final String attemptId;

  String? _optionText(String? id) {
    if (id == null) return null;
    for (final o in question.options) {
      if (o.id == id) return o.text;
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final chosen = question.typed
        ? (item.given?.trim().isEmpty ?? true ? null : item.given!.trim())
        : _optionText(item.selected);
    final expected = question.typed
        ? item.expected
        : _optionText(item.correctOption);
    final unanswered = chosen == null;
    final tone = item.correct
        ? v3.correct
        : unanswered
        ? v3.warning
        : v3.mistake;
    final statusIcon = item.correct
        ? Icons.check_circle_rounded
        : unanswered
        ? Icons.help_outline_rounded
        : Icons.cancel_rounded;
    final statusText = item.correct
        ? l10n.practiceCorrect
        : unanswered
        ? l10n.practiceUnanswered
        : l10n.practiceIncorrect;

    final showEvidence = item.citations.every(
      (citation) =>
          evidenceCredit(citation, null) != Credit.unavailable &&
          citation.bookId == set.bookId &&
          citation.revisionId == set.revisionId,
    );

    return AuroraLearningCard(
      variant: AuroraCardVariant.elevated,
      padding: EdgeInsets.zero,
      radius: AuroraRadius.lg,
      child: Container(
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: tone.accent, width: 4)),
        ),
        padding: const EdgeInsets.all(AuroraSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: AuroraSpace.xs,
              runSpacing: AuroraSpace.xs,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  l10n.practiceQuestionLabel(localDigits(context, number)),
                  style: v3.typography.titleSmall,
                ),
                AuroraBadge(label: statusText, icon: statusIcon, tone: tone),
              ],
            ),
            const SizedBox(height: AuroraSpace.sm),
            SelectionArea(
              child: Text(
                question.prompt,
                style: v3.typography.title.copyWith(height: 1.38),
              ),
            ),
            const SizedBox(height: AuroraSpace.md),
            Container(
              padding: const EdgeInsets.all(AuroraSpace.sm),
              decoration: BoxDecoration(
                color: tone.surface.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(AuroraRadius.sm),
                border: Border.all(color: tone.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    chosen == null
                        ? l10n.practiceNotAnswered
                        : l10n.practiceYourAnswer(chosen),
                    style: v3.typography.body.copyWith(
                      color: v3.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (!item.correct && expected != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      l10n.practiceCorrectAnswer(expected),
                      style: v3.typography.body.copyWith(
                        color: v3.correct.foreground,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AuroraSpace.md),
            if (!showEvidence)
              const SourceUnavailable()
            else ...[
              if (item.rationale.trim().isNotEmpty) ...[
                Text(
                  l10n.practiceExplanation,
                  style: v3.typography.labelLarge.copyWith(
                    color: v3.textSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                SelectionArea(
                  child: Text(
                    item.rationale,
                    style: readingStyle(context.palette),
                  ),
                ),
              ],
              if (item.citations.isNotEmpty) ...[
                const SizedBox(height: AuroraSpace.md),
                Divider(color: v3.divider, height: 1),
                const SizedBox(height: AuroraSpace.sm),
                Text(
                  l10n.practiceEvidenceTitle,
                  style: v3.typography.labelLarge.copyWith(
                    color: v3.verifiedEvidence.foreground,
                  ),
                ),
                const SizedBox(height: AuroraSpace.xs),
                for (final (ci, citation) in item.citations.indexed) ...[
                  if (ci > 0) const SizedBox(height: AuroraSpace.xs),
                  EvidencePlate(
                    number: ci + 1,
                    citation: citation,
                    onOpen: () => context.push(
                      Routes.practiceSource(citation.id, attemptId: attemptId),
                    ),
                    openLabel: switch (citation.printedPageLabel ??
                        (citation.pdfPageIndex == null
                            ? null
                            : localDigits(
                                context,
                                citation.pdfPageIndex! + 1,
                              ))) {
                      final page? => l10n.practiceSource(page),
                      null => null,
                    },
                  ),
                ],
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _Again extends ConsumerStatefulWidget {
  const _Again({required this.assessmentId});

  final String assessmentId;

  @override
  ConsumerState<_Again> createState() => _AgainState();
}

class _AgainState extends ConsumerState<_Again> {
  bool _busy = false;
  Object? _error;
  String? _attemptKey;

  Future<void> _retry() async {
    final repository = ref.read(practiceRepositoryProvider);
    if (repository == null || _busy) return;
    _attemptKey ??= newIdempotencyKey('attempt');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final attempt = await repository.start(widget.assessmentId, _attemptKey!);
      _attemptKey = null;
      if (mounted) {
        ref.invalidate(practiceHistoryProvider);
        context.pushReplacement(Routes.attempt(widget.assessmentId, attempt));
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: AuroraSpace.sm,
          runSpacing: AuroraSpace.sm,
          children: [
            FilledButton.icon(
              onPressed: _busy ? null : _retry,
              icon: _busy
                  ? SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        value: auroraLoadingValue(context),
                      ),
                    )
                  : const Icon(Icons.replay_rounded, size: 18),
              label: Text(l10n.practiceAgain),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => context.go(Routes.practice),
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: Text(l10n.practiceBack),
            ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: AuroraSpace.md),
          AuroraV3ErrorState(
            title: l10n.errorTitle,
            message: describeError(l10n, _error!),
            retryLabel: l10n.retry,
            onRetry: _retry,
          ),
        ],
      ],
    );
  }
}
