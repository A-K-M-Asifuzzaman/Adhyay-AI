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
import '../data/answer_extras.dart';
import '../data/tutor_repository.dart';
import 'answer_extras_view.dart';
import 'tutor_advanced_widgets.dart';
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
    final usesApi = ref.watch(usesApiProvider);
    final demoNotice = usesApi
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: AuroraSpace.md),
            child: DemoNotice(
              l10n.teacherWorkspaceDemo,
              details: l10n.teacherDemoNotice,
            ),
          );
    final (
      chosen,
      checkingAnswer,
      answerUnavailable,
      historyTurns,
      activeSessionId,
      restoringSession,
      restoreError,
    ) = ref.watch(
      teacherProvider.select(
        (s) => (
          s.scope,
          s.checkingAnswer,
          s.answerUnavailable,
          s.historyTurns,
          s.activeSessionId,
          s.restoringSession,
          s.restoreError,
        ),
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
              !answer.hidesAnswer &&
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
        if (usesApi)
          Padding(
            padding: const EdgeInsets.only(top: AuroraSpace.xs),
            child: Wrap(
              spacing: AuroraSpace.xs,
              runSpacing: AuroraSpace.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton.icon(
                  key: const ValueKey('teacher-history-btn'),
                  onPressed: () => showTutorHistorySheet(context),
                  style: TextButton.styleFrom(
                    foregroundColor: v3.actionText,
                    minimumSize: const Size(
                      AuroraV3Theme.minTouchTarget,
                      AuroraV3Theme.minTouchTarget,
                    ),
                  ),
                  icon: const Icon(Icons.history_rounded, size: 18),
                  label: Text(l10n.tutorHistory),
                ),
                // Any book the learner holds, in any class or version.
                TextButton.icon(
                  key: const ValueKey('teacher-change-book'),
                  onPressed: () => context.push(Routes.teacherBooks),
                  style: TextButton.styleFrom(
                    foregroundColor: v3.actionText,
                    minimumSize: const Size(
                      AuroraV3Theme.minTouchTarget,
                      AuroraV3Theme.minTouchTarget,
                    ),
                  ),
                  icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                  label: Text(l10n.teacherChangeBook),
                ),
                if (turn is! TurnIdle || activeSessionId != null)
                  TextButton.icon(
                    key: const ValueKey('teacher-new-chat-btn'),
                    onPressed: () =>
                        ref.read(teacherProvider.notifier).newConversation(),
                    style: TextButton.styleFrom(
                      foregroundColor: v3.aiContent.foreground,
                      minimumSize: const Size(
                        AuroraV3Theme.minTouchTarget,
                        AuroraV3Theme.minTouchTarget,
                      ),
                    ),
                    icon: const Icon(Icons.add_comment_outlined, size: 18),
                    label: Text(l10n.tutorNewConversation),
                  ),
              ],
            ),
          ),
        if (restoringSession)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AuroraSpace.md),
            child: LinearProgressIndicator(),
          )
        else if (restoreError != null)
          Padding(
            padding: const EdgeInsets.only(top: AuroraSpace.md),
            child: AuroraV3ErrorState(
              title: l10n.tutorRestoreFailed,
              message:
                  restoreError is ApiException &&
                      restoreError.code == ApiErrorCode.forbidden
                  ? l10n.tutorRestoreUnavailable
                  : describeError(l10n, restoreError),
              retryLabel: l10n.retry,
              onRetry:
                  restoreError is ApiException &&
                      restoreError.code == ApiErrorCode.forbidden
                  ? null
                  : () => ref.read(teacherProvider.notifier).retryRestore(),
            ),
          )
        else if (usesApi &&
            activeSessionId != null &&
            turn is TurnAnswered &&
            turn.attempt == null)
          Padding(
            padding: const EdgeInsets.only(top: AuroraSpace.md),
            child: AuroraLearningCard(
              variant: AuroraCardVariant.tinted,
              tone: v3.aiContent,
              padding: const EdgeInsets.all(AuroraSpace.md),
              child: Text(
                l10n.tutorRestoreReadOnly,
                style: v3.typography.body.copyWith(color: v3.textPrimary),
              ),
            ),
          ),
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
          const TutorModeSelectorBar(),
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
        // Earlier turns quote the same pages: hidden while access is being checked.
        if (historyTurns.isNotEmpty && !checkingAnswer) ...[
          const SizedBox(height: AuroraSpace.md),
          for (final prior in historyTurns)
            _PriorTurnTile(
              record: prior,
              usesApi: usesApi,
              book: turn is TurnAnswered ? turn.book : scope?.book,
            ),
        ],
        const SizedBox(height: AuroraSpace.md),
        switch (turn) {
          TurnIdle()
              when scope?.book.isDemonstration == true &&
                  scope?.chapter != null =>
            _Suggestions(
              chapterId: scope!.chapter!.id,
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
          // Study items quote the excerpts too, so this applies in every mode.
          TurnAnswered(:final question, :final answer, :final book)
              when _withheld(answer, book) =>
            _Withheld(question: question),
          TurnAnswered(:final question, :final answer, :final attempt)
              when (answer.transcription?.provisional ?? false) ||
                  (answer.transcription?.failed ?? false) =>
            _Transcribe(
              key: ObjectKey(answer),
              question: question,
              transcription: answer.transcription!,
              attempt: attempt,
            ),
          TurnAnswered(:final question, :final answer, :final attempt)
              when answer.needsClarification =>
            _Clarify(
              question: question,
              answer: answer,
              scope: attempt?.scope ?? scope,
            ),
          TurnAnswered(
            :final question,
            :final answer,
            :final isMock,
            :final book,
            :final attempt,
            :final mode,
            :final feedback,
          )
              when answer.hasDisplayContent || answer.math != null =>
            _Answer(
              question: question,
              answer: answer,
              isMock: isMock,
              book: book,
              mode: mode,
              turnId: attempt?.turnId,
              feedback: feedback,
              usesApi: usesApi,
              // Withheld answers continue only through their own controls.
              onFollowUp:
                  scope != null &&
                      !answer.hidesAnswer &&
                      attempt != null &&
                      attempt.scope == scope &&
                      attempt.turnId != null &&
                      attempt.sessionId != null
                  ? () {
                      ref.read(teacherProvider.notifier).prepareFollowUp(scope);
                      _composerFocus.requestFocus();
                    }
                  : null,
              // Guide Me: follow-ups the server reads as "hint" and "reveal" intents.
              onRequestHint: scope != null && attempt?.turnId != null
                  ? () => ref
                        .read(teacherProvider.notifier)
                        .send(
                          scope,
                          overrideText: l10n.tutorHintRequest,
                          overrideMode: 'guide_me',
                          forceFollowUp: true,
                        )
                  : null,
              onShowAnswer: scope != null && attempt?.turnId != null
                  ? () => ref
                        .read(teacherProvider.notifier)
                        .send(
                          scope,
                          overrideText: l10n.tutorRevealRequest,
                          overrideMode: 'guide_me',
                          forceFollowUp: true,
                        )
                  : null,
              onFocusReply: scope != null && attempt?.turnId != null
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

/// Keeps the tutor scoped to the active book: the learner's choice (a chapter, a page or the
/// whole book) if it still belongs to this book, else the chapter they are reading, else
/// the first chapter.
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
      (chosen.chapter == null ||
          outline.chapters.any((c) => c.$1.id == chosen.chapter!.id))) {
    return chosen;
  }
  // A book without chapters can still be asked about as a whole (contract 4.1).
  if (outline.chapters.isEmpty) return scopeFor(ref, book, null);
  final (chapter, _) = outline.chapters.firstWhere(
    (c) => c.$1.id == position?.chapterId,
    orElse: () => outline.chapters.first,
  );
  return scopeFor(ref, book, chapter);
}

String _scopeLabel(BuildContext context, TutorScope scope) =>
    scope.chapter?.title ?? AppLocalizations.of(context).teacherWholeBook;

String _scopeName(BuildContext context, TutorScope scope) =>
    '${scope.book.title}, ${_scopeLabel(context, scope)}';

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
              ? _scopeName(context, scope)
              : '${_scopeName(context, scope)}\n${l10n.teacherPageScope}',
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
          for (final (chapter, title) in [
            (null, l10n.teacherWholeBook),
            for (final c in chapters) (c, c.title),
          ])
            Builder(
              builder: (context) {
                final selected =
                    chapter?.id == scope.chapter?.id &&
                    (chapter != null || scope.pageId == null);
                return ListTile(
                  key: chapter == null
                      ? const ValueKey('teacher-scope-whole-book')
                      : null,
                  minTileHeight: AuroraV3Theme.minTouchTarget,
                  leading: chapter == null
                      ? Icon(Icons.auto_stories_outlined, color: v3.actionText)
                      : null,
                  title: Text(
                    title,
                    style: v3.typography.body.copyWith(
                      color: selected ? v3.actionText : v3.textPrimary,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                  selected: selected,
                  trailing: selected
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
                );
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
                // Guide Me and Test Me stream the excerpt they withhold: no draft.
                // The applied mode: a follow-up's wording can switch modes on the server.
                if (attempt.scope.book.rightsStatus == 'synthetic' &&
                    !const {
                      'guide_me',
                      'test_me',
                    }.contains(attempt.appliedMode ?? attempt.mode))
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

/// Compact prior turn card shown for restored or multi-turn conversations.
/// Strictly honors `answer.hidesAnswer` so restored Guide Me / Test Me turns never leak
/// hidden textbook excerpts or citations.
class _PriorTurnTile extends StatelessWidget {
  const _PriorTurnTile({
    required this.record,
    required this.usesApi,
    required this.book,
  });

  final TutorTurnRecord record;
  final bool usesApi;

  /// The conversation's book, if it is the one open now.
  final Book? book;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final answer = record.answer;
    // Withheld evidence (no usable credit) hides everything quoting it, as for the answer.
    final withheld = _withheld(answer, book);
    final hides = answer.hidesAnswer || withheld;
    return Padding(
      padding: const EdgeInsets.only(bottom: AuroraSpace.md),
      child: AuroraLearningCard(
        variant: AuroraCardVariant.outlined,
        padding: const EdgeInsets.all(AuroraSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    record.question,
                    style: v3.typography.titleSmall.copyWith(
                      color: v3.textPrimary,
                    ),
                  ),
                ),
                if (record.mode != 'explain') ...[
                  const SizedBox(width: AuroraSpace.xs),
                  AuroraBadge(
                    label: tutorModeLabel(context, record.mode),
                    icon: tutorModeIcon(record.mode),
                    tone: v3.aiContent,
                  ),
                ],
              ],
            ),
            const SizedBox(height: AuroraSpace.sm),
            // The same label as the current answer: demonstration, or what kind it is.
            if (!hides && answer.hasDisplayContent) ...[
              if (answer.notLive &&
                  (book == null || book!.isDemonstration) &&
                  answer.notice == null)
                Wrap(
                  spacing: AuroraSpace.xs,
                  runSpacing: AuroraSpace.xxs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const DemoBadge(),
                    Text(
                      AppLocalizations.of(context).teacherDemoAnswer,
                      style: v3.typography.caption,
                    ),
                  ],
                )
              else
                AnswerKindNote(kind: answer.kind),
              const SizedBox(height: AuroraSpace.sm),
            ],
            if (withheld)
              const SourceUnavailable()
            else if (answer.study != null)
              TutorStudySection(study: answer.study!)
            else if (!hides && answer.claims.isNotEmpty)
              for (final c in answer.claims)
                Padding(
                  padding: const EdgeInsets.only(bottom: AuroraSpace.xs),
                  child: Text(
                    c.text,
                    style: v3.typography.body.copyWith(color: v3.textSecondary),
                  ),
                )
            else if (!hides && answer.text.isNotEmpty)
              Text(
                answer.text,
                style: v3.typography.body.copyWith(color: v3.textSecondary),
              ),
            if (usesApi && !hides)
              Padding(
                padding: const EdgeInsets.only(top: AuroraSpace.xs),
                child: TutorFeedbackBar(
                  turnId: record.id,
                  feedback: record.feedback,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Answer extends ConsumerWidget {
  const _Answer({
    required this.question,
    required this.answer,
    required this.isMock,
    required this.book,
    required this.onFollowUp,
    this.mode,
    this.turnId,
    this.feedback,
    this.usesApi = false,
    this.onRequestHint,
    this.onShowAnswer,
    this.onFocusReply,
  });

  final String question;
  final TutorAnswer answer;
  final bool isMock;
  final VoidCallback? onFollowUp;
  final String? mode;
  final String? turnId;
  final TutorFeedback? feedback;
  final bool usesApi;
  final VoidCallback? onRequestHint;
  final VoidCallback? onShowAnswer;
  final VoidCallback? onFocusReply;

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
    final body = answer.hidesAnswer
        ? (answer.study?.items.map((i) => i.text).join('\n\n') ?? '')
        : answer.claims.isNotEmpty
        ? answer.claims.map((c) => c.text).join('\n\n')
        : (answer.study?.items.map((i) => i.text).join('\n\n') ?? answer.text);
    await Clipboard.setData(ClipboardData(text: body));
    AuroraHaptics.trigger(AuroraHapticKind.success);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(AppLocalizations.of(context).teacherCopied),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final p = context.palette;
    final hides = answer.hidesAnswer;
    final (:byId, :order) = _sourceOrder(answer);
    final pages = {for (final id in order) byId[id]!.sourcePageId}.length;
    final tone = _toneFor(v3, answer.kind);
    final activeMode = answer.study?.mode ?? mode;
    // A `mock` stream over a real book is the deterministic extractive tutor: the book's
    // own words, extracted live, not a prepared answer. Unknown book: stay conservative.
    final demoAnswer =
        isMock && answer.notLive && (book == null || book!.isDemonstration);
    final math = answer.math;
    final visualization = answer.visualization;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _QuestionHeading(question),
        // A notice means the server chose the textbook instead of AI: it is not a demo answer.
        if (demoAnswer && answer.notice == null)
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
                // A worked sum without book claims is not "not in the book".
                if (!hides &&
                    (!demoAnswer || answer.notice != null) &&
                    (math == null ||
                        answer.hasClaims ||
                        answer.notice != null)) ...[
                  AnswerKindNote(kind: answer.kind),
                  const SizedBox(height: AuroraSpace.sm),
                ],
                if (!hides && answer.verification != null) ...[
                  VerificationBadges(verification: answer.verification!),
                  const SizedBox(height: AuroraSpace.xs),
                ],
                Wrap(
                  spacing: AuroraSpace.xs,
                  runSpacing: AuroraSpace.xxs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (activeMode != null && activeMode != 'explain')
                      AuroraBadge(
                        label: tutorModeLabel(context, activeMode),
                        icon: tutorModeIcon(activeMode),
                        tone: v3.aiContent,
                      ),
                    if (!hides && pages > 0)
                      AuroraBadge(
                        label: pages == 1
                            ? l10n.teacherAnswerFromOne
                            : l10n.teacherAnswerFrom(
                                localDigits(context, pages),
                              ),
                        icon: Icons.menu_book_outlined,
                        tone: v3.verifiedEvidence,
                      ),
                    if (!hides && answer.status == 'partial')
                      AuroraBadge(
                        label: l10n.teacherPartialAnswer,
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
                  if (answer.study != null) ...[
                    TutorStudySection(
                      study: answer.study!,
                      sourceOrder: order,
                      onRequestHint: onRequestHint,
                      onShowAnswer: onShowAnswer,
                      onFocusReply: onFocusReply,
                    ),
                    if (!hides && answer.claims.isNotEmpty)
                      const SizedBox(height: AuroraSpace.md),
                  ],
                  // Guide Me (`on_request`) and Test Me (`after_attempt`) strictly withhold
                  // raw textbook claims until the server sets `reveal: immediate`.
                  if (!hides)
                    for (var idx = 0; idx < answer.claims.length; idx++)
                      _EducationalClaim(
                        claim: answer.claims[idx],
                        order: order,
                        palette: p,
                        isLast: idx == answer.claims.length - 1,
                      ),
                  // Guide Me / Test Me withhold the worked answer like the claims.
                  if (!hides && math != null) ...[
                    if (answer.claims.isNotEmpty || answer.study != null)
                      const SizedBox(height: AuroraSpace.sm),
                    if (answer.transcription case final t?
                        when t.status == 'confirmed') ...[
                      AuroraBadge(
                        label: l10n.transcriptionConfirmed,
                        icon: Icons.task_alt_rounded,
                        tone: v3.verifiedEvidence,
                      ),
                      const SizedBox(height: AuroraSpace.xs),
                    ],
                    MathWorkCard(math: math),
                    if (answer.mathExplanation.isNotEmpty) ...[
                      const SizedBox(height: AuroraSpace.sm),
                      AnswerKindNote(kind: AnswerKind.checkedExplanation),
                      for (final paragraph in answer.mathExplanation)
                        Padding(
                          padding: const EdgeInsets.only(top: AuroraSpace.xs),
                          child: Text(paragraph, style: v3.typography.body),
                        ),
                    ],
                  ],
                  if (!hides && visualization != null)
                    VisualizationSlot(payload: visualization),
                  if (!hides && answer.limitations.isNotEmpty) ...[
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
            if (!hides) ...[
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
                label: Text(l10n.teacherCopy),
              ),
              ListenBar(text: answer.claims.map((c) => c.text).join('\n')),
              if (answer.actionIntent == 'practice')
                TextButton.icon(
                  key: const ValueKey('answer-practise-similar'),
                  onPressed: () => context.go(Routes.practice),
                  style: TextButton.styleFrom(
                    foregroundColor: v3.learningProgress.foreground,
                    minimumSize: const Size(
                      AuroraV3Theme.minTouchTarget,
                      AuroraV3Theme.minTouchTarget,
                    ),
                  ),
                  icon: const Icon(Icons.fitness_center_rounded, size: 18),
                  label: Text(l10n.practiseSimilar),
                ),
            ],
          ],
        ),
        if (usesApi && turnId != null && !hides)
          Padding(
            padding: const EdgeInsets.only(top: AuroraSpace.xxs),
            child: TutorFeedbackBar(turnId: turnId!, feedback: feedback),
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
                    l10n.teacherAbstainBody(_scopeName(context, current)),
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
          if (scope?.chapter case final chapter?)
            _Suggestions(
              chapterId: chapter.id,
              onPick: (prompt) =>
                  ref.read(teacherProvider.notifier).setDraft(prompt),
            ),
        ],
      ),
    );
  }
}

/// A maths problem read from a scanned page (or unreadable): confirmed or corrected by the
/// learner, then solved as a follow-up of the same turn.
class _Transcribe extends ConsumerWidget {
  const _Transcribe({
    super.key,
    required this.question,
    required this.transcription,
    required this.attempt,
  });

  final String question;
  final AnswerTranscription transcription;
  final TutorAttempt? attempt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asked = attempt;
    final pageId = transcription.pageId;
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _QuestionHeading(question),
          TranscriptionCard(
            transcription: transcription,
            onSolve: asked?.turnId == null || asked?.sessionId == null
                ? null
                : (text) => ref
                      .read(teacherProvider.notifier)
                      .send(
                        asked!.scope,
                        overrideText: text,
                        forceFollowUp: true,
                      ),
            onOpenPage: pageId == null
                ? null
                : () => context.push(Routes.teacherPage(pageId)),
          ),
          const SizedBox(height: AuroraSpace.md),
        ],
      ),
    );
  }
}

