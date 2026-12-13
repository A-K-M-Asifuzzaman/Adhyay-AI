import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/navigation/routes.dart';
import '../../../design/aurora/aurora_motion.dart';
import '../../../design/aurora/aurora_v3_components.dart';
import '../../../design/aurora/aurora_v3_motion.dart';
import '../../../design/aurora/aurora_v3_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/notices.dart';
import '../../../shared/widgets/states.dart';
import '../data/practice_repository.dart';
import 'practice_screen.dart';

/// Answering one attempt: one question at a time, a review of what is unanswered, and a
/// confirmed submission. Nothing here decides a score; the server grades the submission.
class AttemptScreen extends ConsumerStatefulWidget {
  const AttemptScreen({
    super.key,
    required this.assessmentId,
    required this.attemptId,
  });

  final String assessmentId;
  final String attemptId;

  @override
  ConsumerState<AttemptScreen> createState() => _AttemptScreenState();
}

class _AttemptScreenState extends ConsumerState<AttemptScreen> {
  final _scroll = ScrollController();

  /// When this attempt was opened here: a timed exam counts down from it (the server
  /// enforces its own deadline from the attempt's creation, with a short grace).
  final _opened = DateTime.now();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _openResult() {
    if (mounted &&
        TickerMode.valuesOf(context).enabled &&
        ModalRoute.isCurrentOf(context) == true) {
      context.pushReplacement(
        Routes.practiceResult(widget.assessmentId, widget.attemptId),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = attemptProvider(widget.attemptId);
    ref.listen(provider.select((s) => s.result), (_, result) {
      if (result != null) _openResult();
    });
    ref.listen(provider.select((s) => (s.index, s.reviewing)), (_, _) {
      if (_scroll.hasClients) _scroll.jumpTo(0);
    });
    return PracticePage(
      title: AppLocalizations.of(context).practiceTitle,
      controller: _scroll,
      children: [Consumer(builder: _buildContent)],
    );
  }

  Widget _buildContent(BuildContext context, WidgetRef ref, Widget? child) {
    final l10n = AppLocalizations.of(context);
    final attemptId = widget.attemptId;
    final assessmentId = widget.assessmentId;
    final attempt = ref
        .watch(practiceAttemptProvider(attemptId))
        .withoutRetainedData;
    final set = ref
        .watch(practiceSetProvider(assessmentId))
        .withoutRetainedData;
    final matching = attempt.asData?.value.assessmentId == assessmentId;
    if (matching && attempt.asData!.value.submitted && set.asData != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openResult());
    }
    final available = switch ((attempt, set)) {
      (AsyncError(:final error, :final stackTrace), _) ||
      (
        _,
        AsyncError(:final error, :final stackTrace),
      ) => AsyncError<PracticeSet>(error, stackTrace),
      (AsyncData(), AsyncData()) when !matching => AsyncError<PracticeSet>(
        const ApiException(ApiErrorCode.notFound),
        StackTrace.current,
      ),
      (AsyncData(), AsyncData()) when !attempt.asData!.value.submitted => set,
      _ => const AsyncLoading<PracticeSet>(),
    };
    return AsyncValueView(
      value: available,
      error: practiceAccessProblem,
      onRetry: () => ref
        ..invalidate(practiceAttemptProvider(attemptId))
        ..invalidate(practiceSetProvider(assessmentId)),
      data: (set) => set.questions.isEmpty
          ? AuroraV3EmptyState(
              icon: Icons.quiz_outlined,
              title: l10n.practiceNoQuestions,
              message: l10n.practiceDemoNotice,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (set.aiGenerated) ...[
                  DemoNotice(practiceNotice(l10n, aiGenerated: true)),
                  const SizedBox(height: AuroraSpace.md),
                ],
                _Attempt(
                  set: set,
                  attemptId: attemptId,
                  clock: set.timeLimitSeconds == null
                      ? null
                      : ExamClock(
                          // A margin so the automatic submission arrives in time.
                          deadline: _opened.add(
                            Duration(seconds: set.timeLimitSeconds! - 15),
                          ),
                          onExpired: () => ref
                              .read(attemptProvider(attemptId).notifier)
                              .submit(kinds: kindsOf(set)),
                        ),
                ),
              ],
            ),
    );
  }
}

/// Maps typed questions to their wire kind for server submission.
Map<String, String> kindsOf(PracticeSet set) => {
  for (final q in set.questions)
    if (q.typed) q.id: q.kind,
};

