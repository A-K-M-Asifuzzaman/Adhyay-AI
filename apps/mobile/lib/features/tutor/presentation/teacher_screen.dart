import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/models.dart';
import '../../../core/content/source_credit.dart';
import '../../../core/photo/photo_questions.dart';
import '../../../core/study/study_tools.dart';
import '../../../design/aurora/aurora_motion.dart';
import '../../../design/aurora/aurora_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/adhyay_button.dart';
import '../../../shared/widgets/adhyay_card.dart';
import '../../../shared/widgets/evidence_plate.dart';
import '../../../shared/widgets/notices.dart';
import '../../../shared/widgets/source_credit.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/tab_page.dart';
import '../application/teacher_controller.dart';
import 'voice_widgets.dart';
import '../data/tutor_repository.dart';

export '../../../shared/widgets/evidence_plate.dart' show EvidencePlate;
import '../../../core/progress/reader_position.dart';
import '../../../shared/widgets/catalogue_problem.dart';
import '../../../core/content/scope.dart';
import '../../../core/navigation/routes.dart';

/// A scoped question and its current answer, with the evidence beside it on tablets.
class TeacherScreen extends ConsumerStatefulWidget {
  const TeacherScreen({super.key});

  @override
  ConsumerState<TeacherScreen> createState() => _TeacherScreenState();
}

class _TeacherScreenState extends ConsumerState<TeacherScreen> {
  final _composerFocus = FocusNode();

  @override
  void dispose() {
    _composerFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final largeText = auroraLargeText(context);
    final demoNotice = ref.watch(usesApiProvider)
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: Space.md),
            child: DemoNotice(
              l10n.teacherWorkspaceDemo,
              details: l10n.teacherDemoNotice,
            ),
          );
    final (chosen, checkingAnswer, answerUnavailable) = ref.watch(
      teacherProvider.select(
        (s) => (s.scope, s.checkingAnswer, s.answerUnavailable),
      ),
    );
    final turn = ref.watch(
      teacherProvider.select(
        (s) => switch (s.turn) {
          TurnSending(:final attempt, :final stage) => (attempt, stage),
          final turn => turn,
        },
      ),
    );
    final outline = ref.watch(currentOutlineProvider);
    final position = ref.watch(readerPositionProvider);
    final available = outline.asData?.value;
    final scope = available == null
        ? null
        : _scopeIn(ref, available, chosen, position);
    final sources = switch (turn) {
      TurnAnswered(:final answer, :final book, :final attempt)
          when !checkingAnswer &&
              answer.hasClaims &&
              !_withheld(answer, book) =>
        [
          _AnswerSources(
            key: ObjectKey(attempt ?? answer),
            answer: answer,
            book: book,
          ),
        ],
      _ => const <Widget>[],
    };
    return TabPage(
      title: l10n.teacherTitle,
      atmospheric: true,
      maxContentWidth: Breakpoints.mainColumn,
      bottom: _Composer(scope: scope, focusNode: _composerFocus),
      aside: sources,
      children: [
        if (answerUnavailable) const SourceUnavailable(),
        if (turn is TurnIdle && !largeText && !answerUnavailable)
          const _Intro(),
        ?demoNotice,
        if (outline case AsyncError(:final error))
          ?catalogueProblem(context, error),
        if (scope != null && available != null) ...[
          const SizedBox(height: Space.md),
          _LearningContext(
            key: ValueKey((scope.book.id, scope.book.revisionId)),
            scope: scope,
            chapters: available.chapters.map((entry) => entry.$1),
          ),
        ],
        if (position != null &&
            available != null &&
            available.chapters.any(
              (entry) => entry.$1.id == position.chapterId,
            ))
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => context.go(position.location),
              icon: const Icon(Icons.menu_book_outlined),
              label: Text(l10n.teacherBackToReading),
            ),
          ),
        if (turn is TurnIdle && largeText && !answerUnavailable) const _Intro(),
        const SizedBox(height: Space.md),
        switch (turn) {
          TurnIdle() when scope?.book.isDemonstration == true => _Suggestions(
            chapterId: scope!.chapter.id,
          ),
          TurnIdle() => const SizedBox.shrink(),
          (TutorAttempt attempt, String? stage) => _Sending(
            attempt: attempt,
            stage: stage,
          ),
          TurnAnswered(:final question) when checkingAnswer => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _QuestionHeading(question),
              Semantics(
                liveRegion: true,
                child: Text(l10n.teacherCheckingAccess),
              ),
            ],
          ),
          TurnAnswered(:final question, :final answer, :final book)
              when answer.hasClaims && _withheld(answer, book) =>
            _Withheld(question: question),
          TurnAnswered(
            :final question,
            :final answer,
            :final isMock,
            :final book,
          )
              when answer.hasClaims =>
            _Answer(
              question: question,
              answer: answer,
              isMock: isMock,
              book: book,
              onFollowUp: scope == null
                  ? null
                  : () {
                      ref.read(teacherProvider.notifier).prepareFollowUp(scope);
                      _composerFocus.requestFocus();
                    },
            ),
          TurnAnswered(:final question, :final answer, :final attempt) =>
            _Abstained(
              question: question,
              answer: answer,
              scope: attempt?.scope == scope ? scope : null,
            ),
          TurnFailed(:final attempt, :final error) => _Failed(
            attempt: attempt,
            error: error,
          ),
          _ => const SizedBox.shrink(),
        },
      ],
    );
  }
}

