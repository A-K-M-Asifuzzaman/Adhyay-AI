import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/models.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/adhyay_card.dart';
import '../../../shared/widgets/notices.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/tab_page.dart';
import '../data/practice_repository.dart';
import '../../../shared/widgets/catalogue_problem.dart';
import '../../../core/content/scope.dart';
import '../../../core/api/idempotency.dart';
import '../../../core/navigation/routes.dart';

/// A pushed practice page: scrolling, at reading width on tablets.
class PracticePage extends StatelessWidget {
  const PracticePage({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      // Wide windows get a two-column measure; phones keep the reading width.
      body: LayoutBuilder(
        builder: (context, constraints) {
          final measure = constraints.maxWidth >= Breakpoints.wide
              ? Breakpoints.mainColumn + Space.xxl + Breakpoints.asideColumn
              : Space.maxContentWidth;
          final side = math.max(
            Space.gutter,
            (constraints.maxWidth - measure) / 2,
          );
          return ListView(
            padding: EdgeInsets.fromLTRB(side, Space.lg, side, Space.xxl),
            children: children,
          );
        },
      ),
    );
  }
}

String practiceDate(BuildContext context, DateTime at) =>
    MaterialLocalizations.of(context).formatMediumDate(at.toLocal());

/// Practice: server-graded demonstration questions per chapter, and the learner's history.
class PracticeScreen extends ConsumerWidget {
  const PracticeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    if (!ref.watch(usesApiProvider)) {
      // The bundled demonstration has no server to grade answers.
      return TabPage(
        title: l10n.practiceTitle,
        children: [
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
      aside: [
        const SizedBox(height: Space.lg),
        AdhyayCard(
          onTap: () => context.push(Routes.progress),
          semanticLabel: l10n.practiceProgressLink,
          child: Row(
            children: [
              const Icon(Icons.insights_outlined),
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
          value: ref.watch(practiceHistoryProvider),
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
        DemoNotice(l10n.practiceDemoNotice),
        const SizedBox(height: Space.xl),
        Semantics(
          header: true,
          child: Text(l10n.practiceChaptersTitle, style: text.titleLarge),
        ),
        const SizedBox(height: Space.sm),
        AsyncValueView(
          value: ref.watch(bookOutlineProvider),
          onRetry: () => retryCatalogue(ref),
          error: catalogueProblem,
          data: (o) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (chapter, _) in o.chapters)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.md),
                  child: _ChapterPractice(book: o.book, chapter: chapter),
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
    final status = a.submitted
        ? l10n.practiceScore(
            localDigits(context, a.correct!),
            localDigits(context, a.total),
          )
        : l10n.practiceInProgress;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        a.submitted ? Icons.check_circle_outline : Icons.pending_outlined,
      ),
      title: Text(a.chapterTitles.join(', ')),
      subtitle: Text(
        '$status · ${practiceDate(context, a.submittedAt ?? a.createdAt)}',
      ),
      trailing: a.submitted ? null : Text(l10n.practiceContinue),
      onTap: () => context.push(
        a.submitted
            ? Routes.practiceResult(a.assessmentId, a.id)
            : Routes.attempt(a.assessmentId, a.id),
      ),
    );
  }
}

/// Starts a new set for one chapter: the server picks the questions and keeps the key.
class _ChapterPractice extends ConsumerStatefulWidget {
  const _ChapterPractice({required this.book, required this.chapter});

  final Book book;
  final Chapter chapter;

  @override
  ConsumerState<_ChapterPractice> createState() => _ChapterPracticeState();
}

class _ChapterPracticeState extends ConsumerState<_ChapterPractice> {
  bool _busy = false;
  Object? _error;

  // One key per tap, kept across a retry of that tap's request.
  String? _setKey, _attemptKey;

  Future<void> _start() async {
    final repository = ref.read(practiceRepositoryProvider);
    if (repository == null || _busy) return;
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
      );
      final attempt = await repository.start(set.id, _attemptKey!);
      _setKey = _attemptKey = null;
      ref.invalidate(practiceHistoryProvider);
      // Not awaited: the attempt route is later replaced by its result, so its future
      // may never complete and the button would stay busy.
      if (mounted) context.push(Routes.attempt(set.id, attempt)).ignore();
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
      emphasis: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.chapterLabel(localDigits(context, widget.chapter.order + 1)),
            style: text.labelMedium,
          ),
          Text(widget.chapter.title, style: text.titleMedium),
          if (error != null) ...[
            const SizedBox(height: Space.sm),
            Semantics(
              liveRegion: true,
              child: Text(
                error is ApiException && error.code == ApiErrorCode.notFound
                    ? l10n.practiceNoQuestions
                    : describeError(l10n, error),
                style: text.bodyMedium!.copyWith(color: context.palette.danger),
              ),
            ),
          ],
          const SizedBox(height: Space.md),
          FilledButton.icon(
            onPressed: _busy ? null : _start,
            icon: _busy
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.play_arrow),
            label: Text(error == null ? l10n.practiceStart : l10n.retry),
          ),
        ],
      ),
    );
  }
}
