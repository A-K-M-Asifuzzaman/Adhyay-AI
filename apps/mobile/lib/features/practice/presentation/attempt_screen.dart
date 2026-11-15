import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/adhyay_card.dart';
import '../../../shared/widgets/states.dart';
import '../data/practice_repository.dart';
import 'practice_screen.dart';
import '../../../core/navigation/routes.dart';

/// Answering one attempt: one question at a time, a review of what is unanswered, and a
/// confirmed submission. Nothing here decides a score; the server grades the submission.
class AttemptScreen extends ConsumerWidget {
  const AttemptScreen({
    super.key,
    required this.assessmentId,
    required this.attemptId,
  });

  final String assessmentId;
  final String attemptId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    ref.listen(attemptProvider(attemptId).select((s) => s.result), (_, result) {
      if (result != null) {
        context.pushReplacement(Routes.practiceResult(assessmentId, attemptId));
      }
    });
    return PracticePage(
      title: l10n.practiceTitle,
      children: [
        AsyncValueView(
          value: ref.watch(practiceSetProvider(assessmentId)),
          onRetry: () => ref.invalidate(practiceSetProvider(assessmentId)),
          data: (set) => set.questions.isEmpty
              ? EmptyState(
                  icon: Icons.quiz_outlined,
                  title: l10n.practiceNoQuestions,
                  body: l10n.practiceDemoNotice,
                )
              : _Attempt(set: set, attemptId: attemptId),
        ),
      ],
    );
  }
}

class _Attempt extends ConsumerWidget {
  const _Attempt({required this.set, required this.attemptId});

  final PracticeSet set;
  final String attemptId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(attemptProvider(attemptId));
    final controller = ref.read(attemptProvider(attemptId).notifier);
    return LayoutBuilder(
      builder: (context, constraints) {
        // Wide: the review is a live navigator beside the question, always visible.
        if (constraints.maxWidth >= Breakpoints.wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _Question(
                  set: set,
                  state: state,
                  controller: controller,
                  navigatorBeside: true,
                ),
              ),
              const SizedBox(width: Space.xxl),
              SizedBox(
                width: Breakpoints.asideColumn,
                child: AdhyayCard(
                  emphasis: true,
                  child: _Review(
                    set: set,
                    state: state,
                    controller: controller,
                    beside: true,
                  ),
                ),
              ),
            ],
          );
        }
        return state.reviewing
            ? _Review(set: set, state: state, controller: controller)
            : _Question(set: set, state: state, controller: controller);
      },
    );
  }
}

class _Question extends StatelessWidget {
  const _Question({
    required this.set,
    required this.state,
    required this.controller,
    this.navigatorBeside = false,
  });

  /// The review is already on screen beside the question: no "Review answers" step.
  final bool navigatorBeside;

  final PracticeSet set;
  final AttemptState state;
  final AttemptController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final total = set.questions.length;
    final index = state.index.clamp(0, total - 1);
    final q = set.questions[index];
    final last = index == total - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            l10n.practiceQuestionCounter(
              localDigits(context, index + 1),
              localDigits(context, total),
            ),
            style: text.labelLarge,
          ),
        ),
        const SizedBox(height: Space.xs),
        LinearProgressIndicator(
          value: (index + 1) / total,
          semanticsLabel: l10n.practiceQuestionCounter(
            localDigits(context, index + 1),
            localDigits(context, total),
          ),
        ),
        const SizedBox(height: Space.lg),
        Text(q.prompt, style: text.titleMedium),
        const SizedBox(height: Space.md),
        RadioGroup<String>(
          groupValue: state.answers[q.id],
          onChanged: (option) {
            if (option != null) controller.choose(q.id, option);
          },
          child: Column(
            children: [
              for (final o in q.options)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.sm),
                  child: AdhyayCard(
                    padding: EdgeInsets.zero,
                    // The chosen option is the one outlined and tinted, not only its dot.
                    emphasis: state.answers[q.id] == o.id,
                    color: state.answers[q.id] == o.id
                        ? context.palette.actionSoft
                        : null,
                    child: RadioListTile<String>(
                      value: o.id,
                      title: Text(o.text, style: text.bodyLarge),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          alignment: WrapAlignment.spaceBetween,
          children: [
            OutlinedButton.icon(
              onPressed: index == 0 ? null : () => controller.goTo(index - 1),
              icon: const Icon(Icons.chevron_left),
              label: Text(l10n.practicePrevious),
            ),
            if (last && !navigatorBeside)
              FilledButton.icon(
                onPressed: controller.review,
                icon: const Icon(Icons.fact_check_outlined),
                label: Text(l10n.practiceReview),
              )
            else if (!last)
              FilledButton.icon(
                onPressed: () => controller.goTo(index + 1),
                icon: const Icon(Icons.chevron_right),
                label: Text(l10n.practiceNext),
              ),
          ],
        ),
        if (!last && !navigatorBeside) ...[
          const SizedBox(height: Space.sm),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: controller.review,
              child: Text(l10n.practiceReview),
            ),
          ),
        ],
      ],
    );
  }
}