/// The chosen scope while it still names this exact book revision; otherwise the chapter
/// being read, or the book's first chapter. Never an empty chapter list.
TutorScope? _scopeIn(
  WidgetRef ref,
  BookOutline outline,
  TutorScope? chosen,
  ReaderPosition? position,
) {
  final book = outline.book;
  if (chosen != null &&
      chosen.book.id == book.id &&
      chosen.book.revisionId == book.revisionId) {
    for (final (chapter, _) in outline.chapters) {
      if (chapter.id == chosen.chapter.id) {
        return scopeFor(ref, book, chapter, pageId: chosen.pageId);
      }
    }
  }
  if (outline.chapters.isEmpty) return null;
  final (chapter, _) = outline.chapters.firstWhere(
    (c) => c.$1.id == position?.chapterId,
    orElse: () => outline.chapters.first,
  );
  return scopeFor(ref, book, chapter);
}

String _scopeName(TutorScope scope) =>
    '${scope.book.title}, ${scope.chapter.title}';

class _LearningContext extends ConsumerWidget {
  const _LearningContext({
    super.key,
    required this.scope,
    required this.chapters,
  });

  final TutorScope scope;
  final Iterable<Chapter> chapters;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Radii.card),
      side: BorderSide(color: p.border),
    );
    return ExpansionTile(
      expansionAnimationStyle: AuroraMotion.feedback.style(context),
      shape: shape,
      collapsedShape: shape,
      backgroundColor: p.surface,
      collapsedBackgroundColor: p.surface,
      leading: auroraLargeText(context)
          ? null
          : Icon(Icons.menu_book_outlined, color: p.actionInk),
      title: Text(l10n.teacherContext, style: text.labelLarge),
      subtitle: Text(
        scope.pageId == null
            ? _scopeName(scope)
            : '${_scopeName(scope)}\n${l10n.teacherPageScope}',
        style: text.bodySmall,
      ),
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 16, 4),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(l10n.teacherChangeContext, style: text.labelMedium),
          ),
        ),
        for (final chapter in chapters)
          ListTile(
            minTileHeight: 48,
            title: Text(chapter.title),
            selected: chapter.id == scope.chapter.id,
            trailing: chapter.id == scope.chapter.id
                ? const Icon(Icons.check_circle_outline)
                : null,
            onTap: () {
              ref
                  .read(teacherProvider.notifier)
                  .setScope(scopeFor(ref, scope.book, chapter));
            },
          ),
      ],
    );
  }
}

