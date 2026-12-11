import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/source_credit.dart';
import '../../../design/aurora/aurora_motion.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/adhyay_card.dart';
import '../../../shared/widgets/evidence_plate.dart';
import '../../../shared/widgets/jamdani.dart';
import '../../../shared/widgets/notices.dart';
import '../../../shared/widgets/source_credit.dart';
import '../../../shared/widgets/states.dart';
import '../data/practice_repository.dart';
import 'practice_screen.dart';
import '../../../core/api/idempotency.dart';
import '../../../core/navigation/routes.dart';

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
    final text = Theme.of(context).textTheme;
    final questions = {for (final q in set.questions) q.id: q};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ScoreSummary(result: result),
        const SizedBox(height: Space.md),
        DemoNotice(l10n.practiceDemoNotice),
        const SizedBox(height: Space.lg),
        Semantics(
          header: true,
          child: Text(l10n.practiceOutcomeSummary, style: text.titleLarge),
        ),
        const SizedBox(height: Space.sm),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns =
                constraints.maxWidth >= 600 && !auroraLargeText(context)
                ? 2
                : 1;
            final width =
                (constraints.maxWidth - Space.md * (columns - 1)) / columns;
            return Wrap(
              spacing: Space.md,
              runSpacing: Space.md,
              children: [
                for (final (i, item) in result.items.indexed)
                  if (questions[item.questionId] case final q?)
                    SizedBox(
                      width: width,
                      child: _Item(
                        number: i + 1,
                        item: item,
                        question: q,
                        set: set,
                        attemptId: result.attemptId,
                      ),
                    ),
              ],
            );
          },
        ),
        const SizedBox(height: Space.md),
        _Again(key: ValueKey(result.attemptId), assessmentId: assessmentId),
        const SizedBox(height: Space.sm),
        OutlinedButton(
          onPressed: () => context.go(Routes.practice),
          child: Text(l10n.practiceBack),
        ),
      ],
    );
  }
}

class _ScoreSummary extends StatelessWidget {
  const _ScoreSummary({required this.result});