class _Review extends StatelessWidget {
  const _Review({
    required this.set,
    required this.state,
    required this.controller,
    this.beside = false,
  });

  /// Shown beside the question (wide layout): no way "back", it never left.
  final bool beside;

  final PracticeSet set;
  final AttemptState state;
  final AttemptController controller;

  Future<void> _confirm(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final total = set.questions.length;
    final answered = set.questions
        .where((q) => state.answers.containsKey(q.id))
        .length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        // At large text the whole dialog scrolls, title and buttons included.
        scrollable: true,
        title: Text(l10n.practiceConfirmTitle),
        content: Text(
          answered == total
              ? l10n.practiceConfirmAll(localDigits(context, total))
              : l10n.practiceConfirmUnanswered(
                  localDigits(context, answered),
                  localDigits(context, total),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.practiceCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.practiceSubmit),
          ),
        ],
      ),
    );
    if (ok == true) await controller.submit();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    final total = set.questions.length;
    final answered = set.questions
        .where((q) => state.answers.containsKey(q.id))
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l10n.practiceReviewTitle, style: text.titleLarge),
        ),
        Text(
          l10n.practiceAnsweredCount(
            localDigits(context, answered),
            localDigits(context, total),
          ),
          style: text.bodyMedium,
        ),
        const SizedBox(height: Space.md),
        for (final (i, q) in set.questions.indexed)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: Space.xs),
            // Beside the question, the one on screen is marked.
            selected: beside && i == state.index,
            selectedTileColor: p.actionSoft,
            selectedColor: p.textPrimary,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Radii.control),
            ),
            leading: Icon(
              state.answers.containsKey(q.id)
                  ? Icons.check_circle_outline
                  : Icons.error_outline,
              color: state.answers.containsKey(q.id) ? p.success : p.danger,
            ),
            title: Text(
              l10n.practiceQuestionLabel(localDigits(context, i + 1)),
            ),
            subtitle: Text(
              '${state.answers.containsKey(q.id) ? l10n.practiceAnswered : l10n.practiceUnanswered} · ${q.prompt}',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: state.submitting ? null : () => controller.goTo(i),
          ),
        if (state.error case final error?) ...[
          const SizedBox(height: Space.md),
          Semantics(
            liveRegion: true,
            child: Text(
              describeError(l10n, error),
              style: text.bodyMedium!.copyWith(color: p.danger),
            ),
          ),
        ],
        const SizedBox(height: Space.lg),
        FilledButton.icon(
          onPressed: state.submitting ? null : () => _confirm(context),
          icon: state.submitting
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.send),
          label: Text(state.error == null ? l10n.practiceSubmit : l10n.retry),
        ),
        if (!beside) ...[
          const SizedBox(height: Space.sm),
          OutlinedButton(
            onPressed: state.submitting
                ? null
                : () => controller.goTo(state.index),
            child: Text(l10n.practiceBackToQuestions),
          ),
        ],
      ],
    );
  }
}