class _QuestionHeading extends StatelessWidget {
  const _QuestionHeading(this.question);

  final String question;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.teacherComposerLabel,
          style: text.labelMedium?.copyWith(color: context.palette.actionInk),
        ),
        Semantics(
          header: true,
          child: Text(
            question,
            style: text.headlineSmall,
            textScaler: headingScaler(context),
          ),
        ),
        const SizedBox(height: Space.md),
      ],
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: Space.md),
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topEnd,
          end: AlignmentDirectional.bottomStart,
          colors: [p.surfaceMuted, p.surface, p.surface],
        ),
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Align(
            alignment: AlignmentDirectional.centerStart,
            child: RepaintBoundary(child: AuroraReveal(child: _AssistantOrb())),
          ),
          const SizedBox(height: Space.md),
          Text(
            l10n.teacherWorkspace,
            style: text.labelLarge?.copyWith(color: p.actionInk),
          ),
          const SizedBox(height: Space.xs),
          Semantics(
            header: true,
            child: Text(
              l10n.teacherEmptyTitle,
              style: text.headlineMedium,
              textScaler: headingScaler(context),
            ),
          ),
          const SizedBox(height: Space.sm),
          Text(l10n.teacherEmptyBody, style: text.bodyMedium),
        ],
      ),
    );
  }
}

class _AssistantOrb extends StatelessWidget {
  const _AssistantOrb();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tokens = Theme.of(context).extension<AuroraTokens>();
    return ExcludeSemantics(
      child: Container(
        width: 74,
        height: 74,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: p.outlineStrong),
        ),
        padding: const EdgeInsets.all(6),
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              center: const Alignment(-.38, -.46),
              radius: 1.02,
              colors: [p.signal, tokens?.accent ?? p.actionInk, p.canvas],
              stops: const [0, .37, 1],
            ),
          ),
          child: Icon(Icons.auto_awesome_outlined, color: p.canvas, size: 26),
        ),
      ),
    );
  }
}

/// Prepared demo questions (two answered by the book, one it cannot answer).
class _Suggestions extends ConsumerWidget {
  const _Suggestions({required this.chapterId});

  final String chapterId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final suggestions =
        ref.watch(tutorSuggestionsProvider(chapterId)).asData?.value ??
        const [];
    if (suggestions.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.teacherSuggestions,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: Space.sm),
        for (final s in suggestions)
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              alignment: AlignmentDirectional.centerStart,
            ),
            onPressed: () => ref.read(teacherProvider.notifier).setDraft(s),
            child: Row(
              children: [
                Expanded(child: Text(s)),
                const SizedBox(width: Space.sm),
                const Icon(Icons.north_east, size: 18),
              ],
            ),
          ),
      ],
    );
  }
}

class _Sending extends ConsumerWidget {
  const _Sending({required this.attempt, required this.stage});