String _kindLabel(AppLocalizations l10n, String kind) => switch (kind) {
  'true_false' => l10n.kindTrueFalse,
  'numeric' => l10n.kindNumeric,
  'fill_blank' => l10n.kindFill,
  'short_answer' => l10n.kindShort,
  _ => l10n.kindMcq,
};

IconData _kindIcon(String kind) => switch (kind) {
  'true_false' => Icons.flaky_rounded,
  'numeric' => Icons.calculate_outlined,
  'fill_blank' => Icons.short_text_rounded,
  'short_answer' => Icons.edit_note_rounded,
  _ => Icons.radio_button_checked_rounded,
};

class _Attempt extends ConsumerWidget {
  const _Attempt({required this.set, required this.attemptId, this.clock});

  final PracticeSet set;
  final String attemptId;
  final Widget? clock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(attemptProvider(attemptId));
    final controller = ref.read(attemptProvider(attemptId).notifier);
    final wide =
        MediaQuery.sizeOf(context).width >= Breakpoints.wide &&
        !auroraLargeText(context);

    if (wide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 6,
            child: _Question(
              set: set,
              state: state,
              controller: controller,
              clock: clock,
              showReviewButton: false,
            ),
          ),
          const SizedBox(width: AuroraSpace.lg),
          Expanded(
            flex: 4,
            child: _Review(
              set: set,
              attemptId: attemptId,
              state: state,
              controller: controller,
              aside: true,
            ),
          ),
        ],
      );
    }

    if (state.reviewing) {
      return _Review(
        set: set,
        attemptId: attemptId,
        state: state,
        controller: controller,
        clock: clock,
        aside: false,
      );
    }
    return _Question(
      set: set,
      state: state,
      controller: controller,
      clock: clock,
      showReviewButton: true,
    );
  }
}

class _Question extends StatelessWidget {
  const _Question({
    required this.set,
    required this.state,
    required this.controller,
    required this.showReviewButton,
    this.clock,
  });

