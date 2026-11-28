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
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/adhyay_button.dart';
import '../../../shared/widgets/notices.dart';
import '../../../shared/widgets/source_credit.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/tab_page.dart';
import '../application/teacher_controller.dart';
import '../data/tutor_repository.dart';
import '../../../core/progress/reader_position.dart';
import '../../../shared/widgets/catalogue_problem.dart';
import '../../../core/content/scope.dart';
import '../../../core/navigation/routes.dart';

/// The AI teacher: a scoped question, staged progress, and an answer whose every claim
/// points at a source plate that opens the exact original page.
class TeacherScreen extends ConsumerWidget {
  const TeacherScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final state = ref.watch(teacherProvider);
    final outline = ref.watch(bookOutlineProvider);
    final position = ref.watch(readerPositionProvider);
    final scope = switch (outline) {
      AsyncData(:final value) => _scopeIn(ref, value, state.scope, position),
      _ => null,
    };
    // Wide: the sources of an answer sit beside it; phones keep them below.
    final sources = switch (state.turn) {
      TurnAnswered(:final answer, :final book)
          when answer.hasClaims && !_withheld(answer, book) =>
        [_AnswerSources(answer: answer, book: book)],
      _ => const <Widget>[],
    };
    return TabPage(
      title: l10n.teacherTitle,
      bottom: _Composer(scope: scope),
      aside: sources,
      children: [
        if (!ref.watch(usesApiProvider)) ...[
          const SizedBox(height: Space.lg),
          DemoNotice(l10n.teacherDemoShort, details: l10n.teacherDemoNotice),
        ],
        if (outline case AsyncError(:final error))
          ?catalogueProblem(context, error),
        if (scope != null) ...[
          const SizedBox(height: Space.md),
          Row(
            children: [
              Icon(
                Icons.travel_explore,
                size: 20,
                color: context.palette.actionInk,
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Text(
                  l10n.teacherScope(_scopeName(scope)),
                  style: text.bodyMedium,
                ),
              ),
            ],
          ),
        ],
        if (position != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => context.go(position.location),
              icon: const Icon(Icons.menu_book_outlined),
              label: Text(l10n.teacherBackToReading),
            ),
          ),
        const SizedBox(height: Space.md),
        switch (state.turn) {
          TurnIdle() => const _Intro(),
          TurnSending(:final question, :final stage, :final partial) =>
            _Sending(question: question, stage: stage, partial: partial),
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
            ),
          TurnAnswered(:final question, :final answer) => _Abstained(
            question: question,
            answer: answer,
            scopeName: scope == null ? '' : _scopeName(scope),
          ),
          TurnFailed(:final attempt, :final error) => _Failed(
            attempt: attempt,
            error: error,
          ),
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
        Text(l10n.teacherComposerLabel, style: text.labelMedium),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(l10n.teacherEmptyTitle, style: text.titleLarge),
        ),
        const SizedBox(height: Space.sm),
        Text(l10n.teacherEmptyBody, style: text.bodyMedium),
        const SizedBox(height: Space.lg),
        const _Suggestions(),
      ],
    );
  }
}

/// Prepared demo questions (two answered by the book, one it cannot answer).
class _Suggestions extends ConsumerWidget {
  const _Suggestions();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final suggestions = ref.watch(tutorSuggestionsProvider).value ?? const [];
    if (suggestions.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.teacherSuggestions,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: Space.sm),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            for (final s in suggestions)
              ActionChip(
                label: Text(s),
                onPressed: () => ref.read(teacherProvider.notifier).setDraft(s),
              ),
          ],
        ),
      ],
    );
  }
}

class _Sending extends ConsumerWidget {
  const _Sending({
    required this.question,
    required this.stage,
    required this.partial,
  });

  final String question;
  final String? stage;

  /// Streamed text before the answer completes: shown as an unchecked draft only.
  final String? partial;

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
          _QuestionHeading(question),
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
                              value: MediaQuery.disableAnimationsOf(context)
                                  ? 0.4
                                  : null,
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
          if (partial case final draft? when draft.isNotEmpty) ...[
            Text(l10n.teacherPartial, style: text.labelMedium),
            const SizedBox(height: Space.xs),
            Text(
              draft,
              style: readingStyle(p).copyWith(color: p.textSecondary),
            ),
            const SizedBox(height: Space.md),
          ],
          AdhyayButton(
            label: l10n.teacherStop,
            icon: Icons.stop_circle_outlined,
            variant: AdhyayButtonVariant.secondary,
            onPressed: () => ref.read(teacherProvider.notifier).cancel(),
          ),
        ],
      ),
    );
  }
}

/// How a cited source may be shown. A citation that names no source kind counts as
/// demonstration only when it belongs to the answer's own demonstration book (credited
/// external text always names its kind; its credit is its own revision's).
Credit _creditOf(Citation c, Book? book) => creditFor(
  sourceKind: c.sourceKind,
  attribution: c.attribution,
  demonstrationBook:
      book != null && book.isDemonstration && book.id == c.bookId,
);