  final TutorAttempt attempt;
  final String? stage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    const order = ['retrieving', 'verifying', 'answering'];
    final at = stage == null ? -1 : order.indexOf(stage!);
    final labels = [
      l10n.teacherStageRetrieving,
      l10n.teacherStageVerifying,
      l10n.teacherStageAnswering,
    ];
    final current = at < 0 ? l10n.teacherStageStarting : labels[at];
    return Semantics(
      liveRegion: true,
      label: current,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AuroraReveal(
            key: ObjectKey(attempt),
            child: _QuestionHeading(attempt.question),
          ),
          for (var i = 0; i < labels.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.md),
              child: ExcludeSemantics(
                child: Row(
                  children: [
                    SizedBox.square(
                      dimension: 22,
                      child: i < at
                          ? Icon(Icons.check_circle, size: 22, color: p.success)
                          : i == at
                          ? CircularProgressIndicator(
                              strokeWidth: 2.5,
                              // Reduced motion: a static ring instead of a spinner.
                              value: auroraLoadingValue(context),
                            )
                          : Icon(
                              Icons.radio_button_unchecked,
                              size: 22,
                              color: p.outlineStrong,
                            ),
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Text(
                        labels[i],
                        style: text.bodyLarge!.copyWith(
                          color: i <= at ? p.textPrimary : p.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          AdhyayButton(
            label: l10n.teacherStop,
            icon: Icons.stop_circle_outlined,
            variant: AdhyayButtonVariant.secondary,
            onPressed: () => ref.read(teacherProvider.notifier).cancel(),
          ),
          if (attempt.scope.book.rightsStatus == 'synthetic')
            const _UncheckedDraft(),
        ],
      ),
    );
  }
}

class _UncheckedDraft extends ConsumerWidget {
  const _UncheckedDraft();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(
      teacherProvider.select(
        (s) => switch (s.turn) {
          TurnSending(:final partial) => partial,
          _ => null,
        },
      ),
    );
    if (draft == null || draft.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(top: Space.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.teacherPartial,
            style: Theme.of(context).textTheme.labelMedium,
          ),
          const SizedBox(height: Space.xs),
          Text(draft, style: readingStyle(p).copyWith(color: p.textSecondary)),
        ],
      ),
    );
  }
}

/// An answer built on external text that arrived without its required credit is withheld
/// whole: its claims quote that text.
bool _withheld(TutorAnswer answer, Book? book) =>
    answer.citations.any((c) => evidenceCredit(c, book) == Credit.unavailable);

class _Withheld extends StatelessWidget {
  const _Withheld({required this.question});

  final String question;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [_QuestionHeading(question), const SourceUnavailable()],
  );
}

class _Answer extends ConsumerWidget {
  const _Answer({
    required this.question,
    required this.answer,
    required this.isMock,
    required this.book,
    required this.onFollowUp,
  });

  final String question;
  final TutorAnswer answer;
  final bool isMock;
  final VoidCallback? onFollowUp;

  /// The book the answer is about, which may no longer be the selected one.
  final Book? book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final (:byId, :order) = _sourceOrder(answer);
    final pages = {for (final id in order) byId[id]!.sourcePageId}.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _QuestionHeading(question),
        // A notice means the server chose the textbook instead of AI: it is not a demo answer.
        if (isMock && answer.notice == null)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            // Wrap, not Row: at large text the label flows under the badge.
            child: Wrap(
              spacing: Space.sm,
              runSpacing: Space.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const DemoBadge(),
                Text(l10n.teacherDemoAnswer, style: text.bodySmall),
              ],
            ),
          ),
        AdhyayCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!isMock || answer.notice != null) ...[
                AnswerKindNote(kind: answer.kind),
                const SizedBox(height: Space.sm),
              ],
              Text(
                pages == 1
                    ? l10n.teacherAnswerFromOne
                    : l10n.teacherAnswerFrom(localDigits(context, pages)),
                style: text.labelMedium!.copyWith(color: p.actionInk),
              ),
              const Divider(),
              const SizedBox(height: Space.sm),
              for (final claim in answer.claims)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.md),
                  child: Text.rich(
                    TextSpan(
                      style: readingStyle(p),
                      children: [
                        TextSpan(text: claim.text),
                        for (final id in claim.citationIds)
                          if (order.indexOf(id) case final i when i >= 0)
                            // A reference mark, not a control: the plate below is the action.
                            TextSpan(
                              text: '⁠ [${localDigits(context, i + 1)}]',
                              semanticsLabel:
                                  ' ${l10n.teacherSourceMark(localDigits(context, i + 1))}',
                              style: text.labelLarge!.copyWith(color: p.signal),
                            ),
                      ],
                    ),
                  ),
                ),
              for (final limitation in answer.limitations)
                Text(limitation, style: text.bodyMedium),
            ],
          ),
        ),
        const SizedBox(height: Space.xs),
        Wrap(
          spacing: Space.sm,
          children: [
            if (onFollowUp != null)
              TextButton.icon(
                onPressed: onFollowUp,
                icon: const Icon(Icons.arrow_upward),
                label: Text(l10n.teacherFollowUp),
              ),
            TextButton.icon(
              onPressed: () =>
                  ref.read(teacherProvider.notifier).editLastQuestion(),
              icon: const Icon(Icons.edit_outlined),
              label: Text(l10n.teacherEditQuestion),
            ),
            ListenBar(text: answer.claims.map((c) => c.text).join('\n')),
          ],
        ),
        const SizedBox(height: Space.md),
      ],
    );
  }
}

