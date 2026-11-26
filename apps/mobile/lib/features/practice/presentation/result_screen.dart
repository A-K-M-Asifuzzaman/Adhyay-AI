import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/adhyay_card.dart';
import '../../../shared/widgets/jamdani.dart';
import '../../../shared/widgets/notices.dart';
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
    // The grading just received, else the saved one (e.g. opened from history).
    final fresh = ref.watch(attemptProvider(attemptId).select((s) => s.result));
    final result = fresh != null
        ? AsyncData(fresh)
        : ref.watch(practiceResultProvider(attemptId));
    final set = ref.watch(practiceSetProvider(assessmentId));
    return PracticePage(
      title: l10n.practiceResultTitle,
      children: [
        AsyncValueView(
          value: switch ((result, set)) {
            (AsyncData(value: final r), AsyncData(value: final s)) => AsyncData(
              (r, s),
            ),
            (AsyncError(:final error, :final stackTrace), _) ||
            (
              _,
              AsyncError(:final error, :final stackTrace),
            ) => AsyncError<(PracticeResult, PracticeSet)>(error, stackTrace),
            _ => const AsyncLoading<(PracticeResult, PracticeSet)>(),
          },
          onRetry: () => ref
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
    final p = context.palette;
    final questions = {for (final q in set.questions) q.id: q};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HeroPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                liveRegion: true,
                child: Text(
                  l10n.practiceScore(
                    localDigits(context, result.correct),
                    localDigits(context, result.total),
                  ),
                  style: text.displaySmall!.copyWith(color: p.onHero),
                  textScaler: headingScaler(context),
                ),
              ),
              const SizedBox(height: Space.md),
              DiamondTally(total: result.total, filled: result.correct),
              const SizedBox(height: Space.md),
              Text(
                l10n.practiceResultNote,
                style: text.bodyMedium!.copyWith(
                  color: p.onHero.withValues(alpha: 0.86),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        DemoNotice(l10n.practiceDemoNotice),
        const SizedBox(height: Space.lg),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= Breakpoints.wide ? 2 : 1;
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
                      child: _Item(number: i + 1, item: item, question: q),
                    ),
              ],
            );
          },
        ),
        const SizedBox(height: Space.md),
        _Again(assessmentId: assessmentId),
        const SizedBox(height: Space.sm),
        OutlinedButton(
          onPressed: () => context.go(Routes.practice),
          child: Text(l10n.practiceBack),
        ),
      ],
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({
    required this.number,
    required this.item,
    required this.question,
  });

  final int number;
  final GradedItem item;
  final PracticeQuestion question;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    String option(String? id) =>
        question.options.where((o) => o.id == id).firstOrNull?.text ?? '';
    return AdhyayCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                item.correct ? Icons.check_circle : Icons.cancel,
                color: item.correct ? p.success : p.danger,
                semanticLabel: item.correct
                    ? l10n.practiceCorrect
                    : l10n.practiceIncorrect,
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
          Text(question.prompt, style: text.titleMedium),
          const SizedBox(height: Space.sm),
          Text(
            item.selected == null
                ? l10n.practiceNotAnswered
                : l10n.practiceYourAnswer(option(item.selected)),
            style: text.bodyMedium,
          ),
          if (!item.correct)
            Text(
              l10n.practiceCorrectAnswer(option(item.correctOption)),
              style: text.bodyMedium!.copyWith(fontWeight: FontWeight.w600),
            ),
          const SizedBox(height: Space.sm),
          Text(l10n.practiceExplanation, style: text.labelMedium),
          Text(item.rationale, style: text.bodyMedium),
          for (final c in item.citations)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => context.push(Routes.practiceSource(c.id)),
                icon: const Icon(Icons.menu_book_outlined),
                label: Text(
                  l10n.practiceSource(
                    localDigits(context, c.printedPageLabel ?? c.sourcePageId),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A new attempt on the same questions.
class _Again extends ConsumerStatefulWidget {
  const _Again({required this.assessmentId});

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
      ref.invalidate(practiceHistoryProvider);
      if (mounted) {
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
