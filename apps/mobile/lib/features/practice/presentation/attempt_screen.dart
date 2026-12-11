import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/content/content_repository.dart';
import '../../../design/aurora/aurora_motion.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/adhyay_card.dart';
import '../../../shared/widgets/states.dart';
import '../data/practice_repository.dart';
import 'practice_screen.dart';
import '../../../core/navigation/routes.dart';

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
          ? EmptyState(
              icon: Icons.quiz_outlined,
              title: l10n.practiceNoQuestions,
              body: l10n.practiceDemoNotice,
            )
          : set.timeLimitSeconds == null
          ? _Attempt(set: set, attemptId: attemptId)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: ExamClock(
                    // A margin so the automatic submission arrives in time.
                    deadline: _opened.add(
                      Duration(seconds: set.timeLimitSeconds! - 15),
                    ),
                    onExpired: () => ref
                        .read(attemptProvider(attemptId).notifier)
                        .submit(kinds: kindsOf(set)),
                  ),
                ),
                const SizedBox(height: Space.sm),
                _Attempt(set: set, attemptId: attemptId),
              ],
            ),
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
        if (constraints.maxWidth >= 600 && !auroraLargeText(context)) {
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
                width: constraints.maxWidth >= Breakpoints.wide ? 328 : 238,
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
    final answered = set.questions
        .where((question) => state.answers.containsKey(question.id))
        .length;
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.practiceWorkspace,
          style: text.titleSmall?.copyWith(color: p.actionInk),
        ),
        const SizedBox(height: Space.xs),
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
          value: answered / total,
          minHeight: 6,
          borderRadius: BorderRadius.circular(6),
          backgroundColor: p.actionSoft,
          semanticsLabel: l10n.practiceAnsweredCount(
            localDigits(context, answered),
            localDigits(context, total),
          ),
        ),
        const SizedBox(height: Space.lg),
        Semantics(
          header: true,
          child: Text(
            q.prompt,
            key: ValueKey(q.id),
            style: text.headlineSmall,
            textScaler: headingScaler(context),
          ),
        ),
        const SizedBox(height: Space.md),
        if (q.typed)
          _TypedAnswer(
            key: ValueKey('typed-${q.id}'),
            question: q,
            initial: state.answers[q.id] ?? '',
            enabled: !state.submitting,
            onChanged: (value) => controller.choose(q.id, value),
          )
        else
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
                        enabled: !state.submitting,
                        selected: state.answers[q.id] == o.id,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: Space.sm,
                          vertical: Space.xs,
                        ),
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
              onPressed: state.submitting || index == 0
                  ? null
                  : () => controller.goTo(index - 1),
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
                onPressed: state.submitting
                    ? null
                    : () => controller.goTo(index + 1),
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

class _Review extends ConsumerWidget {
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

  Future<void> _confirm(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final total = set.questions.length;
    final answered = set.questions
        .where((q) => state.answers.containsKey(q.id))
        .length;
    final ok = await showDialog<bool>(
      context: context,
      // Submission can mount the result as soon as this route pops.
      animationStyle: AnimationStyle.noAnimation,
      builder: (context) => Consumer(
        builder: (context, ref, _) {
          final setAccess = ref
              .watch(practiceSetProvider(set.id))
              .withoutRetainedData;
          final attempt = ref
              .watch(practiceAttemptProvider(controller.attemptId))
              .withoutRetainedData
              .asData
              ?.value;
          final permitted =
              setAccess.asData != null &&
              attempt?.assessmentId == set.id &&
              attempt?.submitted == false;
          return AlertDialog(
            // At large text the whole dialog scrolls, title and buttons included.
            scrollable: true,
            title: Text(l10n.practiceConfirmTitle),
            content: Text(
              !permitted
                  ? l10n.practiceHistoryUnavailable
                  : answered == total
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
                onPressed: permitted
                    ? () => Navigator.pop(context, true)
                    : null,
                child: Text(l10n.practiceSubmit),
              ),
            ],
          );
        },
      ),
    );
    if (ok != true ||
        !context.mounted ||
        !TickerMode.valuesOf(context).enabled ||
        ModalRoute.isCurrentOf(context) != true) {
      return;
    }
    final attempt = ref
        .read(practiceAttemptProvider(controller.attemptId))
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
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    final total = set.questions.length;
    final answered = set.questions
        .where((q) => state.answers.containsKey(q.id))
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (beside)
          Text(
            l10n.practiceQuestionMap,
            style: text.labelLarge?.copyWith(color: p.actionInk),
          ),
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
        Text(
          '${l10n.practiceReviewUnanswered} · ${localDigits(context, total - answered)}',
          style: text.bodySmall?.copyWith(color: p.textSecondary),
        ),
        const SizedBox(height: Space.md),
        for (final (i, q) in set.questions.indexed)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: Space.xs),
            // Beside the question, the one on screen is marked.
            minTileHeight: 48,
            selected: i == state.index,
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
          onPressed: state.submitting ? null : () => _confirm(context, ref),
          icon: state.submitting
              ? SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    value: auroraLoadingValue(context),
                  ),
                )
              : const Icon(Icons.send),
          label: Text(
            state.submitting
                ? l10n.practiceSubmitting
                : state.error == null
                ? l10n.practiceSubmit
                : l10n.retry,
          ),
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

/// Typed questions' kinds, for the submission (multiple choice needs none).
Map<String, String> kindsOf(PracticeSet set) => {
  for (final q in set.questions)
    if (q.typed) q.id: q.kind,
};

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
    final numeric = widget.question.kind == 'numeric';
    return TextField(
      controller: _text,
      enabled: widget.enabled,
      maxLength: numeric ? 40 : 200,
      keyboardType: numeric
          ? const TextInputType.numberWithOptions(decimal: true, signed: true)
          : TextInputType.text,
      textInputAction: TextInputAction.done,
      onChanged: widget.onChanged,
      decoration: InputDecoration(
        labelText: numeric ? l10n.practiceTypeNumber : l10n.practiceTypeAnswer,
        suffixText: widget.question.unit,
        border: const OutlineInputBorder(),
      ),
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
    return Semantics(
      liveRegion: urgent,
      label: l10n.practiceTimeLeft(localDigits(context, clock)),
      child: ExcludeSemantics(
        child: Chip(
          avatar: const Icon(Icons.timer_outlined, size: 18),
          label: Text(localDigits(context, clock)),
          backgroundColor: urgent
              ? context.palette.danger.withValues(alpha: 0.15)
              : null,
        ),
      ),
    );
  }
}
