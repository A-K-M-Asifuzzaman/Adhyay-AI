import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/models.dart';
import '../../../design/aurora/aurora_backdrop.dart';
import '../../../design/aurora/aurora_glass.dart';
import '../../../design/aurora/aurora_motion.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/adhyay_card.dart';
import '../../../shared/widgets/notices.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/tab_page.dart';
import '../data/practice_repository.dart';
import 'study_screens.dart';
import '../../../shared/widgets/next_activity.dart';
import '../../../shared/widgets/catalogue_problem.dart';
import '../../../core/content/scope.dart';
import '../../../core/api/idempotency.dart';
import '../../../core/navigation/routes.dart';

/// A pushed practice page: scrolling, at reading width on tablets.
class PracticePage extends StatelessWidget {
  const PracticePage({
    super.key,
    required this.title,
    required this.children,
    this.controller,
  });

  final String title;
  final List<Widget> children;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      // Wide windows get a two-column measure; phones keep the reading width.
      body: AuroraBackdrop(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final measure = constraints.maxWidth >= Breakpoints.wide
                ? Breakpoints.mainColumn + Space.xxl + Breakpoints.asideColumn
                : Space.maxContentWidth;
            final side = math.max(
              Space.gutter,
              (constraints.maxWidth - measure) / 2,
            );
            return ListView(
              controller: controller,
              padding: EdgeInsets.fromLTRB(side, Space.lg, side, Space.xxl),
              children: children,
            );
          },
        ),
      ),
    );
  }
}

String practiceDate(BuildContext context, DateTime at) =>
    MaterialLocalizations.of(context).formatMediumDate(at.toLocal());

Widget? practiceAccessProblem(BuildContext context, Object error) {
  if (error is! ApiException ||
      !const {
        ApiErrorCode.notFound,
        ApiErrorCode.forbidden,
        ApiErrorCode.versionMismatch,
      }.contains(error.code)) {
    return null;
  }
  final l10n = AppLocalizations.of(context);
  return EmptyState(
    icon: Icons.lock_outline,
    title: l10n.practiceHistoryUnavailable,
    body: l10n.sourceUnavailableBody,
  );
}

class ArenaIntro extends StatelessWidget {
  const ArenaIntro({
    super.key,
    required this.title,
    required this.description,
    required this.icon,
  });

  final String title;
  final String description;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    return AuroraGlassPanel(
      strong: true,
      frosted: false,
      padding: const EdgeInsets.all(Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: p.actionSoft,
                borderRadius: BorderRadius.circular(Radii.control),
              ),
              child: Padding(
                padding: const EdgeInsets.all(Space.sm),
                child: Icon(icon, color: p.actionInk),
              ),
            ),
          ),
          const SizedBox(height: Space.md),
          Semantics(
            header: true,
            child: Text(
              title,
              style: text.headlineMedium,
              textScaler: headingScaler(context),
            ),
          ),
          const SizedBox(height: Space.xs),
          Text(description, style: text.bodyMedium),
        ],
      ),
    );
  }
}

