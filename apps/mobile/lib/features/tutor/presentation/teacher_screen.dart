import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/models.dart';
import '../../../core/content/scope.dart';
import '../../../core/content/source_credit.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/photo/photo_questions.dart';
import '../../../core/progress/reader_position.dart';
import '../../../core/study/study_tools.dart';
import '../../../design/aurora/aurora_motion.dart';
import '../../../design/aurora/aurora_v3_components.dart';
import '../../../design/aurora/aurora_v3_motion.dart';
import '../../../design/aurora/aurora_v3_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/adhyay_button.dart';
import '../../../shared/widgets/catalogue_problem.dart';
import '../../../shared/widgets/evidence_plate.dart';
import '../../../shared/widgets/notices.dart';
import '../../../shared/widgets/source_credit.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/tab_page.dart';
import '../application/teacher_controller.dart';
import '../data/tutor_repository.dart';
import 'voice_widgets.dart';

export '../../../shared/widgets/evidence_plate.dart' show EvidencePlate;

/// Flagship Aurora 3.0 AI Teacher workspace: curriculum-grounded tutoring with
/// real textbook provenance, semantic answer verification states, and side-by-side
/// source evidence on wide screens.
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
    final v3 = AuroraV3Theme.of(context);
    final largeText = auroraLargeText(context);
    final demoNotice = ref.watch(usesApiProvider)
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: AuroraSpace.md),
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
    final hasBackToReading =
        position != null &&
        available != null &&
        available.chapters.any((entry) => entry.$1.id == position.chapterId);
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
      atmospheric: false,
      maxContentWidth: Breakpoints.mainColumn,
      bottom: _Composer(scope: scope, focusNode: _composerFocus),
      aside: sources,
      children: [
        if (answerUnavailable)
          const Padding(
            padding: EdgeInsets.only(top: AuroraSpace.md),
            child: SourceUnavailable(),
          ),
        if (turn is TurnIdle && !largeText && !answerUnavailable)
          _WelcomeHero(
            scope: scope,
            chapterCount: available?.chapters.length,
            readingPosition: hasBackToReading ? position : null,
          ),
        ?demoNotice,
        if (outline case AsyncError(:final error))
          ?catalogueProblem(context, error),
        if (scope != null && available != null) ...[
          const SizedBox(height: AuroraSpace.md),
          _LearningContext(
            key: ValueKey((scope.book.id, scope.book.revisionId)),
            scope: scope,
            chapters: available.chapters.map((entry) => entry.$1),
          ),
        ],
        if (hasBackToReading && turn is! TurnIdle)
          Padding(
            padding: const EdgeInsets.only(top: AuroraSpace.xs),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => context.go(position.location),
                style: TextButton.styleFrom(
                  foregroundColor: v3.actionText,
                  minimumSize: const Size(
                    AuroraV3Theme.minTouchTarget,
                    AuroraV3Theme.minTouchTarget,
                  ),
                ),
                icon: const Icon(Icons.menu_book_outlined, size: 18),
                label: Text(l10n.teacherBackToReading),
              ),
            ),
          ),
        if (turn is TurnIdle && largeText && !answerUnavailable)
          _WelcomeHero(
            scope: scope,
            chapterCount: available?.chapters.length,
            readingPosition: hasBackToReading ? position : null,
          ),
        const SizedBox(height: AuroraSpace.md),
        switch (turn) {
          TurnIdle() when scope?.book.isDemonstration == true => _Suggestions(
            chapterId: scope!.chapter.id,
            onPick: (prompt) {
              ref.read(teacherProvider.notifier).setDraft(prompt);
              _composerFocus.requestFocus();
            },
          ),
          TurnIdle() => const SizedBox.shrink(),
          (TutorAttempt attempt, String? stage) => _Sending(
            attempt: attempt,
            stage: stage,
          ),
          TurnAnswered(:final question) when checkingAnswer => _CheckingAccess(
            question: question,
          ),
          TurnAnswered(:final question, :final answer, :final book)
              when answer.hasClaims && _withheld(answer, book) =>
            _Withheld(question: question),
          TurnAnswered(
            :final question,
            :final answer,
            :final isMock,
            :final book,
            :final attempt,
          )
              when answer.hasClaims =>
            _Answer(
              question: question,
              answer: answer,
              isMock: isMock,
              book: book,
              onFollowUp:
                  scope != null &&
                      attempt != null &&
                      attempt.scope == scope &&
                      attempt.turnId != null &&
                      attempt.sessionId != null
                  ? () {
                      ref.read(teacherProvider.notifier).prepareFollowUp(scope);
                      _composerFocus.requestFocus();
                    }
                  : null,
            ),
          TurnAnswered(:final question, :final answer) => _Abstained(
            question: question,
            answer: answer,
            scope: scope,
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

/// Keeps the tutor scoped to a chapter in the active book: the learner's choice if it
/// still belongs to this book, else the chapter they are reading, else the first chapter.
TutorScope? _scopeIn(
  WidgetRef ref,
  BookOutline outline,
  TutorScope? chosen,
  ReaderPosition? position,
) {
  final book = outline.book;
  if (chosen != null &&
      chosen.book.id == book.id &&
      chosen.book.revisionId == book.revisionId &&
      outline.chapters.any((c) => c.$1.id == chosen.chapter.id)) {
    return chosen;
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

/// Flagship Aurora 3.0 welcome hero with AI Teacher identity, live curriculum metadata,
/// and quick learning actions connected strictly to real working routes.
class _WelcomeHero extends ConsumerWidget {
  const _WelcomeHero({
    required this.scope,
    required this.chapterCount,
    required this.readingPosition,
  });

  final TutorScope? scope;
  final int? chapterCount;
  final ReaderPosition? readingPosition;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final hasPhoto = ref.watch(photoStoreProvider) != null;
    final hasMath = ref.watch(studyToolsProvider) != null;
    final currentScope = scope;

    return Padding(
      padding: const EdgeInsets.only(top: AuroraSpace.md),
      child: AuroraLearningCard(
        variant: AuroraCardVariant.elevated,
        padding: EdgeInsets.zero,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(
                color: v3.aiContent.accent.withValues(alpha: 0.7),
                width: 3,
              ),
            ),
          ),
          padding: const EdgeInsets.all(AuroraSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const AuroraTeacherIdentity(size: 56),
                  const SizedBox(width: AuroraSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AuroraBadge(
                          label: l10n.teacherWorkspace,
                          icon: Icons.auto_awesome_rounded,
                          tone: v3.aiContent,
                        ),
                        if (currentScope != null) ...[
                          const SizedBox(height: AuroraSpace.xxs),
                          Text(
                            l10n.bookMeta(
                              localDigits(
                                context,
                                currentScope.book.grades.join(', '),
                              ),
                              localDigits(
                                context,
                                currentScope.book.editionYear,
                              ),
                            ),
                            style: v3.typography.caption.copyWith(
                              color: v3.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AuroraSpace.md),
              Semantics(
                header: true,
                child: Text(
                  l10n.teacherEmptyTitle,
                  style: v3.typography.headline.copyWith(color: v3.textPrimary),
                  textScaler: headingScaler(context),
                ),
              ),
              const SizedBox(height: AuroraSpace.xs),
              Text(
                l10n.teacherEmptyBody,
                style: v3.typography.body.copyWith(color: v3.textSecondary),
              ),
              if (currentScope != null) ...[
                const SizedBox(height: AuroraSpace.md),
                Wrap(
                  spacing: AuroraSpace.xs,
                  runSpacing: AuroraSpace.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    AuroraBadge(
                      label: currentScope.book.title,
                      icon: Icons.menu_book_rounded,
                      tone: v3.verifiedEvidence,
                    ),
                    if (currentScope.book.isDemonstration) const DemoBadge(),
                  ],
                ),
              ],
              const SizedBox(height: AuroraSpace.md),
              Wrap(
                spacing: AuroraSpace.xs,
                runSpacing: AuroraSpace.xs,
                children: [
                  if (readingPosition != null)
                    _QuickWorkspaceChip(
                      icon: Icons.menu_book_outlined,
                      label: l10n.teacherBackToReading,
                      tone: v3.learningProgress,
                      onTap: () => context.go(readingPosition!.location),
                    ),
                  if (hasPhoto)
                    _QuickWorkspaceChip(
                      icon: Icons.photo_camera_outlined,
                      label: l10n.photoTitle,
                      tone: v3.aiContent,
                      onTap: () => context.push(Routes.photo),
                    ),
                  if (hasMath)
                    _QuickWorkspaceChip(
                      icon: Icons.calculate_outlined,
                      label: l10n.mathTitle,
                      tone: v3.simulation,
                      onTap: () => context.push(Routes.math),
                    ),
                  _QuickWorkspaceChip(
                    icon: Icons.auto_stories_outlined,
                    label: l10n.learnTitle,
                    tone: v3.verifiedEvidence,
                    onTap: () => context.go(Routes.learn),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickWorkspaceChip extends StatelessWidget {
  const _QuickWorkspaceChip({
    required this.icon,
    required this.label,
    required this.tone,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final AuroraSemanticTone tone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: () {
        AuroraHaptics.trigger(AuroraHapticKind.selection);
        onTap();
      },
      child: InkWell(
        borderRadius: BorderRadius.circular(AuroraRadius.pill),
        onTap: () {
          AuroraHaptics.trigger(AuroraHapticKind.selection);
          onTap();
        },
        child: Container(
          constraints: const BoxConstraints(
            minHeight: AuroraV3Theme.minTouchTarget,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AuroraSpace.sm,
            vertical: AuroraSpace.xs,
          ),
          decoration: BoxDecoration(
            color: tone.surface,
            borderRadius: BorderRadius.circular(AuroraRadius.pill),
            border: Border.all(color: tone.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: AuroraIconSize.sm, color: tone.foreground),
              const SizedBox(width: AuroraSpace.xs),
              Flexible(
                child: Text(
                  label,
                  style: v3.typography.label.copyWith(color: tone.foreground),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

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
    final v3 = AuroraV3Theme.of(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AuroraRadius.lg),
      side: BorderSide(color: v3.borderSubtle),
    );
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        expansionAnimationStyle: AuroraMotion.feedback.style(context),
        shape: shape,
        collapsedShape: shape,
        backgroundColor: v3.surface,
        collapsedBackgroundColor: v3.surface,
        iconColor: v3.actionText,
        collapsedIconColor: v3.textSecondary,
        leading: auroraLargeText(context)
            ? null
            : Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: v3.verifiedEvidence.surface,
                  borderRadius: BorderRadius.circular(AuroraRadius.sm),
                  border: Border.all(color: v3.verifiedEvidence.border),
                ),
                child: Icon(
                  Icons.menu_book_outlined,
                  color: v3.verifiedEvidence.foreground,
                  size: AuroraIconSize.md,
                ),
              ),
        title: Text(
          l10n.teacherContext,
          style: v3.typography.labelLarge.copyWith(color: v3.textPrimary),
        ),
        subtitle: Text(
          scope.pageId == null
              ? _scopeName(scope)
              : '${_scopeName(scope)}\n${l10n.teacherPageScope}',
          style: v3.typography.caption.copyWith(color: v3.textSecondary),
        ),
        children: [
          Divider(color: v3.divider, height: 1),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 4),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                l10n.teacherChangeContext,
                style: v3.typography.overline,
              ),
            ),
          ),
          for (final chapter in chapters)
            ListTile(
              minTileHeight: AuroraV3Theme.minTouchTarget,
              title: Text(
                chapter.title,
                style: v3.typography.body.copyWith(
                  color: chapter.id == scope.chapter.id
                      ? v3.actionText
                      : v3.textPrimary,
                  fontWeight: chapter.id == scope.chapter.id
                      ? FontWeight.w700
                      : FontWeight.w400,
                ),
              ),
              selected: chapter.id == scope.chapter.id,
              trailing: chapter.id == scope.chapter.id
                  ? Icon(
                      Icons.check_circle_rounded,
                      color: v3.learningProgress.foreground,
                    )
                  : null,
              onTap: () {
                AuroraHaptics.trigger(AuroraHapticKind.selection);
                ref
                    .read(teacherProvider.notifier)
                    .setScope(scopeFor(ref, scope.book, chapter));
              },
            ),
          const SizedBox(height: AuroraSpace.xs),
        ],
      ),
    );
  }
}

/// Student question heading: flush-aligned with the main answer/evidence column so
/// reading scan-lines and phone column alignment stay crisp.
class _QuestionHeading extends StatelessWidget {
  const _QuestionHeading(this.question);

  final String question;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.person_outline_rounded, size: 16, color: v3.actionText),
            const SizedBox(width: AuroraSpace.xxs),
            Flexible(
              child: Text(
                l10n.teacherComposerLabel,
                style: v3.typography.label.copyWith(color: v3.actionText),
              ),
            ),
          ],
        ),
        const SizedBox(height: AuroraSpace.xxs),
        Semantics(
          header: true,
          child: Text(
            question,
            style: v3.typography.titleLarge.copyWith(color: v3.textPrimary),
            textScaler: headingScaler(context),
          ),
        ),
        const SizedBox(height: AuroraSpace.md),
      ],
    );
  }
}

/// Prepared demo questions (scoped strictly to chapters that support them).
class _Suggestions extends ConsumerWidget {
  const _Suggestions({required this.chapterId, required this.onPick});

  final String chapterId;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final suggestions =
        ref.watch(tutorSuggestionsProvider(chapterId)).asData?.value ??
        const [];
    if (suggestions.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AuroraV3SectionHeader(title: l10n.teacherSuggestions),
        const SizedBox(height: AuroraSpace.sm),
        for (var i = 0; i < suggestions.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: AuroraSpace.xs),
            child: AuroraStaggeredEntrance(
              index: i,
              child: AuroraInteractiveCard(
                onTap: () => onPick(suggestions[i]),
                borderRadius: BorderRadius.circular(AuroraRadius.md),
                semanticLabel: suggestions[i],
                child: Container(
                  constraints: const BoxConstraints(
                    minHeight: AuroraV3Theme.minTouchTarget,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AuroraSpace.md,
                    vertical: AuroraSpace.sm,
                  ),
                  decoration: BoxDecoration(
                    color: v3.surface,
                    borderRadius: BorderRadius.circular(AuroraRadius.md),
                    border: Border.all(color: v3.borderSubtle),
                    boxShadow: v3.elevation.subtle,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.auto_awesome_outlined,
                        size: 18,
                        color: v3.aiContent.foreground,
                      ),
                      const SizedBox(width: AuroraSpace.sm),
                      Expanded(
                        child: Text(
                          suggestions[i],
                          style: v3.typography.body.copyWith(
                            color: v3.textPrimary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(width: AuroraSpace.sm),
                      Icon(
                        Icons.north_east_rounded,
                        size: 18,
                        color: v3.actionText,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Truthful answer-generation progress strictly bound to contract SSE stages
/// (`retrieving`, `verifying`, `answering`) or a generic starting state when unset.
class _Sending extends ConsumerWidget {
  const _Sending({required this.attempt, required this.stage});

  final TutorAttempt attempt;
  final String? stage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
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
          AuroraLearningCard(
            variant: AuroraCardVariant.elevated,
            padding: const EdgeInsets.all(AuroraSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const AuroraTeacherIdentity(size: 38, active: true),
                    const SizedBox(width: AuroraSpace.sm),
                    Expanded(
                      child: ExcludeSemantics(
                        child: Text(
                          l10n.teacherWorkspace,
                          style: v3.typography.titleSmall.copyWith(
                            color: v3.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AuroraSpace.md),
                for (var i = 0; i < labels.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AuroraSpace.sm),
                    child: ExcludeSemantics(
                      child: Row(
                        children: [
                          SizedBox.square(
                            dimension: 22,
                            child: i < at
                                ? Icon(
                                    Icons.check_circle_rounded,
                                    size: 22,
                                    color: v3.correct.accent,
                                  )
                                : i == at
                                ? CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: v3.aiContent.accent,
                                    // Reduced motion: a static ring instead of a spinner.
                                    value: auroraLoadingValue(context),
                                  )
                                : Icon(
                                    Icons.radio_button_unchecked,
                                    size: 20,
                                    color: v3.borderStrong,
                                  ),
                          ),
                          const SizedBox(width: AuroraSpace.sm),
                          Expanded(
                            child: Text(
                              labels[i],
                              style: v3.typography.body.copyWith(
                                color: i <= at
                                    ? v3.textPrimary
                                    : v3.textSecondary,
                                fontWeight: i == at
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: AuroraSpace.xs),
                ExcludeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: double.infinity,
                        height: 10,
                        decoration: BoxDecoration(
                          color: v3.surfaceSubtle,
                          borderRadius: BorderRadius.circular(AuroraRadius.sm),
                        ),
                      ),
                      const SizedBox(height: AuroraSpace.xs),
                      Container(
                        width: 200,
                        height: 10,
                        decoration: BoxDecoration(
                          color: v3.surfaceSubtle,
                          borderRadius: BorderRadius.circular(AuroraRadius.sm),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AuroraSpace.md),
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
          ),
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
    final v3 = AuroraV3Theme.of(context);
    final p = context.palette;
    return Container(
      margin: const EdgeInsets.only(top: AuroraSpace.md),
      padding: const EdgeInsets.all(AuroraSpace.md),
      decoration: BoxDecoration(
        color: v3.surfaceSubtle,
        borderRadius: BorderRadius.circular(AuroraRadius.md),
        border: Border.all(color: v3.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.teacherPartial,
            style: v3.typography.label.copyWith(color: v3.textSecondary),
          ),
          const SizedBox(height: AuroraSpace.xs),
          Text(draft, style: readingStyle(p).copyWith(color: v3.textSecondary)),
        ],
      ),
    );
  }
}

class _CheckingAccess extends StatelessWidget {
  const _CheckingAccess({required this.question});

  final String question;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _QuestionHeading(question),
        AuroraLearningCard(
          variant: AuroraCardVariant.outlined,
          padding: const EdgeInsets.all(AuroraSpace.md),
          child: Semantics(
            liveRegion: true,
            child: Row(
              children: [
                Icon(
                  Icons.verified_user_outlined,
                  size: 20,
                  color: v3.verifiedEvidence.foreground,
                ),
                const SizedBox(width: AuroraSpace.sm),
                Expanded(
                  child: Text(
                    l10n.teacherCheckingAccess,
                    style: v3.typography.body.copyWith(color: v3.textPrimary),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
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

  AuroraSemanticTone _toneFor(AuroraV3Theme v3, AnswerKind kind) =>
      switch (kind) {
        AnswerKind.checkedExplanation => v3.aiContent,
        AnswerKind.textbookExcerpt => v3.verifiedEvidence,
        AnswerKind.misconceptionCorrected ||
        AnswerKind.explanationUnavailable ||
        AnswerKind.usageLimitReached => v3.warning,
        AnswerKind.insufficientEvidence => v3.verifiedEvidence,
      };

  Future<void> _copyAnswer(BuildContext context) async {
    final body = answer.claims.map((c) => c.text).join('\n\n');
    await Clipboard.setData(ClipboardData(text: body));
    AuroraHaptics.trigger(AuroraHapticKind.success);
    if (!context.mounted) return;
    final bn = Localizations.localeOf(context).languageCode == 'bn';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(bn ? 'উত্তর কপি করা হয়েছে' : 'Answer copied'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final p = context.palette;
    final (:byId, :order) = _sourceOrder(answer);
    final pages = {for (final id in order) byId[id]!.sourcePageId}.length;
    final tone = _toneFor(v3, answer.kind);
    final bn = Localizations.localeOf(context).languageCode == 'bn';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _QuestionHeading(question),
        // A notice means the server chose the textbook instead of AI: it is not a demo answer.
        if (isMock && answer.notice == null)
          Padding(
            padding: const EdgeInsets.only(bottom: AuroraSpace.sm),
            child: Wrap(
              spacing: AuroraSpace.xs,
              runSpacing: AuroraSpace.xxs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const DemoBadge(),
                Text(l10n.teacherDemoAnswer, style: v3.typography.caption),
              ],
            ),
          ),
        AuroraStaggeredEntrance(
          index: 0,
          offsetY: 8,
          child: AuroraAiResponseCard(
            tone: tone,
            headerWidget: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!isMock || answer.notice != null) ...[
                  AnswerKindNote(kind: answer.kind),
                  const SizedBox(height: AuroraSpace.sm),
                ],
                Wrap(
                  spacing: AuroraSpace.xs,
                  runSpacing: AuroraSpace.xxs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    AuroraBadge(
                      label: pages == 1
                          ? l10n.teacherAnswerFromOne
                          : l10n.teacherAnswerFrom(localDigits(context, pages)),
                      icon: Icons.menu_book_outlined,
                      tone: v3.verifiedEvidence,
                    ),
                    if (answer.status == 'partial')
                      AuroraBadge(
                        label: bn ? 'আংশিক উত্তর' : 'Partial answer',
                        icon: Icons.info_outline,
                        tone: v3.warning,
                      ),
                  ],
                ),
              ],
            ),
            content: SelectionArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Divider(color: v3.divider, height: 1),
                  const SizedBox(height: AuroraSpace.md),
                  for (var idx = 0; idx < answer.claims.length; idx++)
                    _EducationalClaim(
                      claim: answer.claims[idx],
                      order: order,
                      palette: p,
                      isLast: idx == answer.claims.length - 1,
                    ),
                  if (answer.limitations.isNotEmpty) ...[
                    const SizedBox(height: AuroraSpace.sm),
                    Container(
                      padding: const EdgeInsets.all(AuroraSpace.sm),
                      decoration: BoxDecoration(
                        color: v3.warning.surface,
                        borderRadius: BorderRadius.circular(AuroraRadius.md),
                        border: Border.all(color: v3.warning.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final limitation in answer.limitations)
                            Text(
                              limitation,
                              style: v3.typography.body.copyWith(
                                color: v3.warning.foreground,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: AuroraSpace.sm),
        Wrap(
          spacing: AuroraSpace.xs,
          runSpacing: AuroraSpace.xxs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (onFollowUp != null)
              TextButton.icon(
                onPressed: onFollowUp,
                style: TextButton.styleFrom(
                  foregroundColor: v3.aiContent.foreground,
                  minimumSize: const Size(
                    AuroraV3Theme.minTouchTarget,
                    AuroraV3Theme.minTouchTarget,
                  ),
                ),
                icon: const Icon(Icons.reply_rounded, size: 18),
                label: Text(l10n.teacherFollowUp),
              ),
            TextButton.icon(
              onPressed: () =>
                  ref.read(teacherProvider.notifier).editLastQuestion(),
              style: TextButton.styleFrom(
                foregroundColor: v3.actionText,
                minimumSize: const Size(
                  AuroraV3Theme.minTouchTarget,
                  AuroraV3Theme.minTouchTarget,
                ),
              ),
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: Text(l10n.teacherEditQuestion),
            ),
            TextButton.icon(
              onPressed: () => _copyAnswer(context),
              style: TextButton.styleFrom(
                foregroundColor: v3.textSecondary,
                minimumSize: const Size(
                  AuroraV3Theme.minTouchTarget,
                  AuroraV3Theme.minTouchTarget,
                ),
              ),
              icon: const Icon(Icons.copy_outlined, size: 18),
              label: Text(bn ? 'কপি' : 'Copy'),
            ),
            ListenBar(text: answer.claims.map((c) => c.text).join('\n')),
          ],
        ),
        const SizedBox(height: AuroraSpace.md),
      ],
    );
  }
}

/// Renders one verified claim cleanly as readable prose, structured step/bullet, or
/// highlighted chemical/mathematical equation while keeping exact inline `[1]` source
/// marks and selectable text.
class _EducationalClaim extends StatelessWidget {
  const _EducationalClaim({
    required this.claim,
    required this.order,
    required this.palette,
    required this.isLast,
  });

  final Claim claim;
  final List<String> order;
  final AdhyayPalette palette;
  final bool isLast;

  static final _equationHint = RegExp(r'(→|⇒|⇌|[₀-₉²³]|\s=\s)');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final textTheme = Theme.of(context).textTheme;
    final hasEquation = _equationHint.hasMatch(claim.text);

    final rich = Text.rich(
      TextSpan(
        style: readingStyle(palette).copyWith(
          color: v3.textPrimary,
          fontFeatures: hasEquation
              ? const [FontFeature.tabularFigures()]
              : null,
        ),
        children: [
          TextSpan(text: claim.text),
          for (final id in claim.citationIds)
            if (order.indexOf(id) case final i when i >= 0)
              // A reference mark, not a control: the EvidencePlate opens the page.
              TextSpan(
                text: '⁠ [${localDigits(context, i + 1)}]',
                semanticsLabel:
                    ' ${l10n.teacherSourceMark(localDigits(context, i + 1))}',
                style: textTheme.labelLarge!.copyWith(
                  color: v3.verifiedEvidence.foreground,
                  fontWeight: FontWeight.w700,
                ),
              ),
        ],
      ),
    );

    if (hasEquation) {
      return Padding(
        padding: EdgeInsets.only(bottom: isLast ? 0 : AuroraSpace.md),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AuroraSpace.md,
            vertical: AuroraSpace.sm,
          ),
          decoration: BoxDecoration(
            color: v3.surfaceSubtle,
            borderRadius: BorderRadius.circular(AuroraRadius.md),
            border: Border(
              left: BorderSide(color: v3.simulation.accent, width: 3),
            ),
          ),
          child: rich,
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : AuroraSpace.md),
      child: rich,
    );
  }
}

/// What kind of answer this is (Phase E-02): an AI explanation that passed the checks, the
/// textbook's own words, a misconception correction, or textbook mode because AI is
/// unavailable or the limit is reached. Icon and colour repeat the text; they never carry
/// meaning alone.
class AnswerKindNote extends StatelessWidget {
  const AnswerKindNote({super.key, required this.kind});

  final AnswerKind kind;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final (icon, tone, title, detail) = switch (kind) {
      AnswerKind.checkedExplanation => (
        Icons.fact_check_outlined,
        v3.aiContent,
        l10n.teacherKindChecked,
        l10n.teacherKindCheckedDetail,
      ),
      AnswerKind.textbookExcerpt => (
        Icons.menu_book_outlined,
        v3.verifiedEvidence,
        l10n.teacherKindTextbook,
        l10n.teacherKindTextbookDetail,
      ),
      AnswerKind.explanationUnavailable => (
        Icons.cloud_off_outlined,
        v3.warning,
        l10n.teacherKindUnavailable,
        l10n.teacherKindUnavailableDetail,
      ),
      AnswerKind.usageLimitReached => (
        Icons.hourglass_bottom_outlined,
        v3.warning,
        l10n.teacherKindLimit,
        l10n.teacherKindLimitDetail,
      ),
      AnswerKind.misconceptionCorrected => (
        Icons.lightbulb_outline,
        v3.warning,
        l10n.teacherKindCorrection,
        l10n.teacherKindCorrectionDetail,
      ),
      AnswerKind.insufficientEvidence => (
        Icons.search_off,
        v3.verifiedEvidence,
        l10n.teacherAbstainTitle,
        null,
      ),
    };
    return Semantics(
      container: true,
      liveRegion: true,
      label: detail == null ? title : '$title. $detail',
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.all(AuroraSpace.sm),
          decoration: BoxDecoration(
            color: tone.surface,
            borderRadius: BorderRadius.circular(AuroraRadius.md),
            border: Border.all(color: tone.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: tone.foreground),
              const SizedBox(width: AuroraSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: v3.typography.labelLarge.copyWith(
                        color: tone.foreground,
                      ),
                    ),
                    if (detail != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        detail,
                        style: v3.typography.caption.copyWith(
                          color: v3.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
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

/// The answer's sources, each an Aurora 3.0 [EvidencePlate] that previews or opens its
/// original textbook page. Below the answer on phones; beside it on wide screens.
class _AnswerSources extends StatelessWidget {
  const _AnswerSources({super.key, required this.answer, required this.book});

  final TutorAnswer answer;
  final Book? book;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final (:byId, :order) = _sourceOrder(answer);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AuroraSpace.md),
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  l10n.teacherSourcesTitle,
                  style: v3.typography.titleLarge,
                ),
              ),
            ),
            AuroraBadge(
              label: localDigits(context, order.length),
              icon: Icons.verified_outlined,
              tone: v3.verifiedEvidence,
            ),
          ],
        ),
        const SizedBox(height: AuroraSpace.sm),
        for (var i = 0; i < order.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: AuroraSpace.md),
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
    final v3 = AuroraV3Theme.of(context);
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _QuestionHeading(question),
          AuroraLearningCard(
            variant: AuroraCardVariant.elevated,
            padding: const EdgeInsets.all(AuroraSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (answer.notice != null) ...[
                  AnswerKindNote(kind: answer.kind),
                  const SizedBox(height: AuroraSpace.md),
                ],
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: v3.surfaceSubtle,
                    borderRadius: BorderRadius.circular(AuroraRadius.md),
                    border: Border.all(color: v3.borderSubtle),
                  ),
                  child: Icon(
                    Icons.search_off_rounded,
                    size: 24,
                    color: v3.textPrimary,
                  ),
                ),
                const SizedBox(height: AuroraSpace.sm),
                Text(l10n.teacherAbstainTitle, style: v3.typography.titleLarge),
                const SizedBox(height: AuroraSpace.xs),
                if (scope case final current?)
                  Text(
                    l10n.teacherAbstainBody(_scopeName(current)),
                    style: v3.typography.body.copyWith(color: v3.textSecondary),
                  ),
                for (final limitation in answer.limitations) ...[
                  const SizedBox(height: AuroraSpace.xs),
                  Text(
                    limitation,
                    style: v3.typography.body.copyWith(color: v3.textSecondary),
                  ),
                ],
                const SizedBox(height: AuroraSpace.lg),
                Wrap(
                  spacing: AuroraSpace.sm,
                  runSpacing: AuroraSpace.sm,
                  children: [
                    AdhyayButton(
                      label: l10n.teacherEditQuestion,
                      icon: Icons.edit_outlined,
                      variant: AdhyayButtonVariant.secondary,
                      onPressed: () =>
                          ref.read(teacherProvider.notifier).editLastQuestion(),
                    ),
                    // A sum with new numbers is not in the book: the safe solver can still work it out.
                    if (RegExp(r'[0-9০-৯]').hasMatch(question) &&
                        RegExp(r'[-+×÷*/=%]').hasMatch(question))
                      AdhyayButton(
                        label: l10n.mathSolve,
                        icon: Icons.calculate_outlined,
                        variant: AdhyayButtonVariant.secondary,
                        onPressed: () =>
                            context.push(Routes.math, extra: question),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AuroraSpace.lg),
          if (scope case final current?)
            _Suggestions(
              chapterId: current.chapter.id,
              onPick: (prompt) =>
                  ref.read(teacherProvider.notifier).setDraft(prompt),
            ),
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
    final v3 = AuroraV3Theme.of(context);
    final code = error is ApiException ? (error as ApiException).code : null;
    final offline = code == ApiErrorCode.network;
    final cancelled = code == ApiErrorCode.cancelled;
    final tone = cancelled ? v3.warning : v3.mistake;

    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _QuestionHeading(question),
          AuroraLearningCard(
            variant: AuroraCardVariant.tinted,
            tone: tone,
            padding: const EdgeInsets.all(AuroraSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  cancelled
                      ? Icons.pause_circle_outline
                      : offline
                      ? Icons.wifi_off
                      : Icons.error_outline,
                  size: 30,
                  color: tone.foreground,
                ),
                const SizedBox(height: AuroraSpace.sm),
                Text(
                  cancelled
                      ? l10n.teacherCancelledTitle
                      : offline
                      ? l10n.teacherOfflineTitle
                      : l10n.teacherFailedTitle,
                  style: v3.typography.titleLarge.copyWith(
                    color: tone.foreground,
                  ),
                ),
                const SizedBox(height: AuroraSpace.xs),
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
                  style: v3.typography.body.copyWith(color: v3.textPrimary),
                ),
                const SizedBox(height: AuroraSpace.lg),
                Wrap(
                  spacing: AuroraSpace.sm,
                  runSpacing: AuroraSpace.sm,
                  children: [
                    AdhyayButton(
                      label: l10n.retry,
                      icon: Icons.refresh,
                      onPressed: () =>
                          ref.read(teacherProvider.notifier).retry(),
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
          ),
        ],
      ),
    );
  }
}

/// Intelligent Aurora 3.0 composer: keyboard-aware, draft-preserving, compact-phone
/// safe (including 200% text scaling), with real Voice, Math Solver, and Snap & Solve tools.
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
      AuroraHaptics.trigger(AuroraHapticKind.light);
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
    final v3 = AuroraV3Theme.of(context);
    final largeText = auroraLargeText(context);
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
    final hasMath = ref.watch(studyToolsProvider) != null;
    final hasPhoto = ref.watch(photoStoreProvider) != null;

    final field = TextField(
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
                onPressed: ref.read(teacherProvider.notifier).clearFollowUp,
                tooltip: l10n.teacherNewQuestion,
                icon: const Icon(Icons.close),
              )
            : null,
        hintText: l10n.teacherComposerHint,
        hintMaxLines: 2,
      ),
    );

    final voiceButton = IconButton(
      key: const ValueKey('teacher-voice'),
      tooltip: l10n.voiceTitle,
      onPressed: () async {
        final words = await showVoiceInput(
          context,
          Localizations.localeOf(context).languageCode == 'bn' ? 'bn' : 'en',
        );
        if (words != null && mounted) {
          ref.read(teacherProvider.notifier).setDraft(words);
          widget.focusNode.requestFocus();
        }
      },
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: v3.textSecondary,
      ),
      icon: const Icon(Icons.mic_none_rounded),
    );

    final mathButton = hasMath
        ? IconButton(
            tooltip: l10n.mathTitle,
            onPressed: () => context.push(Routes.math),
            style: IconButton.styleFrom(
              minimumSize: const Size(48, 48),
              foregroundColor: v3.simulation.foreground,
            ),
            icon: const Icon(Icons.calculate_outlined),
          )
        : null;

    final photoButton = hasPhoto
        ? IconButton(
            tooltip: l10n.photoTitle,
            onPressed: () => context.push(Routes.photo),
            style: IconButton.styleFrom(
              minimumSize: const Size(48, 48),
              foregroundColor: v3.aiContent.foreground,
            ),
            icon: const Icon(Icons.photo_camera_outlined),
          )
        : null;

    final sendButton = IconButton.filled(
      tooltip: l10n.teacherSend,
      onPressed: canSend ? _send : null,
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        backgroundColor: v3.isDark
            ? v3.aiContent.accent
            : v3.aiContent.foreground,
        foregroundColor: v3.isDark ? const Color(0xFF0E0A24) : Colors.white,
      ),
      icon: const Icon(Icons.arrow_upward),
    );

    final compactTools =
        (hasMath || hasPhoto) &&
        (largeText || MediaQuery.sizeOf(context).width < 480);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: v3.surfaceElevated,
        border: Border(top: BorderSide(color: v3.borderSubtle)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AuroraSpace.md,
          AuroraSpace.xs,
          AuroraSpace.md,
          AuroraSpace.sm,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Breakpoints.mainColumn),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.scope != null && !largeText && !compactTools)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AuroraSpace.xs),
                    child: Row(
                      children: [
                        Icon(
                          following
                              ? Icons.reply_rounded
                              : Icons.menu_book_outlined,
                          size: 14,
                          color: following
                              ? v3.aiContent.foreground
                              : v3.verifiedEvidence.foreground,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            widget.scope!.chapter.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: v3.typography.caption.copyWith(
                              color: following
                                  ? v3.aiContent.foreground
                                  : v3.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (compactTools) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(child: field),
                      const SizedBox(width: AuroraSpace.xs),
                      sendButton,
                    ],
                  ),
                  const SizedBox(height: AuroraSpace.xxs),
                  Row(
                    children: [
                      if (widget.scope != null && !largeText) ...[
                        Icon(
                          following
                              ? Icons.reply_rounded
                              : Icons.menu_book_outlined,
                          size: 14,
                          color: following
                              ? v3.aiContent.foreground
                              : v3.verifiedEvidence.foreground,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            widget.scope!.chapter.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: v3.typography.caption.copyWith(
                              color: following
                                  ? v3.aiContent.foreground
                                  : v3.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ] else
                        const Spacer(),
                      voiceButton,
                      ?mathButton,
                      ?photoButton,
                    ],
                  ),
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(child: field),
                      const SizedBox(width: AuroraSpace.xxs),
                      voiceButton,
                      ?mathButton,
                      ?photoButton,
                      const SizedBox(width: AuroraSpace.xxs),
                      sendButton,
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