/// What kind of answer this is (Phase E-02): an AI explanation that passed the checks, the
/// textbook's own words, or textbook mode because AI is unavailable or the limit is reached.
/// Icon and colour repeat the text; they never carry meaning alone.
class AnswerKindNote extends StatelessWidget {
  const AnswerKindNote({super.key, required this.kind});

  final AnswerKind kind;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final (icon, title, detail) = switch (kind) {
      AnswerKind.checkedExplanation => (
        Icons.fact_check_outlined,
        l10n.teacherKindChecked,
        l10n.teacherKindCheckedDetail,
      ),
      AnswerKind.textbookExcerpt => (
        Icons.menu_book_outlined,
        l10n.teacherKindTextbook,
        l10n.teacherKindTextbookDetail,
      ),
      AnswerKind.explanationUnavailable => (
        Icons.cloud_off_outlined,
        l10n.teacherKindUnavailable,
        l10n.teacherKindUnavailableDetail,
      ),
      AnswerKind.usageLimitReached => (
        Icons.hourglass_bottom_outlined,
        l10n.teacherKindLimit,
        l10n.teacherKindLimitDetail,
      ),
      AnswerKind.misconceptionCorrected => (
        Icons.lightbulb_outline,
        l10n.teacherKindCorrection,
        l10n.teacherKindCorrectionDetail,
      ),
      AnswerKind.insufficientEvidence => (
        Icons.search_off,
        l10n.teacherAbstainTitle,
        null,
      ),
    };
    return Semantics(
      container: true,
      liveRegion: true,
      label: detail == null ? title : '$title. $detail',
      child: ExcludeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: p.actionInk),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: text.labelLarge!.copyWith(color: p.actionInk),
                  ),
                  if (detail != null)
                    Text(
                      detail,
                      style: text.bodySmall!.copyWith(color: p.textSecondary),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Sources numbered in order of first use in the answer's claims.
({Map<String, Citation> byId, List<String> order}) _sourceOrder(
  TutorAnswer answer,
) {
  final byId = {for (final c in answer.citations) c.id: c};
  final order = <String>[];
  for (final claim in answer.claims) {
    for (final id in claim.citationIds) {
      if (byId.containsKey(id) && !order.contains(id)) order.add(id);
    }
  }
  return (byId: byId, order: order);
}

/// The answer's sources, each a plate that opens its original page. Below the answer on
/// phones; beside it on wide screens.
class _AnswerSources extends StatelessWidget {
  const _AnswerSources({super.key, required this.answer, required this.book});

  final TutorAnswer answer;
  final Book? book;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final (:byId, :order) = _sourceOrder(answer);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Space.md),
        Semantics(
          header: true,
          child: Text(l10n.teacherSourcesTitle, style: text.titleLarge),
        ),
        const SizedBox(height: Space.sm),
        for (var i = 0; i < order.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.md),
            child: EvidencePlate(
              key: ValueKey(order[i]),
              number: i + 1,
              citation: byId[order[i]]!,
              book: book,
            ),
          ),
      ],
    );
  }
}

class _Abstained extends ConsumerWidget {
  const _Abstained({
    required this.question,
    required this.answer,
    required this.scope,
  });