/// `needs_clarification`: the server could not tell which page or exercise was meant.
class _Clarify extends ConsumerWidget {
  const _Clarify({
    required this.question,
    required this.answer,
    required this.scope,
  });

  final String question;
  final TutorAnswer answer;
  final TutorScope? scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final base = scope;
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _QuestionHeading(question),
          ClarificationCard(
            reference: answer.reference,
            // Asks the same question again about exactly that page of the same book.
            onCandidate: base == null
                ? null
                : (candidate) {
                    final next = TutorScope(
                      book: base.book,
                      grade: base.grade,
                      pageId: candidate.pageId,
                    );
                    ref.read(teacherProvider.notifier)
                      ..setScope(next)
                      ..send(next, overrideText: question);
                  },
            // Fallback: the reader's "Ask about this page".
            onPickPage: () => context.go(Routes.learn),
          ),
          const SizedBox(height: AuroraSpace.md),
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
    final serverCancelled =
        code == ApiErrorCode.serverCancelled ||
        attempt.serverCancelState == 'cancelled';
    final cancelled = code == ApiErrorCode.cancelled || serverCancelled;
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
                  serverCancelled
                      ? l10n.teacherCancelledServer
                      : cancelled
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
    // Nothing is sent while a conversation is being restored into the thread.
    final restoring = ref.watch(
      teacherProvider.select((s) => s.restoringSession),
    );
    final canSend = ready && widget.scope != null && !restoring;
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
                            _scopeLabel(context, widget.scope!),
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
                            _scopeLabel(context, widget.scope!),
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
