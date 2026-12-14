import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/content/models.dart';
import '../../../design/aurora/aurora_v3_components.dart';
import '../../../design/aurora/aurora_v3_motion.dart';
import '../../../design/aurora/aurora_v3_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../application/teacher_controller.dart';
import '../data/tutor_repository.dart';

/// Localized label for an R-02/R-03 backend learning-mode identifier.
String tutorModeLabel(BuildContext context, String id) {
  final l10n = AppLocalizations.of(context);
  return switch (id) {
    'explain_simply' => l10n.tutorModeExplainSimply,
    'deep_dive' => l10n.tutorModeDeepDive,
    'step_by_step' => l10n.tutorModeStepByStep,
    'guide_me' => l10n.tutorModeGuideMe,
    'summarize' => l10n.tutorModeSummarize,
    'test_me' => l10n.tutorModeTestMe,
    'correct_understanding' => l10n.tutorModeCorrectUnderstanding,
    _ => l10n.tutorModeExplain,
  };
}

/// Semantic icon for an R-02/R-03 learning-mode identifier.
IconData tutorModeIcon(String id) => switch (id) {
  'explain' => Icons.auto_awesome_outlined,
  'explain_simply' => Icons.lightbulb_outline_rounded,
  'deep_dive' => Icons.layers_outlined,
  'step_by_step' => Icons.format_list_numbered_rounded,
  'guide_me' => Icons.assistant_direction_outlined,
  'summarize' => Icons.summarize_outlined,
  'test_me' => Icons.quiz_outlined,
  'correct_understanding' => Icons.fact_check_outlined,
  _ => Icons.tune_rounded,
};

/// Server-advertised learning-mode selector (`GET /v1/capabilities` → `data.tutor_modes`).
/// Renders ONLY when the server advertises more than one available mode.
class TutorModeSelectorBar extends ConsumerWidget {
  const TutorModeSelectorBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modesAsync = ref.watch(tutorCapabilitiesProvider);
    final available = modesAsync.asData?.value ?? const <TutorModeCapability>[];
    if (available.length <= 1) return const SizedBox.shrink();