/// Practice: server-graded demonstration questions per chapter, and the learner's history.
class PracticeScreen extends ConsumerWidget {
  const PracticeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    final intro = ArenaIntro(
      title: l10n.practiceArenaTitle,
      description: l10n.practiceArenaIntro,
      icon: Icons.fact_check_outlined,
    );
    if (!ref.watch(usesApiProvider)) {
      // The bundled demonstration has no server to grade answers.
      return TabPage(
        title: l10n.practiceTitle,
        atmospheric: true,
        children: [
          const SizedBox(height: Space.md),
          AuroraReveal(child: intro),
          EmptyState(
            icon: Icons.quiz_outlined,
            title: l10n.practiceEmptyTitle,
            body: l10n.practiceEmptyBody,
          ),
        ],
      );
    }
    return TabPage(
      title: l10n.practiceTitle,
      atmospheric: true,
      aside: [
        const SizedBox(height: Space.lg),
        AdhyayCard(
          onTap: () => context.push(Routes.progress),
          semanticLabel: l10n.practiceProgressLink,
          child: Row(
            children: [
              Icon(Icons.insights_outlined, color: p.actionInk),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.practiceProgressLink, style: text.titleMedium),
                    Text(
                      l10n.practiceProgressLinkBody,
                      style: text.bodyMedium!.copyWith(
                        color: context.palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
        const SizedBox(height: Space.lg),
        Semantics(
          header: true,
          child: Text(l10n.practiceHistoryTitle, style: text.titleLarge),
        ),
        const SizedBox(height: Space.sm),
        AsyncValueView(
          value: ref.watch(practiceHistoryProvider).withoutRetainedData,
          compact: true,
          onRetry: () => ref.invalidate(practiceHistoryProvider),
          data: (items) => items.isEmpty
              ? Text(l10n.practiceHistoryEmpty, style: text.bodyMedium)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [for (final a in items) AttemptTile(attempt: a)],
                ),
        ),
        const SizedBox(height: Space.xxl),
      ],
      children: [
        const SizedBox(height: Space.md),
        AuroraReveal(child: intro),
        const SizedBox(height: Space.md),
        DemoNotice(l10n.practiceDemoNotice),
        const NextActivityCard(gap: Space.md),
        const SizedBox(height: Space.md),
        const StudyHub(),
        const SizedBox(height: Space.xl),
        Semantics(
          header: true,
          child: Text(l10n.practiceChaptersTitle, style: text.titleLarge),
        ),
        const SizedBox(height: Space.sm),
        AsyncValueView(
          value: ref.watch(currentOutlineProvider),
          onRetry: () => retryCatalogue(ref),
          error: catalogueProblem,
          data: (o) => o.book.offlineSince != null
              ? ErrorState(
                  message: describeError(
                    l10n,
                    const ApiException(ApiErrorCode.network),
                  ),
                  onRetry: () => retryCatalogue(ref),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: Space.sm),
                      child: Text(
                        o.book.title,
                        style: text.bodyMedium?.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                    ),
                    for (final (index, (chapter, _)) in o.chapters.indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: Space.md),
                        child: _ChapterPractice(
                          key: ValueKey((
                            o.book.id,
                            o.book.revisionId,
                            chapter.id,
                          )),
                          book: o.book,
                          chapter: chapter,
                          first: index == 0,
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class AttemptTile extends StatelessWidget {
  const AttemptTile({super.key, required this.attempt});

  final AttemptSummary attempt;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final a = attempt;
    final available = a.chapterTitles.any((title) => title.trim().isNotEmpty);
    final status = a.submitted && a.correct != null
        ? l10n.practiceScore(
            localDigits(context, a.correct!),
            localDigits(context, a.total),
          )
        : a.submitted
        ? l10n.practiceScoreUnavailable
        : l10n.practiceInProgress;
    return Card(
      color: context.palette.surface,
      child: ListTile(
        minTileHeight: 48,
        leading: Icon(
          a.submitted ? Icons.check_circle_outline : Icons.pending_outlined,
        ),
        title: Text(
          available
              ? a.chapterTitles.where((t) => t.trim().isNotEmpty).join(', ')
              : l10n.practiceHistoryGeneric,
        ),
        subtitle: Text(
          [
            '$status · ${practiceDate(context, a.submittedAt ?? a.createdAt)}',
            l10n.practiceQuestionCount(localDigits(context, a.total)),
            if (available)
              a.submitted ? l10n.practiceReviewAction : l10n.practiceContinue
            else
              l10n.practiceHistoryUnavailable,
          ].join('\n'),
        ),
        trailing: available && !auroraLargeText(context)
            ? const Icon(Icons.chevron_right)
            : null,
        onTap: !available
            ? null
            : () => context.push(
                a.submitted
                    ? Routes.practiceResult(a.assessmentId, a.id)
                    : Routes.attempt(a.assessmentId, a.id),
              ),
      ),
    );
  }
}

/// Starts a new set for one chapter: the server picks the questions and keeps the key.
class _ChapterPractice extends ConsumerStatefulWidget {
  const _ChapterPractice({
    super.key,
    required this.book,
    required this.chapter,
    required this.first,
  });

  final Book book;
  final Chapter chapter;
  final bool first;

  @override
  ConsumerState<_ChapterPractice> createState() => _ChapterPracticeState();
}

class _ChapterPracticeState extends ConsumerState<_ChapterPractice> {
  bool _busy = false;
  Object? _error;

  // One key per tap, kept across a retry of that tap's request.
  String? _setKey, _attemptKey;
  bool _exam = false;
  String _selection = 'random';

  Future<void> _start({bool exam = false, String selection = 'random'}) async {
    final repository = ref.read(practiceRepositoryProvider);
    if (repository == null || _busy) return;
    if (exam != _exam || selection != _selection) {
      _setKey = _attemptKey = null; // a different kind of set
    }
    _exam = exam;
    _selection = selection;
    _setKey ??= newIdempotencyKey('set');
    _attemptKey ??= newIdempotencyKey('attempt');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final set = await repository.createSet(
        scopeFor(ref, widget.book, widget.chapter),
        _setKey!,
        exam: exam,
        selection: selection,
      );
      if (!mounted) return;
      final current = ref.read(currentOutlineProvider).asData?.value.book;
      if (current == null ||
          current.id != widget.book.id ||
          current.revisionId != widget.book.revisionId ||
          current.offlineSince != null) {
        return;
      }
      final attempt = await repository.start(set.id, _attemptKey!);
      _setKey = _attemptKey = null;
      // Not awaited: the attempt route is later replaced by its result, so its future
      // may never complete and the button would stay busy.
      if (mounted) {
        ref.invalidate(practiceHistoryProvider);
        context.push(Routes.attempt(set.id, attempt)).ignore();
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
    final text = Theme.of(context).textTheme;
    final error = _error;
    return AdhyayCard(
      emphasis: widget.first,
      padding: const EdgeInsets.all(Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.chapterLabel(localDigits(context, widget.chapter.order + 1)),
            style: text.labelLarge?.copyWith(color: context.palette.actionInk),
          ),
          Text(widget.chapter.title, style: text.titleMedium),
          if (error != null) ...[
            const SizedBox(height: Space.sm),
            Semantics(
              liveRegion: true,
              child: Text(
                error is ApiException && error.code == ApiErrorCode.notFound
                    ? (_selection == 'random'
                          ? l10n.practiceNoQuestions
                          : l10n.practiceNothingToReview)
                    : describeError(l10n, error),
                style: text.bodyMedium!.copyWith(color: context.palette.danger),
              ),
            ),
          ],
          const SizedBox(height: Space.md),
          FilledButton.icon(
            onPressed: _busy ? null : _start,
            icon: _busy
                ? SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      value: auroraLoadingValue(context),
                    ),
                  )
                : const Icon(Icons.play_arrow),
            label: Text(error == null ? l10n.practiceStart : l10n.retry),
          ),
          const SizedBox(height: Space.sm),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _start(exam: true),
            icon: const Icon(Icons.timer_outlined),
            label: Text(
              l10n.practiceStartExam(
                localDigits(context, PracticeRepository.examMinutes),
              ),
            ),
          ),
          const SizedBox(height: Space.xs),
          Wrap(
            spacing: Space.xs,
            children: [
              TextButton.icon(
                onPressed: _busy ? null : () => _start(selection: 'adaptive'),
                icon: const Icon(Icons.auto_awesome_outlined),
                label: Text(l10n.practiceAdaptive),
              ),
              TextButton.icon(
                onPressed: _busy ? null : () => _start(selection: 'weak'),
                icon: const Icon(Icons.trending_up),
                label: Text(l10n.practiceWeak),
              ),
              TextButton.icon(
                onPressed: _busy ? null : () => _start(selection: 'mistakes'),
                icon: const Icon(Icons.replay),
                label: Text(l10n.practiceMistakes),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