  final String question;
  final TutorAnswer answer;
  final TutorScope? scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _QuestionHeading(question),
          if (answer.notice != null) ...[
            AnswerKindNote(kind: answer.kind),
            const SizedBox(height: Space.md),
          ],
          Icon(Icons.search_off, size: 32, color: context.palette.textPrimary),
          const SizedBox(height: Space.sm),
          Text(l10n.teacherAbstainTitle, style: text.titleLarge),
          const SizedBox(height: Space.xs),
          if (scope case final current?)
            Text(
              l10n.teacherAbstainBody(_scopeName(current)),
              style: text.bodyMedium,
            ),
          for (final limitation in answer.limitations)
            Text(limitation, style: text.bodyMedium),
          const SizedBox(height: Space.md),
          AdhyayButton(
            label: l10n.teacherEditQuestion,
            icon: Icons.edit_outlined,
            variant: AdhyayButtonVariant.secondary,
            onPressed: () =>
                ref.read(teacherProvider.notifier).editLastQuestion(),
          ),
          // A sum with new numbers is not in the book: the safe solver can still work it out.
          if (RegExp(r'[0-9০-৯]').hasMatch(question) &&
              RegExp(r'[-+×÷*/=%]').hasMatch(question)) ...[
            const SizedBox(height: Space.sm),
            AdhyayButton(
              label: l10n.mathSolve,
              icon: Icons.calculate_outlined,
              variant: AdhyayButtonVariant.secondary,
              onPressed: () => context.push(Routes.math, extra: question),
            ),
          ],
          const SizedBox(height: Space.lg),
          if (scope case final current?)
            _Suggestions(chapterId: current.chapter.id),
        ],
      ),
    );
  }
}

class _Failed extends ConsumerWidget {
  const _Failed({required this.attempt, required this.error});

  final TutorAttempt attempt;
  final Object error;