/// An answer built on external text that arrived without its required credit is withheld
/// whole: its claims quote that text.
bool _withheld(TutorAnswer answer, Book? book) =>
    answer.citations.any((c) => _creditOf(c, book) == Credit.unavailable);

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
  });

  final String question;
  final TutorAnswer answer;
  final bool isMock;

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
        if (isMock)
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
        Text(
          pages == 1
              ? l10n.teacherAnswerFromOne
              : l10n.teacherAnswerFrom(localDigits(context, pages)),
          style: text.labelMedium!.copyWith(color: p.success),
        ),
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
        TextButton.icon(
          onPressed: () =>
              ref.read(teacherProvider.notifier).editLastQuestion(),
          icon: const Icon(Icons.edit_outlined),
          label: Text(l10n.teacherEditQuestion),
        ),
        const SizedBox(height: Space.md),
      ],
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
  const _AnswerSources({required this.answer, required this.book});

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
              number: i + 1,
              citation: byId[order[i]]!,
              book: book,
            ),
          ),
      ],
    );
  }
}

/// One source: where it is, what it says, whether it was matched, and the way to open it.
class EvidencePlate extends ConsumerWidget {
  const EvidencePlate({
    super.key,
    required this.number,
    required this.citation,
    this.book,
  });

  final int number;
  final Citation citation;

  /// The answer's book; its title is shown only when the citation belongs to it.
  final Book? book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final book = this.book;
    final n = localDigits(context, number);
    final printed = citation.printedPageLabel;
    final index = citation.pdfPageIndex;
    final page = localDigits(
      context,
      printed ?? (index == null ? '?' : index + 1),
    );
    final where = [
      if (printed != null) l10n.pageLabel(localDigits(context, printed)),
      if (index != null) l10n.pdfPageLabel(localDigits(context, index + 1)),
    ].join(', ');
    final matched = citation.isVerifiedExcerpt;
    final credit = _creditOf(citation, book);
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MergeSemantics(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Space.sm,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: p.signal,
                    borderRadius: BorderRadius.circular(Radii.control),
                  ),
                  child: Text(
                    n,
                    semanticsLabel: l10n.teacherSourceMark(n),
                    style: text.labelLarge!.copyWith(color: p.onSignal),
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        where.isEmpty ? l10n.sourceNoPdfPage : where,
                        style: text.titleSmall,
                      ),
                      Text(
                        book != null &&
                                book.id == citation.bookId &&
                                book.revisionId == citation.revisionId
                            ? book.title
                            : citation.bookId,
                        style: text.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.sm),
          if (credit == Credit.unavailable)
            Text(l10n.sourceUnavailableTitle, style: text.bodyMedium)
          else
            Text(citation.quote, style: readingStyle(p).copyWith(fontSize: 17)),
          const SizedBox(height: Space.sm),
          if (credit == Credit.credited) ...[
            SourceCredit(citation.attribution!),
            const SizedBox(height: Space.sm),
          ],
          Row(
            children: [
              Icon(
                matched ? Icons.verified_outlined : Icons.help_outline,
                size: 18,
                color: matched ? p.success : p.textSecondary,
              ),
              const SizedBox(width: Space.xs),
              Expanded(
                child: Text(
                  matched
                      ? l10n.teacherStatusMatched
                      : l10n.teacherStatusUnverified,
                  style: text.bodySmall!.copyWith(
                    color: matched ? p.success : p.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          Text(l10n.teacherEvidenceId(citation.id), style: text.bodySmall),
          const SizedBox(height: Space.sm),
          if (credit != Credit.unavailable)
            OutlinedButton.icon(
              onPressed: () => context.push(Routes.citation(citation.id)),
              icon: const Icon(Icons.description_outlined),
              label: Text(
                l10n.teacherOpenPage(page),
                semanticsLabel: l10n.teacherOpenPageSemantics(n, page),
              ),
            ),
        ],
      ),
    );
  }
}

class _Abstained extends ConsumerWidget {
  const _Abstained({
    required this.question,
    required this.answer,
    required this.scopeName,
  });

  final String question;
  final TutorAnswer answer;
  final String scopeName;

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
          Icon(Icons.search_off, size: 32, color: context.palette.textPrimary),
          const SizedBox(height: Space.sm),
          Text(l10n.teacherAbstainTitle, style: text.titleLarge),
          const SizedBox(height: Space.xs),
          Text(l10n.teacherAbstainBody(scopeName), style: text.bodyMedium),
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
          const SizedBox(height: Space.lg),
          const _Suggestions(),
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
/// survives tab switches, reader round trips and restarts.
class _Composer extends ConsumerStatefulWidget {
  const _Composer({required this.scope});

  final TutorScope? scope;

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
    final state = ref.watch(teacherProvider);
    final canSend =
        state.draft.trim().isNotEmpty &&
        widget.scope != null &&
        state.turn is! TurnSending;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.canvas,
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
            constraints: const BoxConstraints(
              maxWidth:
                  Breakpoints.mainColumn + Space.xxl + Breakpoints.asideColumn,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: _text,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.newline,
                    onChanged: ref.read(teacherProvider.notifier).setDraft,
                    decoration: InputDecoration(
                      labelText: l10n.teacherComposerLabel,
                      hintText: l10n.teacherComposerHint,
                      hintMaxLines: 1,
                    ),
                  ),
                ),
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