  final PracticeSet set;
  final AttemptState state;
  final AttemptController controller;
  final bool showReviewButton;
  final Widget? clock;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final index = state.index.clamp(0, set.questions.length - 1);
    final question = set.questions[index];
    final selected = state.answers[question.id];
    final answered = state.answers.values
        .where((v) => v.trim().isNotEmpty)
        .length;
    final total = set.questions.length;
    final isExam = set.timeLimitSeconds != null;
    final last = index == total - 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuroraLearningCard(
          variant: AuroraCardVariant.outlined,
          padding: const EdgeInsets.all(AuroraSpace.md),
          radius: AuroraRadius.lg,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: AuroraSpace.xs,
                runSpacing: AuroraSpace.xs,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Wrap(
                    spacing: AuroraSpace.xs,
                    runSpacing: AuroraSpace.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      AuroraBadge(
                        label: isExam
                            ? l10n.insightsExam
                            : l10n.practiceWorkspace,
                        icon: isExam
                            ? Icons.timer_outlined
                            : Icons.school_outlined,
                        tone: isExam ? v3.warning : v3.learningProgress,
                      ),
                      AuroraBadge(
                        label: _kindLabel(l10n, question.kind),
                        icon: _kindIcon(question.kind),
                        tone: v3.aiContent,
                      ),
                    ],
                  ),
                  ?clock,
                ],
              ),
              const SizedBox(height: AuroraSpace.sm),
              AuroraReadingProgressBar(
                progress: (index + 1) / total,
                label: l10n.practiceQuestionCounter(
                  localDigits(context, index + 1),
                  localDigits(context, total),
                ),
                trailingLabel:
                    '${localDigits(context, answered)} / ${localDigits(context, total)}',
                tone: isExam ? v3.warning : v3.learningProgress,
                height: 7,
              ),
            ],
          ),
        ),
        const SizedBox(height: AuroraSpace.md),
        AuroraLearningCard(
          variant: AuroraCardVariant.elevated,
          padding: const EdgeInsets.all(AuroraSpace.xl),
          radius: AuroraRadius.xl,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SelectionArea(
                child: Text(
                  question.prompt,
                  style: v3.typography.headline.copyWith(
                    color: v3.textPrimary,
                    height: 1.38,
                  ),
                ),
              ),
              const SizedBox(height: AuroraSpace.lg),
              if (question.typed)
                _TypedAnswer(
                  key: ValueKey(question.id),
                  question: question,
                  initial: selected ?? '',
                  enabled: !state.submitting,
                  onChanged: (value) => controller.choose(question.id, value),
                )
              else
                RadioGroup<String>(
                  groupValue: selected,
                  onChanged: state.submitting
                      ? (_) {}
                      : (value) {
                          if (value != null) {
                            AuroraHaptics.trigger(AuroraHapticKind.selection);
                            controller.choose(question.id, value);
                          }
                        },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, option) in question.options.indexed) ...[
                        if (i > 0) const SizedBox(height: AuroraSpace.sm),
                        _OptionTile(
                          option: option,
                          index: i,
                          selected: selected == option.id,
                          isTrueFalse: question.kind == 'true_false',
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AuroraSpace.lg),
        Wrap(
          spacing: AuroraSpace.sm,
          runSpacing: AuroraSpace.sm,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: index > 0 && !state.submitting
                  ? () => controller.goTo(index - 1)
                  : null,
              icon: const Icon(Icons.chevron_left_rounded, size: 20),
              label: Text(l10n.practicePrevious),
            ),
            if (!last)
              FilledButton.icon(
                onPressed: state.submitting
                    ? null
                    : () => controller.goTo(index + 1),
                icon: const Icon(Icons.chevron_right_rounded, size: 20),
                label: Text(l10n.practiceNext),
              )
            else if (showReviewButton)
              FilledButton.icon(
                onPressed: state.submitting ? null : controller.review,
                icon: const Icon(Icons.fact_check_outlined, size: 18),
                label: Text(l10n.practiceReview),
              ),
          ],
        ),
        if (showReviewButton && !last) ...[
          const SizedBox(height: AuroraSpace.sm),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: state.submitting ? null : controller.review,
              icon: const Icon(Icons.grid_view_rounded, size: 18),
              label: Text(l10n.practiceReview),
            ),
          ),
        ],
      ],
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.option,
    required this.index,
    required this.selected,
    required this.isTrueFalse,
  });

  final ({String id, String text}) option;
  final int index;
  final bool selected;
  final bool isTrueFalse;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final duration = AuroraV3Motion.resolve(context, AuroraV3Motion.fast);
    final letter = String.fromCharCode(65 + (index % 26));
    final radius = BorderRadius.circular(AuroraRadius.md);
    return AnimatedContainer(
      duration: duration,
      curve: AuroraV3Motion.easeOut,
      decoration: BoxDecoration(
        color: selected ? v3.learningProgress.surface : v3.surface,
        borderRadius: radius,
        border: Border.all(
          color: selected ? v3.learningProgress.accent : v3.borderSubtle,
          width: selected ? 1.75 : 1,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: RadioListTile<String>(
          value: option.id,
          selected: selected,
          activeColor: v3.learningProgress.foreground,
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AuroraSpace.sm,
            vertical: 6,
          ),
          secondary: isTrueFalse
              ? null
              : ExcludeSemantics(
                  child: Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected
                          ? v3.learningProgress.accent
                          : v3.surfaceSubtle,
                      borderRadius: BorderRadius.circular(AuroraRadius.xs),
                    ),
                    child: Text(
                      letter,
                      style: v3.typography.caption.copyWith(
                        color: selected
                            ? AuroraPalette.deepForest
                            : v3.textSecondary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
          title: Text(
            option.text,
            style: v3.typography.bodyLarge.copyWith(
              color: v3.textPrimary,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}

class _Review extends ConsumerWidget {
  const _Review({
    required this.set,
    required this.attemptId,
    required this.state,
    required this.controller,
    required this.aside,
    this.clock,
  });

  final PracticeSet set;
  final String attemptId;
  final AttemptState state;
  final AttemptController controller;
  final bool aside;
  final Widget? clock;

  Future<void> _confirmAndSubmit(
    BuildContext context,
    WidgetRef ref,
    int answered,
  ) async {
    final l10n = AppLocalizations.of(context);
    final total = set.questions.length;
    // No dialog animation so confirmation unmounts immediately on tap and
    // revocation checks stay deterministic.
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: AnimationStyle.noAnimation,
      builder: (dialogContext) => Consumer(
        builder: (context, ref, _) {
          final setAccess = ref
              .watch(practiceSetProvider(set.id))
              .withoutRetainedData;
          final attempt = ref
              .watch(practiceAttemptProvider(attemptId))
              .withoutRetainedData
              .asData
              ?.value;
          final permitted =
              setAccess.asData != null &&
              attempt?.assessmentId == set.id &&
              attempt?.submitted == false;
          return AlertDialog(
            scrollable: true,
            title: Text(l10n.practiceConfirmTitle),
            content: Text(
              !permitted
                  ? l10n.practiceHistoryUnavailable
                  : answered < total
                  ? l10n.practiceConfirmUnanswered(
                      localDigits(context, answered),
                      localDigits(context, total),
                    )
                  : l10n.practiceConfirmAll(localDigits(context, total)),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(l10n.practiceCancel),
              ),
              FilledButton(
                onPressed: permitted
                    ? () => Navigator.of(dialogContext).pop(true)
                    : null,
                child: Text(l10n.practiceSubmit),
              ),
            ],
          );
        },
      ),
    );
    if (confirmed != true ||
        !context.mounted ||
        !TickerMode.valuesOf(context).enabled ||
        ModalRoute.isCurrentOf(context) != true) {
      return;
    }
    final attempt = ref
        .read(practiceAttemptProvider(attemptId))
        .withoutRetainedData
        .asData
        ?.value;
    final authorized = ref
        .read(practiceSetProvider(set.id))
        .withoutRetainedData
        .asData;
    if (authorized != null &&
        attempt?.assessmentId == set.id &&
        attempt?.submitted == false) {
      await controller.submit(kinds: kindsOf(set));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final answered = set.questions
        .where((q) => (state.answers[q.id] ?? '').trim().isNotEmpty)
        .length;
    final total = set.questions.length;
    final progress = total == 0 ? 0.0 : answered / total;

    return AuroraLearningCard(
      variant: AuroraCardVariant.elevated,
      padding: const EdgeInsets.all(AuroraSpace.lg),
      radius: AuroraRadius.xl,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: AuroraSpace.xs,
            runSpacing: AuroraSpace.xs,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                header: true,
                child: Text(
                  aside ? l10n.practiceQuestionMap : l10n.practiceReviewTitle,
                  style: v3.typography.titleLarge,
                ),
              ),
              ?clock,
            ],
          ),
          const SizedBox(height: AuroraSpace.sm),
          AuroraReadingProgressBar(
            progress: progress,
            label: l10n.practiceAnsweredCount(
              localDigits(context, answered),
              localDigits(context, total),
            ),
            trailingLabel:
                '${localDigits(context, answered)} / ${localDigits(context, total)}',
            tone: answered == total ? v3.correct : v3.learningProgress,
            height: 7,
          ),
          if (answered < total) ...[
            const SizedBox(height: AuroraSpace.xs),
            Text(
              l10n.practiceReviewUnanswered,
              style: v3.typography.caption.copyWith(
                color: v3.warning.foreground,
              ),
            ),
          ],
          const SizedBox(height: AuroraSpace.md),
          for (final (i, question) in set.questions.indexed) ...[
            if (i > 0) const SizedBox(height: AuroraSpace.xs),
            Builder(
              builder: (context) {
                final hasAnswer = (state.answers[question.id] ?? '')
                    .trim()
                    .isNotEmpty;
                final isCurrent = i == state.index;
                final radius = BorderRadius.circular(AuroraRadius.md);
                return Material(
                  type: MaterialType.transparency,
                  borderRadius: radius,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: state.submitting ? null : () => controller.goTo(i),
                    borderRadius: radius,
                    child: Container(
                      constraints: const BoxConstraints(
                        minHeight: AuroraV3Theme.minTouchTarget,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AuroraSpace.sm,
                        vertical: AuroraSpace.sm,
                      ),
                      decoration: BoxDecoration(
                        color: isCurrent
                            ? v3.surfaceTinted
                            : hasAnswer
                            ? v3.correct.surface.withValues(alpha: 0.45)
                            : v3.surfaceSubtle,
                        borderRadius: radius,
                        border: Border.all(
                          color: isCurrent
                              ? v3.learningProgress.accent
                              : hasAnswer
                              ? v3.correct.border
                              : v3.borderSubtle,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            hasAnswer
                                ? Icons.check_circle_rounded
                                : Icons.radio_button_unchecked_rounded,
                            size: 18,
                            color: hasAnswer
                                ? v3.correct.foreground
                                : v3.textTertiary,
                          ),
                          const SizedBox(width: AuroraSpace.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.practiceQuestionLabel(
                                    localDigits(context, i + 1),
                                  ),
                                  style: v3.typography.titleSmall,
                                ),
                                Text(
                                  hasAnswer
                                      ? l10n.practiceAnswered
                                      : l10n.practiceUnanswered,
                                  style: v3.typography.caption.copyWith(
                                    color: hasAnswer
                                        ? v3.correct.foreground
                                        : v3.warning.foreground,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: v3.textTertiary,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
          if (state.error != null) ...[
            const SizedBox(height: AuroraSpace.md),
            AuroraV3ErrorState(
              title: l10n.errorTitle,
              message: describeError(l10n, state.error!),
              retryLabel: l10n.retry,
              onRetry: state.submitting
                  ? null
                  : () => _confirmAndSubmit(context, ref, answered),
            ),
          ],
          const SizedBox(height: AuroraSpace.lg),
          Wrap(
            spacing: AuroraSpace.sm,
            runSpacing: AuroraSpace.sm,
            children: [
              if (!aside)
                OutlinedButton(
                  onPressed: state.submitting
                      ? null
                      : () => controller.goTo(state.index),
                  child: Text(l10n.practiceBackToQuestions),
                ),
              FilledButton.icon(
                onPressed: state.submitting
                    ? null
                    : () => _confirmAndSubmit(context, ref, answered),
                icon: state.submitting
                    ? SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          value: auroraLoadingValue(context),
                        ),
                      )
                    : const Icon(Icons.send_rounded, size: 18),
                label: Text(
                  state.submitting
                      ? l10n.practiceSubmitting
                      : l10n.practiceSubmit,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A typed answer: a number (with its unit shown) or a short word or phrase.
class _TypedAnswer extends StatefulWidget {
  const _TypedAnswer({
    super.key,
    required this.question,
    required this.initial,
    required this.enabled,
    required this.onChanged,
  });

  final PracticeQuestion question;
  final String initial;
  final bool enabled;
  final ValueChanged<String> onChanged;

  @override
  State<_TypedAnswer> createState() => _TypedAnswerState();
}

class _TypedAnswerState extends State<_TypedAnswer> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final numeric = widget.question.kind == 'numeric';
    final isShort = widget.question.kind == 'short_answer';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _text,
          enabled: widget.enabled,
          maxLength: numeric ? 40 : 200,
          maxLines: isShort ? 4 : 1,
          minLines: isShort ? 2 : 1,
          keyboardType: numeric
              ? const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                )
              : isShort
              ? TextInputType.multiline
              : TextInputType.text,
          textInputAction: isShort
              ? TextInputAction.newline
              : TextInputAction.done,
          onTapOutside: (_) => FocusScope.of(context).unfocus(),
          onChanged: widget.onChanged,
          style: v3.typography.bodyLarge.copyWith(
            color: v3.textPrimary,
            fontFeatures: numeric ? const [FontFeature.tabularFigures()] : null,
          ),
          decoration: InputDecoration(
            labelText: numeric
                ? l10n.practiceTypeNumber
                : l10n.practiceTypeAnswer,
            suffixText: widget.question.unit,
            suffixStyle: v3.typography.labelLarge.copyWith(
              color: v3.learningProgress.foreground,
            ),
            filled: true,
            fillColor: v3.surfaceSubtle,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AuroraRadius.md),
              borderSide: BorderSide(color: v3.borderSubtle),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AuroraRadius.md),
              borderSide: BorderSide(color: v3.borderSubtle),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AuroraRadius.md),
              borderSide: BorderSide(
                color: v3.learningProgress.accent,
                width: 1.75,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A timed exam's countdown. When it reaches zero the answers are submitted, before the
/// server's deadline (it allows a short grace for the network).
class ExamClock extends StatefulWidget {
  const ExamClock({super.key, required this.deadline, required this.onExpired});

  final DateTime deadline;
  final VoidCallback onExpired;

  @override
  State<ExamClock> createState() => _ExamClockState();
}

class _ExamClockState extends State<ExamClock> {
  Timer? _tick;
  bool _expired = false;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      if (!_expired && !DateTime.now().isBefore(widget.deadline)) {
        _expired = true;
        widget.onExpired();
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final left = widget.deadline.difference(DateTime.now());
    final seconds = left.isNegative ? 0 : left.inSeconds;
    final clock =
        '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    final urgent = seconds <= 60;
    final warning = seconds > 60 && seconds <= 180;
    return AuroraExamTimerBadge(
      label: l10n.practiceTimeLeft(localDigits(context, clock)),
      urgent: urgent,
      warning: warning,
    );
  }
}