  String get question => attempt.question;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final code = error is ApiException ? (error as ApiException).code : null;
    final offline = code == ApiErrorCode.network;
    final cancelled = code == ApiErrorCode.cancelled;
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _QuestionHeading(question),
          Icon(
            cancelled
                ? Icons.pause_circle_outline
                : offline
                ? Icons.wifi_off
                : Icons.error_outline,
            size: 32,
            color: cancelled
                ? context.palette.textPrimary
                : context.palette.danger,
          ),
          const SizedBox(height: Space.sm),
          Text(
            cancelled
                ? l10n.teacherCancelledTitle
                : offline
                ? l10n.teacherOfflineTitle
                : l10n.teacherFailedTitle,
            style: text.titleLarge,
          ),
          const SizedBox(height: Space.xs),
          Text(
            cancelled
                // Say only what Stop actually did: there is no server-side cancel.
                ? (attempt.eventsPath != null
                      ? l10n.teacherCancelledSaved
                      : attempt.turnDispatched
                      ? l10n.teacherCancelledBody
                      : l10n.teacherCancelledNotSent)
                : offline
                ? l10n.teacherOfflineBody
                : describeError(l10n, error),
            style: text.bodyMedium,
          ),
          const SizedBox(height: Space.lg),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              AdhyayButton(
                label: l10n.retry,
                icon: Icons.refresh,
                onPressed: () => ref.read(teacherProvider.notifier).retry(),
              ),
              AdhyayButton(
                label: l10n.teacherEditQuestion,
                variant: AdhyayButtonVariant.secondary,
                onPressed: () =>
                    ref.read(teacherProvider.notifier).editLastQuestion(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The question box. Its text mirrors the controller's draft both ways, so the draft
/// survives tab switches and reader round trips for the current learner.
class _Composer extends ConsumerStatefulWidget {
  const _Composer({required this.scope, required this.focusNode});

  final TutorScope? scope;
  final FocusNode focusNode;

  @override
  ConsumerState<_Composer> createState() => _ComposerState();
}

class _ComposerState extends ConsumerState<_Composer> {
  late final TextEditingController _text;

  @override
  void initState() {
    super.initState();
    _text = TextEditingController(text: ref.read(teacherProvider).draft);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _send() {
    if (widget.scope case final scope?) {
      // Close the keyboard so the answer and its sources are not hidden behind it, and
      // drop the field from the route's focus history so returning from a source page
      // does not reopen it.
      FocusManager.instance.primaryFocus?.unfocus();
      ref.read(teacherProvider.notifier).send(scope);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    ref.listen(teacherProvider.select((s) => s.draft), (_, draft) {
      if (_text.text != draft) {
        _text.value = TextEditingValue(
          text: draft,
          selection: TextSelection.collapsed(offset: draft.length),
        );
      }
    });
    final ready = ref.watch(
      teacherProvider.select(
        (s) => s.draft.trim().isNotEmpty && s.turn is! TurnSending,
      ),
    );
    final following = ref.watch(
      teacherProvider.select(
        (s) =>
            s.followUp != null &&
            s.followUp!.scope == widget.scope &&
            s.turn is TurnAnswered &&
            !s.checkingAnswer,
      ),
    );
    final canSend = ready && widget.scope != null;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(top: BorderSide(color: p.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Space.lg,
          Space.sm,
          Space.md,
          Space.sm,
        ),
        // On wide screens the composer keeps the page's measure, under the conversation.
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Breakpoints.mainColumn),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    focusNode: widget.focusNode,
                    controller: _text,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.newline,
                    onChanged: ref.read(teacherProvider.notifier).setDraft,
                    decoration: InputDecoration(
                      labelText: following
                          ? l10n.teacherFollowUpComposer
                          : l10n.teacherComposerLabel,
                      suffixIcon: following
                          ? IconButton(
                              onPressed: ref
                                  .read(teacherProvider.notifier)
                                  .clearFollowUp,
                              tooltip: l10n.teacherNewQuestion,
                              icon: const Icon(Icons.close),
                            )
                          : null,
                      hintText: l10n.teacherComposerHint,
                      hintMaxLines: 2,
                    ),
                  ),
                ),
                const SizedBox(width: Space.xs),
                IconButton(
                  key: const ValueKey('teacher-voice'),
                  tooltip: l10n.voiceTitle,
                  onPressed: () async {
                    final words = await showVoiceInput(
                      context,
                      Localizations.localeOf(context).languageCode == 'bn'
                          ? 'bn'
                          : 'en',
                    );
                    if (words != null && mounted) {
                      ref.read(teacherProvider.notifier).setDraft(words);
                      widget.focusNode.requestFocus();
                    }
                  },
                  style: IconButton.styleFrom(minimumSize: const Size(48, 52)),
                  icon: const Icon(Icons.mic_none),
                ),
                if (ref.watch(studyToolsProvider) != null) ...[
                  const SizedBox(width: Space.xs),
                  IconButton(
                    tooltip: l10n.mathTitle,
                    onPressed: () => context.push(Routes.math),
                    style: IconButton.styleFrom(
                      minimumSize: const Size(48, 52),
                    ),
                    icon: const Icon(Icons.calculate_outlined),
                  ),
                ],
                if (ref.watch(photoStoreProvider) != null) ...[
                  const SizedBox(width: Space.xs),
                  IconButton(
                    tooltip: l10n.photoTitle,
                    onPressed: () => context.push(Routes.photo),
                    style: IconButton.styleFrom(
                      minimumSize: const Size(48, 52),
                    ),
                    icon: const Icon(Icons.photo_camera_outlined),
                  ),
                ],
                const SizedBox(width: Space.sm),
                IconButton.filled(
                  tooltip: l10n.teacherSend,
                  onPressed: canSend ? _send : null,
                  style: IconButton.styleFrom(minimumSize: const Size(52, 52)),
                  icon: const Icon(Icons.arrow_upward),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