    final selected = ref.watch(teacherProvider.select((s) => s.selectedMode));
    final effectiveSelected = available.any((m) => m.id == selected)
        ? selected
        : available.first.id;
    final v3 = AuroraV3Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(top: AuroraSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppLocalizations.of(context).tutorModeHeading,
            style: v3.typography.label.copyWith(color: v3.textSecondary),
          ),
          const SizedBox(height: AuroraSpace.xs),
          AuroraLearningModeSelector(
            selectedId: effectiveSelected,
            onSelected: (id) => ref.read(teacherProvider.notifier).setMode(id),
            modes: [
              for (final m in available)
                AuroraLearningModeOption(
                  id: m.id,
                  label: tutorModeLabel(context, m.id),
                  icon: tutorModeIcon(m.id),
                  available: m.available,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Renders structured R-02/R-03 `Answer.study` items with Aurora 3.0 semantic styling.
/// Enforces `reveal: on_request` (Guide Me) and `reveal: after_attempt` (Test Me):
/// hidden textbook answers are never placed in the widget tree or semantics tree.
class TutorStudySection extends StatelessWidget {
  const TutorStudySection({
    super.key,
    required this.study,
    this.onRequestHint,
    this.onShowAnswer,
    this.onFocusReply,
    this.sourceOrder = const [],
  });

  final TutorStudy study;

  /// Citation ids in the order the answer's sources are numbered. Items name the sources
  /// they quote, except while the answer is withheld.
  final List<String> sourceOrder;
  final VoidCallback? onRequestHint;
  final VoidCallback? onShowAnswer;
  final VoidCallback? onFocusReply;

  String _kindLabel(AppLocalizations l10n, String kind, String? template) =>
      switch (kind) {
        'definition' => l10n.tutorStudyDefinition,
        'example' => l10n.tutorStudyExample,
        'point' => l10n.tutorStudyPoint,
        'cause' => l10n.tutorStudyCause,
        'effect' => l10n.tutorStudyEffect,
        'step' => l10n.tutorStudyStep,
        'summary' => l10n.tutorStudySummary,
        'hint' => l10n.tutorStudyHint,
        'question' => l10n.tutorStudyQuestion,
        'feedback' =>
          template == 'correct'
              ? l10n.tutorStudyCorrect
              : l10n.tutorStudyNotQuite,
        // Server verdict templates: disagree, agree, unclear.
        'verdict' => switch (template) {
          'disagree' => l10n.tutorStudyDisagree,
          'agree' => l10n.tutorStudyAgree,
          _ => l10n.tutorStudyVerdict,
        },
        'correction' => l10n.tutorStudyCorrection,
        'support' => l10n.tutorStudySupport,
        'math_step' => l10n.tutorStudyMathStep,
        'math_answer' => l10n.tutorStudyMathAnswer,
        _ => l10n.tutorStudyRelated,
      };

  AuroraSemanticTone _toneFor(AuroraV3Theme v3, StudyItem item) {
    if (item.kind == 'feedback') {
      return item.template == 'correct' ? v3.correct : v3.warning;
    }
    if (item.kind == 'verdict') {
      return switch (item.template) {
        'disagree' => v3.mistake,
        'agree' => v3.correct,
        _ => v3.warning,
      };
    }
    return switch (item.kind) {
      'definition' || 'support' => v3.verifiedEvidence,
      'example' || 'summary' || 'point' => v3.learningProgress,
      'cause' || 'effect' || 'step' => v3.aiContent,
      'hint' || 'question' => v3.aiContent,
      'correction' => v3.warning,
      'math_step' => v3.simulation,
      'math_answer' => v3.mastery,
      _ => v3.verifiedEvidence,
    };
  }

  IconData _iconFor(StudyItem item) => switch (item.kind) {
    'definition' => Icons.menu_book_rounded,
    'example' => Icons.lightbulb_outline_rounded,
    'cause' => Icons.arrow_circle_right_outlined,
    'effect' => Icons.insights_rounded,
    'step' || 'math_step' => Icons.format_list_numbered_rounded,
    'summary' => Icons.summarize_outlined,
    'hint' => Icons.tips_and_updates_outlined,
    'question' => Icons.quiz_outlined,
    'feedback' =>
      item.template == 'correct'
          ? Icons.check_circle_outline_rounded
          : Icons.info_outline_rounded,
    'verdict' || 'correction' => Icons.fact_check_outlined,
    'support' => Icons.verified_outlined,
    'math_answer' => Icons.calculate_rounded,
    _ => Icons.auto_awesome_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (study.problem != null && study.problem!.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AuroraSpace.md,
              vertical: AuroraSpace.sm,
            ),
            decoration: BoxDecoration(
              color: v3.simulation.surface,
              borderRadius: BorderRadius.circular(AuroraRadius.md),
              border: Border.all(color: v3.simulation.border),
            ),
            child: Text(
              study.problem!,
              style: v3.typography.titleSmall.copyWith(
                color: v3.simulation.foreground,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: AuroraSpace.sm),
        ],
        for (var i = 0; i < study.items.length; i++) ...[
          if (i > 0) const SizedBox(height: AuroraSpace.sm),
          Builder(
            builder: (context) {
              final item = study.items[i];
              final tone = _toneFor(v3, item);
              final isMath =
                  item.kind == 'math_step' || item.kind == 'math_answer';
              final marks = study.isWithheld
                  ? const <String>[]
                  : [
                      for (final id in item.citationIds)
                        if (sourceOrder.indexOf(id) case final i when i >= 0)
                          l10n.teacherSourceMark(localDigits(context, i + 1)),
                    ];
              return Container(
                padding: const EdgeInsets.all(AuroraSpace.md),
                decoration: BoxDecoration(
                  color: tone.surface,
                  borderRadius: BorderRadius.circular(AuroraRadius.md),
                  border: Border.all(color: tone.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(_iconFor(item), size: 16, color: tone.foreground),
                        const SizedBox(width: AuroraSpace.xs),
                        Text(
                          _kindLabel(l10n, item.kind, item.template),
                          style: v3.typography.label.copyWith(
                            color: tone.foreground,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AuroraSpace.xs),
                    Text(
                      item.text,
                      style:
                          (item.kind == 'math_answer'
                                  ? v3.typography.title
                                  : v3.typography.body)
                              .copyWith(
                                color: v3.textPrimary,
                                fontFeatures: isMath
                                    ? const [FontFeature.tabularFigures()]
                                    : null,
                              ),
                    ),
                    if (marks.isNotEmpty) ...[
                      const SizedBox(height: AuroraSpace.xxs),
                      Text(
                        marks.join(', '),
                        style: v3.typography.caption.copyWith(
                          color: v3.verifiedEvidence.foreground,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ],
        if (study.isWithheld) ...[
          const SizedBox(height: AuroraSpace.sm),
          Text(
            l10n.tutorStudyHidden,
            style: v3.typography.caption.copyWith(color: v3.textSecondary),
          ),
        ],
        if (study.reveal == 'on_request' &&
            (onRequestHint != null || onShowAnswer != null)) ...[
          const SizedBox(height: AuroraSpace.md),
          Wrap(
            spacing: AuroraSpace.sm,
            runSpacing: AuroraSpace.xs,
            children: [
              if (onRequestHint != null)
                AuroraAnimatedButton(
                  key: const ValueKey('tutor-another-hint'),
                  label: l10n.tutorAnotherHint,
                  icon: Icons.tips_and_updates_outlined,
                  style: AuroraAnimatedButtonStyle.secondary,
                  compact: true,
                  onPressed: onRequestHint,
                ),
              if (onShowAnswer != null)
                AuroraAnimatedButton(
                  key: const ValueKey('tutor-show-answer'),
                  label: l10n.tutorShowAnswer,
                  icon: Icons.visibility_outlined,
                  style: AuroraAnimatedButtonStyle.primary,
                  compact: true,
                  onPressed: onShowAnswer,
                ),
            ],
          ),
        ],
        if (study.reveal == 'after_attempt' && onFocusReply != null) ...[
          const SizedBox(height: AuroraSpace.md),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: AuroraAnimatedButton(
              key: const ValueKey('tutor-write-answer'),
              label: l10n.tutorWriteAnswer,
              icon: Icons.edit_outlined,
              style: AuroraAnimatedButtonStyle.primary,
              compact: true,
              onPressed: onFocusReply,
            ),
          ),
        ],
      ],
    );
  }
}

/// Localized label for a contract `FeedbackRating`.
String tutorRatingLabel(AppLocalizations l10n, String rating) =>
    switch (rating) {
      'helpful' => l10n.tutorRatingHelpful,
      'incorrect_explanation' => l10n.tutorRatingIncorrectExplanation,
      'incorrect_citation' => l10n.tutorRatingIncorrectCitation,
      'too_difficult' => l10n.tutorRatingTooDifficult,
      'too_simple' => l10n.tutorRatingTooSimple,
      _ => l10n.tutorRatingUnhelpful,
    };

/// Compact per-answer feedback bar (`POST /v1/feedback` upsert & `DELETE /v1/feedback/{id}`).
/// Shows only the learner's own saved rating; there are no counts.
class TutorFeedbackBar extends ConsumerStatefulWidget {
  const TutorFeedbackBar({
    super.key,
    required this.turnId,
    required this.feedback,
  });

  final String turnId;
  final TutorFeedback? feedback;

  @override
  ConsumerState<TutorFeedbackBar> createState() => _TutorFeedbackBarState();
}

class _TutorFeedbackBarState extends ConsumerState<TutorFeedbackBar> {
  bool _saving = false;

  /// Runs one feedback request; a failure is reported, never hidden.
  Future<bool> _guard(Future<void> Function() request) async {
    if (_saving || !mounted) return false;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final failed = AppLocalizations.of(context).tutorFeedbackFailed;
    try {
      await request();
      AuroraHaptics.trigger(AuroraHapticKind.selection);
      return true;
    } on ApiException {
      messenger?.showSnackBar(SnackBar(content: Text(failed)));
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  TeacherController get _teacher => ref.read(teacherProvider.notifier);

  /// Tapping the saved rating again removes it; another rating replaces it.
  Future<void> _quickRate(String rating) => _guard(() async {
    final current = widget.feedback;
    if (current != null && current.rating == rating) {
      await _teacher.removeFeedback(widget.turnId, current.id);
    } else {
      await _teacher.saveFeedback(widget.turnId, rating);
    }
  });

  Future<void> _openDetailedSheet() async {
    final l10n = AppLocalizations.of(context);
    var selected = widget.feedback?.rating ?? 'helpful';
    // No controller: the sheet's closing animation outlives this method.
    var comment = widget.feedback?.comment ?? '';
    await showAuroraV3BottomSheet<void>(
      context,
      title: l10n.tutorFeedbackTitle,
      subtitle: l10n.tutorFeedbackNote,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheet) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: AuroraSpace.xs,
              runSpacing: AuroraSpace.xs,
              children: [
                for (final r in TutorFeedback.ratings)
                  ChoiceChip(
                    key: ValueKey('tutor-rating-$r'),
                    label: Text(tutorRatingLabel(l10n, r)),
                    selected: selected == r,
                    onSelected: (_) => setSheet(() => selected = r),
                  ),
              ],
            ),
            const SizedBox(height: AuroraSpace.md),
            TextFormField(
              key: const ValueKey('tutor-feedback-comment'),
              initialValue: comment,
              onChanged: (v) => comment = v,
              maxLength: 1000,
              maxLines: 3,
              decoration: InputDecoration(labelText: l10n.tutorFeedbackComment),
            ),
            const SizedBox(height: AuroraSpace.md),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: AuroraSpace.sm,
              runSpacing: AuroraSpace.xs,
              children: [
                if (widget.feedback case final saved?)
                  TextButton(
                    key: const ValueKey('tutor-feedback-remove'),
                    onPressed: _saving
                        ? null
                        : () async {
                            final nav = Navigator.of(sheetCtx);
                            if (await _guard(
                                  () => _teacher.removeFeedback(
                                    widget.turnId,
                                    saved.id,
                                  ),
                                ) &&
                                nav.mounted) {
                              nav.pop();
                            }
                          },
                    child: Text(l10n.tutorFeedbackRemove),
                  ),
                AuroraAnimatedButton(
                  key: const ValueKey('tutor-feedback-save'),
                  label: MaterialLocalizations.of(sheetCtx).saveButtonLabel,
                  compact: true,
                  onPressed: _saving
                      ? null
                      : () async {
                          final nav = Navigator.of(sheetCtx);
                          if (await _guard(
                                () => _teacher.saveFeedback(
                                  widget.turnId,
                                  selected,
                                  comment: comment,
                                ),
                              ) &&
                              nav.mounted) {
                            nav.pop();
                          }
                        },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final current = widget.feedback?.rating;
    final negative = current != null && current != 'helpful';
    return Wrap(
      spacing: AuroraSpace.xxs,
      runSpacing: AuroraSpace.xxs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        IconButton(
          key: const ValueKey('tutor-feedback-helpful'),
          tooltip: l10n.tutorRatingHelpful,
          isSelected: current == 'helpful',
          onPressed: _saving ? null : () => _quickRate('helpful'),
          style: IconButton.styleFrom(
            minimumSize: const Size(
              AuroraV3Theme.minTouchTarget,
              AuroraV3Theme.minTouchTarget,
            ),
            foregroundColor: current == 'helpful'
                ? v3.correct.foreground
                : v3.textSecondary,
          ),
          icon: Icon(
            current == 'helpful'
                ? Icons.thumb_up_rounded
                : Icons.thumb_up_outlined,
            size: 18,
          ),
        ),
        IconButton(
          key: const ValueKey('tutor-feedback-unhelpful'),
          tooltip: l10n.tutorRatingUnhelpful,
          isSelected: negative,
          onPressed: _saving
              ? null
              : () => _quickRate(negative ? current : 'unhelpful'),
          style: IconButton.styleFrom(
            minimumSize: const Size(
              AuroraV3Theme.minTouchTarget,
              AuroraV3Theme.minTouchTarget,
            ),
            foregroundColor: negative
                ? v3.warning.foreground
                : v3.textSecondary,
          ),
          icon: Icon(
            negative ? Icons.thumb_down_rounded : Icons.thumb_down_outlined,
            size: 18,
          ),
        ),
        TextButton(
          key: const ValueKey('tutor-feedback-more'),
          onPressed: _saving ? null : _openDetailedSheet,
          style: TextButton.styleFrom(
            minimumSize: const Size(
              AuroraV3Theme.minTouchTarget,
              AuroraV3Theme.minTouchTarget,
            ),
            foregroundColor: v3.textSecondary,
          ),
          child: Text(
            current != null
                ? tutorRatingLabel(l10n, current)
                : l10n.tutorFeedback,
          ),
        ),
      ],
    );
  }
}

/// Paginated conversation history sheet (`GET /v1/tutor/sessions`, `PATCH`/`DELETE` one).
Future<void> showTutorHistorySheet(BuildContext context) =>
    showAuroraV3BottomSheet<void>(
      context,
      title: AppLocalizations.of(context).tutorHistoryTitle,
      builder: (_) => const TutorHistoryList(),
    );

/// The learner's conversations, newest first. Tapping one restores it.
class TutorHistoryList extends ConsumerStatefulWidget {
  const TutorHistoryList({super.key});

  @override
  ConsumerState<TutorHistoryList> createState() => _TutorHistoryListState();
}

class _TutorHistoryListState extends ConsumerState<TutorHistoryList> {
  final _items = <TutorSessionSummary>[];
  String? _nextCursor;
  bool _loading = true;
  bool _loadingMore = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({required bool reset}) async {
    setState(() {
      if (reset) {
        _loading = true;
        _error = null;
      } else {
        _loadingMore = true;
      }
    });
    try {
      final page = await ref
          .read(tutorRepositoryProvider)
          .listSessions(limit: 20, cursor: reset ? null : _nextCursor);
      if (!mounted) return;
      setState(() {
        if (reset) _items.clear();
        _items.addAll(page.items);
        _nextCursor = page.nextCursor;
      });
    } on Object catch (e) {
      if (!mounted) return;
      if (reset) {
        setState(() => _error = e);
      } else {
        _reportFailure();
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  void _reportFailure() {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context).tutorActionFailed)),
    );
  }

  Future<void> _rename(TutorSessionSummary session) async {
    final l10n = AppLocalizations.of(context);
    // No controller: the dialog's closing animation outlives this method.
    var title = session.title;
    final nextTitle = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final material = MaterialLocalizations.of(ctx);
        void submit() {
          final v = title.trim();
          if (v.isNotEmpty) Navigator.of(ctx).pop(v);
        }

        return AlertDialog(
          title: Text(l10n.tutorRenameTitle),
          content: TextFormField(
            key: const ValueKey('tutor-rename-field'),
            initialValue: title,
            onChanged: (v) => title = v,
            maxLength: 120,
            autofocus: true,
            onFieldSubmitted: (_) => submit(),
            decoration: InputDecoration(labelText: l10n.tutorRenameField),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(material.cancelButtonLabel),
            ),
            FilledButton(
              key: const ValueKey('tutor-rename-save'),
              onPressed: submit,
              child: Text(material.saveButtonLabel),
            ),
          ],
        );
      },
    );
    if (nextTitle == null || !mounted) return;
    try {
      final updated = await ref
          .read(tutorRepositoryProvider)
          .renameSession(session.id, nextTitle);
      if (!mounted) return;
      ref
          .read(teacherProvider.notifier)
          .notifySessionRenamed(session.id, updated.title);
      setState(() {
        final idx = _items.indexWhere((s) => s.id == session.id);
        if (idx >= 0) _items[idx] = updated;
      });
    } on ApiException {
      if (mounted) _reportFailure();
    }
  }

  Future<void> _delete(TutorSessionSummary session) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.tutorDeleteTitle),
        content: Text(l10n.tutorDeleteBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
          ),
          FilledButton(
            key: const ValueKey('tutor-delete-confirm'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.tutorDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(tutorRepositoryProvider).deleteSession(session.id);
      if (!mounted) return;
      ref.read(teacherProvider.notifier).notifySessionDeleted(session.id);
      setState(() => _items.removeWhere((s) => s.id == session.id));
    } on ApiException {
      if (mounted) _reportFailure();
    }
  }

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final activeId = ref.watch(
      teacherProvider.select((s) => s.activeSessionId),
    );

    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(AuroraSpace.xl),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return AuroraV3ErrorState(
        title: l10n.tutorHistoryFailed,
        message: l10n.tutorHistoryFailedBody,
        retryLabel: l10n.retry,
        onRetry: () => _load(reset: true),
      );
    }
    if (_items.isEmpty) {
      return AuroraV3EmptyState(
        icon: Icons.chat_bubble_outline_rounded,
        title: l10n.tutorHistoryEmpty,
        message: l10n.tutorHistoryEmptyBody,
      );
    }

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.6,
      ),
      child: ListView.separated(
        shrinkWrap: true,
        itemCount: _items.length + (_nextCursor != null ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: AuroraSpace.xs),
        itemBuilder: (context, index) {
          if (index == _items.length) {
            return Center(
              child: _loadingMore
                  ? const Padding(
                      padding: EdgeInsets.all(AuroraSpace.sm),
                      child: CircularProgressIndicator(),
                    )
                  : TextButton(
                      key: const ValueKey('tutor-history-more'),
                      onPressed: () => _load(reset: false),
                      child: Text(l10n.tutorHistoryLoadMore),
                    ),
            );
          }
          final item = _items[index];
          final selected = item.id == activeId;
          final available = item.available;
          return AuroraLearningCard(
            key: ValueKey('tutor-history-${item.id}'),
            variant: selected
                ? AuroraCardVariant.tinted
                : AuroraCardVariant.outlined,
            tone: selected ? v3.aiContent : null,
            padding: const EdgeInsets.symmetric(
              horizontal: AuroraSpace.md,
              vertical: AuroraSpace.sm,
            ),
            onTap: available
                ? () {
                    final teacher = ref.read(teacherProvider.notifier);
                    Navigator.of(context).pop();
                    unawaited(teacher.restoreSession(item.id));
                  }
                : null,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title.isEmpty
                            ? l10n.tutorHistoryUntitled
                            : item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: v3.typography.titleSmall.copyWith(
                          color: available ? v3.textPrimary : v3.textTertiary,
                        ),
                      ),
                      const SizedBox(height: AuroraSpace.xxs),
                      Wrap(
                        spacing: AuroraSpace.xs,
                        runSpacing: AuroraSpace.xxs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          AuroraBadge(
                            label: tutorModeLabel(context, item.mode),
                            tone: available ? v3.aiContent : v3.warning,
                          ),
                          Text(
                            available
                                ? l10n.tutorHistoryTurns(
                                    localDigits(context, item.turnCount),
                                  )
                                : l10n.tutorHistoryUnavailable,
                            style: v3.typography.caption.copyWith(
                              color: available
                                  ? v3.textSecondary
                                  : v3.warning.foreground,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  key: ValueKey('tutor-history-menu-${item.id}'),
                  tooltip: l10n.tutorHistoryOptions,
                  onSelected: (action) =>
                      action == 'rename' ? _rename(item) : _delete(item),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'rename',
                      child: Text(l10n.tutorRename),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text(l10n.tutorDelete),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