  final PracticeResult result;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    final fraction = result.fraction;
    final score = fraction == null
        ? l10n.practiceScoreUnavailable
        : l10n.practiceScore(
            localDigits(context, result.correct),
            localDigits(context, result.total),
          );
    final label = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          liveRegion: true,
          child: Text(
            score,
            style: text.headlineMedium?.copyWith(color: p.onHero),
            textScaler: headingScaler(context),
          ),
        ),
        const SizedBox(height: Space.sm),
        Text(
          l10n.practiceResultNote,
          style: text.bodyMedium?.copyWith(color: p.onHero),
        ),
        if (fraction != null) ...[
          const SizedBox(height: Space.md),
          Wrap(
            spacing: Space.md,
            runSpacing: Space.xs,
            children: [
              Text(
                '${l10n.practiceCorrect} · ${localDigits(context, result.correct)}',
                style: text.labelLarge?.copyWith(color: p.onHero),
              ),
              Text(
                '${l10n.practiceIncorrect} · ${localDigits(context, result.total - result.correct)}',
                style: text.labelLarge?.copyWith(color: p.onHero),
              ),
            ],
          ),
        ],
      ],
    );
    final duration = AuroraMotion.progress.duration(context);
    Widget ring(double value) => TweenAnimationBuilder<double>(
      tween: Tween(begin: duration == Duration.zero ? value : 0, end: value),
      duration: duration,
      curve: AuroraMotion.progress.curve(context),
      builder: (context, progress, _) => SizedBox.square(
        dimension: 82,
        child: CircularProgressIndicator(
          value: progress,
          color: p.accent,
          backgroundColor: p.onHero.withValues(alpha: .2),
          strokeWidth: 6,
        ),
      ),
    );
    final graphic = fraction == null
        ? null
        : Stack(
            alignment: Alignment.center,
            children: [
              ExcludeSemantics(child: ring(fraction)),
              Text(
                '${localDigits(context, (fraction * 100).round())}%',
                style: text.titleMedium?.copyWith(color: p.onHero),
              ),
            ],
          );
    return HeroPanel(
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (graphic == null) return label;
          if (constraints.maxWidth < 420 || auroraLargeText(context)) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                graphic,
                const SizedBox(height: Space.md),
                label,
              ],
            );
          }
          return Row(
            children: [
              graphic,
              const SizedBox(width: Space.xl),
              Expanded(child: label),
            ],
          );
        },
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({
    required this.number,
    required this.item,
    required this.question,
    required this.set,
    required this.attemptId,
  });

  final int number;
  final GradedItem item;
  final PracticeQuestion question;
  final PracticeSet set;
  final String attemptId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    String option(String? id) =>
        question.options.where((o) => o.id == id).firstOrNull?.text ?? '';
    final answered = const {'mcq', 'true_false'}.contains(item.kind)
        ? (item.selected == null ? null : option(item.selected))
        : item.given;
    final showEvidence = item.citations.every(
      (citation) =>
          evidenceCredit(citation, null) != Credit.unavailable &&
          citation.bookId == set.bookId &&
          citation.revisionId == set.revisionId,
    );
    return AdhyayCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                item.correct ? Icons.check_circle : Icons.cancel,
                color: item.correct ? p.success : p.danger,
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Text(
                  l10n.practiceQuestionLabel(localDigits(context, number)),
                  style: text.labelLarge,
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.xs),
          Text(
            item.correct ? l10n.practiceCorrect : l10n.practiceIncorrect,
            style: text.labelLarge?.copyWith(
              color: item.correct ? p.success : p.danger,
            ),
          ),
          const SizedBox(height: Space.xs),
          Text(question.prompt, style: text.titleMedium),
          const SizedBox(height: Space.sm),
          Text(
            answered == null
                ? l10n.practiceNotAnswered
                : l10n.practiceYourAnswer(answered),
            style: text.bodyMedium,
          ),
          if (!item.correct)
            Text(
              l10n.practiceCorrectAnswer(
                const {'mcq', 'true_false'}.contains(item.kind)
                    ? option(item.correctOption)
                    : item.expected ?? '',
              ),
              style: text.bodyMedium!.copyWith(fontWeight: FontWeight.w600),
            ),
          const SizedBox(height: Space.sm),
          if (!showEvidence)
            const SourceUnavailable()
          else ...[
            Text(l10n.practiceExplanation, style: text.labelLarge),
            Text(item.rationale, style: readingStyle(p)),
            if (item.citations.isNotEmpty) ...[
              const SizedBox(height: Space.md),
              Text(l10n.practiceEvidenceTitle, style: text.labelLarge),
            ],
            for (final (index, citation) in item.citations.indexed)
              Padding(
                padding: const EdgeInsets.only(top: Space.sm),
                child: EvidencePlate(
                  number: index + 1,
                  citation: citation,
                  onOpen: () => context.push(
                    Routes.practiceSource(citation.id, attemptId: attemptId),
                  ),
                  openLabel: switch (citation.printedPageLabel ??
                      (citation.pdfPageIndex == null
                          ? null
                          : citation.pdfPageIndex! + 1)) {
                    final page? => l10n.practiceSource(
                      localDigits(context, page),
                    ),
                    _ => null,
                  },
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// A new attempt on the same questions.
class _Again extends ConsumerStatefulWidget {
  const _Again({super.key, required this.assessmentId});

  final String assessmentId;

  @override
  ConsumerState<_Again> createState() => _AgainState();
}

class _AgainState extends ConsumerState<_Again> {
  bool _busy = false;
  Object? _error;
  String? _key;

  Future<void> _go() async {
    final repository = ref.read(practiceRepositoryProvider);
    if (repository == null || _busy) return;
    _key ??= newIdempotencyKey('attempt');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final attempt = await repository.start(widget.assessmentId, _key!);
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
        if (_error case final error?)
          Text(
            describeError(l10n, error),
            style: Theme.of(
              context,
            ).textTheme.bodyMedium!.copyWith(color: context.palette.danger),
          ),
        FilledButton.icon(
          onPressed: _busy ? null : _go,
          icon: const Icon(Icons.replay),
          label: Text(l10n.practiceAgain),
        ),
      ],
    );
  }
}
