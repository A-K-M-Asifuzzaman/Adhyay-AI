import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/auth/auth.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/models.dart';
import '../../../design/aurora/aurora_content.dart';
import '../../../design/aurora/aurora_glass.dart';
import '../../../design/aurora/aurora_motion.dart';
import '../../../design/aurora/aurora_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/widgets/next_activity.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/adhyay_card.dart';
import '../../../shared/widgets/notices.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/tab_page.dart';
import '../../../shared/widgets/section_tile.dart';
import 'atlas_map.dart';
import '../../../core/progress/reader_position.dart';
import '../../../shared/widgets/catalogue_problem.dart';
import '../../../core/content/scope.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/progress/practice_repository.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final api = ref.watch(usesApiProvider);
    final owner = ref.watch(sessionOwnerProvider);
    final gateway = api ? ref.watch(authGatewayProvider) : null;
    final candidate = ref.watch(bookOutlineProvider);
    final active = ref.watch(activeBookProvider);
    final book = !active.isLoading ? active.asData?.value : null;
    final outline = !candidate.isLoading ? candidate.asData?.value : null;
    final refused = ref.watch(refusedRevisionsProvider);
    final visible =
        owner != null &&
            (gateway == null || gateway.currentUid == owner) &&
            outline != null &&
            book != null &&
            outline.book.id == book.id &&
            outline.book.revisionId == book.revisionId &&
            outline.book.offlineSince == book.offlineSince &&
            !refused.contains(book.revisionId)
        ? outline
        : null;
    final AsyncValue<BookOutline> journey = switch ((candidate, active)) {
      _ when candidate.isLoading || active.isLoading => const AsyncLoading(),
      _ when visible != null => AsyncData(visible),
      (final AsyncError<BookOutline> error, _) => error,
      (_, AsyncError(:final error, :final stackTrace)) => AsyncError(
        error,
        stackTrace,
      ),
      _ => const AsyncError(
        ApiException(ApiErrorCode.notFound),
        StackTrace.empty,
      ),
    };
    return TabPage(
      atmospheric: true,
      eyebrow: const _Wordmark(),
      title: l10n.homeDashboardTitle,
      aside: [
        if (visible != null) ...[
          _LearningOverview(
            outline: visible,
            online: api && visible.book.offlineSince == null,
          ),
          _BookChapters(outline: visible),
        ],
        SectionHeader(l10n.homeHowTitle),
        Text(l10n.homeHeadline, style: text.bodyMedium),
        const SizedBox(height: Space.sm),
        AdhyayCard(
          child: _EvidenceTrail(
            steps: [
              (
                Icons.menu_book_outlined,
                l10n.homeStepReadTitle,
                l10n.homeStepReadBody,
              ),
              (
                Icons.forum_outlined,
                l10n.homeStepAskTitle,
                l10n.homeStepAskBody,
              ),
              (
                Icons.fact_check_outlined,
                l10n.homeStepCheckTitle,
                l10n.homeStepCheckBody,
              ),
              (
                Icons.insights_outlined,
                l10n.homeStepPracticeTitle,
                l10n.homeStepPracticeBody,
              ),
            ],
          ),
        ),
      ],
      children: [
        const SizedBox(height: Space.md),
        if (!api || visible?.book.isDemonstration == true) ...[
          AuroraGlassPanel(
            level: AuroraSurface.secondary,
            frosted: false,
            padding: const EdgeInsets.all(Space.md),
            child: Text(l10n.demoBookShort, style: text.bodyMedium),
          ),
          const SizedBox(height: Space.md),
        ],
        AsyncValueView(
          value: journey,
          onRetry: () => retryCatalogue(ref),
          error: catalogueProblem,
          data: (outline) => _BookJourney(outline: outline),
        ),
        if (api) const NextActivityCard(gap: Space.md),
        const SizedBox(height: Space.lg),
        AuroraReveal(
          child: AuroraGlassPanel(
            level: AuroraSurface.secondary,
            padding: EdgeInsets.zero,
            child: Material(
              type: MaterialType.transparency,
              child: ListTile(
                minTileHeight: 64,
                contentPadding: const EdgeInsets.all(Space.lg),
                leading: const ExcludeSemantics(
                  child: AuroraAssistantOrb(size: 38, idleBreaths: 1),
                ),
                title: Text(l10n.homeStepAskTitle),
                subtitle: Text(
                  api ? l10n.homeTeacherService : l10n.teacherDemoShort,
                ),
                trailing: const Icon(Icons.arrow_forward_rounded),
                onTap: () => context.go(Routes.teacher),
              ),
            ),
          ),
        ),
        SectionHeader(l10n.homeSubjectsTitle),
        AdhyayCard(
          padding: EdgeInsets.zero,
          child: ListTile(
            minTileHeight: 56,
            leading: const Icon(Icons.auto_stories_outlined),
            title: Text(api ? l10n.homeBrowseCatalogue : l10n.learnTitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go(api ? Routes.choose : Routes.learn),
          ),
        ),
      ],
    );
  }
}

/// Reading action for the currently authorized outline.
class _BookJourney extends ConsumerWidget {
  const _BookJourney({required this.outline});

  final BookOutline outline;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final position = ref.watch(readerPositionProvider);
    final stops = [
      for (final (chapter, sections) in outline.chapters)
        for (final section in sections) (chapter, section),
    ];
    if (stops.isEmpty) {
      return EmptyState(
        icon: Icons.auto_stories_outlined,
        title: l10n.readerMissingTitle,
        body: l10n.readerMissingBody,
      );
    }
    final current = stops.indexWhere(
      (s) => s.$1.id == position?.chapterId && s.$2.id == position?.sectionId,
    );
    final (chapter, section) = stops[current < 0 ? 0 : current];
    final panel = _ContinuePanel(
      book: outline.book,
      chapter: chapter,
      section: section,
      resuming: current >= 0,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (outline.book.offlineSince case final downloaded?) ...[
          AdhyayCard(
            child: Text(
              l10n.offlineReading(
                MaterialLocalizations.of(
                  context,
                ).formatMediumDate(downloaded.toLocal()),
              ),
            ),
          ),
          const SizedBox(height: Space.md),
        ],
        panel,
      ],
    );
  }
}

/// The book's sections as a list: the accessible equivalent of the map.
class _BookChapters extends ConsumerWidget {
  const _BookChapters({required this.outline});

  final BookOutline outline;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final position = ref.watch(readerPositionProvider);
    final stops = [for (final (_, sections) in outline.chapters) ...sections];
    if (stops.isEmpty) return const SizedBox.shrink();
    final current = stops.indexWhere(
      (s) => s.chapterId == position?.chapterId && s.id == position?.sectionId,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(l10n.homeChaptersTitle),
        ClipRRect(
          borderRadius: BorderRadius.circular(
            AuroraTokens.of(context).radiusLg,
          ),
          child: SizedBox(
            height: math.min(160.0, MediaQuery.sizeOf(context).height * .26),
            child: AtlasMap(
              stops: [
                for (var i = 0; i < stops.length; i++)
                  localDigits(context, i + 1),
              ],
              current: current < 0 ? null : current,
              semanticLabel: current < 0
                  ? l10n.homeMapLabelStart
                  : l10n.homeMapLabel(stops[current].title),
            ),
          ),
        ),
        const SizedBox(height: Space.md),
        Wrap(
          spacing: Space.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              outline.book.title,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            if (outline.book.isDemonstration) const DemoBadge(),
          ],
        ),
        AdhyayCard(
          child: Column(
            children: [
              for (final s in stops)
                SectionTile(
                  section: s,
                  current:
                      s.id == position?.sectionId &&
                      s.chapterId == position?.chapterId,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ContinuePanel extends ConsumerWidget {
  const _ContinuePanel({
    required this.book,
    required this.chapter,
    required this.section,
    required this.resuming,
  });

  final Book book;
  final Chapter chapter;
  final Section section;
  final bool resuming;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final tokens = AuroraTokens.of(context);
    final text = Theme.of(context).textTheme;
    return AuroraGlassPanel(
      level: AuroraSurface.primary,
      padding: const EdgeInsets.all(Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(Icons.bookmark_outline, color: tokens.highlight, size: 20),
              Text(
                resuming ? l10n.homeContinueTitle : l10n.homeStartTitle,
                style: text.labelLarge!.copyWith(color: tokens.highlight),
              ),
              if (book.isDemonstration) const DemoBadge(),
            ],
          ),
          const SizedBox(height: Space.xs),
          Text(section.title, style: tokens.headline),
          const SizedBox(height: Space.xs),
          Text('${book.title}, ${chapter.title}', style: text.bodyMedium),
          const SizedBox(height: Space.lg),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              FilledButton.icon(
                onPressed: () =>
                    context.go(Routes.section(chapter.id, section.id)),
                icon: const Icon(Icons.menu_book),
                label: Text(
                  resuming ? l10n.homeContinueAction : l10n.homeStartAction,
                ),
              ),
              OutlinedButton(
                onPressed: () {
                  ref
                      .read(askAboutProvider.notifier)
                      .ask(scopeFor(ref, book, chapter));
                  context.go(Routes.teacher);
                },
                child: Text(l10n.homeAskAction),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LearningOverview extends ConsumerWidget {
  const _LearningOverview({required this.outline, required this.online});

  final BookOutline outline;
  final bool online;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final progress = online ? ref.watch(progressProvider) : null;
    final report = progress == null || progress.isLoading
        ? null
        : progress.asData?.value;
    // Titles come only from the currently authorized outline, never from historical
    // progress records. Practice aggregates carry no current revision identity.
    final chapters = {
      for (final (chapter, _) in outline.chapters) chapter.id: chapter.title,
    };
    bool onCurrentRevision(ReadingEvent event) =>
        event.bookId == outline.book.id &&
        event.revisionId == outline.book.revisionId &&
        chapters.containsKey(event.chapterId);
    final recent = report?.history.where(onCurrentRevision).take(3);
    final completed = report?.completed
        .where(onCurrentRevision)
        .map((event) => event.chapterId)
        .toSet();
    final topics = report?.weak
        .where(
          (topic) =>
              topic.bookId == outline.book.id &&
              topic.revisionId == outline.book.revisionId &&
              chapters.containsKey(topic.chapterId) &&
              topic.total > 0 &&
              topic.correct >= 0 &&
              topic.correct <= topic.total,
        )
        .take(2);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(l10n.homeOverviewTitle),
        AdhyayCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (progress?.isLoading == true)
                const LoadingState(compact: true)
              else if (progress?.hasError == true)
                Text(
                  describeError(l10n, progress!.error!),
                  style: text.bodyMedium,
                )
              else if (report == null || report.isEmpty)
                Text(
                  online
                      ? l10n.progressEmptyBody
                      : outline.book.offlineSince != null
                      ? l10n.errorNetwork
                      : l10n.progressEmptyTitle,
                  style: text.bodyMedium,
                )
              else ...[
                Text(l10n.progressBasis, style: text.bodyMedium),
                if (completed!.isNotEmpty) ...[
                  const SizedBox(height: Space.md),
                  Text(l10n.progressCompleted, style: text.titleMedium),
                  Text(
                    localDigits(context, completed.length),
                    style: text.headlineSmall,
                  ),
                ],
                if (report.recent
                        .where(
                          (attempt) =>
                              attempt.submitted &&
                              attempt.correct != null &&
                              attempt.total > 0 &&
                              attempt.correct! >= 0 &&
                              attempt.correct! <= attempt.total,
                        )
                        .firstOrNull
                    case final score?) ...[
                  const SizedBox(height: Space.md),
                  Text(l10n.progressRecent, style: text.titleMedium),
                  Text(
                    l10n.practiceScore(
                      localDigits(context, score.correct!),
                      localDigits(context, score.total),
                    ),
                    style: text.bodyMedium,
                  ),
                  const SizedBox(height: Space.sm),
                  Semantics(
                    excludeSemantics: true,
                    child: LinearProgressIndicator(
                      value: score.correct! / score.total,
                    ),
                  ),
                ],
                if (recent!.isNotEmpty) ...[
                  const SizedBox(height: Space.md),
                  Text(l10n.progressHistory, style: text.titleMedium),
                  for (final event in recent)
                    Padding(
                      padding: const EdgeInsets.only(top: Space.sm),
                      child: Text(
                        '${chapters[event.chapterId]} · ${event.kind == ReadingEvent.completed ? l10n.progressMarkedRead : l10n.progressOpened}',
                        style: text.bodyMedium,
                      ),
                    ),
                ],
                if (topics!.isNotEmpty) ...[
                  const SizedBox(height: Space.md),
                  Text(l10n.progressRevise, style: text.titleMedium),
                  for (final topic in topics) ...[
                    const SizedBox(height: Space.sm),
                    Text(chapters[topic.chapterId]!, style: text.titleSmall),
                    Text(
                      l10n.progressWeak(
                        localDigits(context, topic.correct),
                        localDigits(context, topic.total),
                      ),
                      style: text.bodyMedium,
                    ),
                    const SizedBox(height: Space.xs),
                    ExcludeSemantics(
                      child: LinearProgressIndicator(
                        value: topic.correct / topic.total,
                      ),
                    ),
                  ],
                ],
              ],
              if (online)
                TextButton(
                  onPressed: () => context.go(Routes.progress),
                  child: Text(l10n.practiceProgressLink),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Bangla name first, Latin name as a quiet label: the product is Bangla-native.
class _Wordmark extends StatelessWidget {
  const _Wordmark();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    return Semantics(
      label: AppLocalizations.of(context).appName,
      excludeSemantics: true,
      // Wrap, not Row: at large text sizes the Latin label drops to its own line.
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Space.sm,
        runSpacing: Space.xs,
        children: [
          Container(
            width: 4,
            height: 22,
            decoration: BoxDecoration(
              color: p.action,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Text('অধ্যায়', style: text.titleLarge),
          Text('Adhyay', style: text.labelMedium),
        ],
      ),
    );
  }
}

/// Numbered steps joined by a hairline, like a citation trail through a lesson.
class _EvidenceTrail extends StatelessWidget {
  const _EvidenceTrail({required this.steps});

  final List<(IconData, String, String)> steps;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    return Column(
      children: [
        for (var i = 0; i < steps.length; i++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 40,
                  child: Column(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: ShapeDecoration(
                          color: p.actionSoft,
                          shape: const CircleBorder(),
                        ),
                        child: ExcludeSemantics(
                          child: Icon(
                            steps[i].$1,
                            size: 20,
                            color: p.actionInk,
                          ),
                        ),
                      ),
                      if (i < steps.length - 1)
                        Expanded(
                          child: Container(
                            width: 2,
                            margin: const EdgeInsets.symmetric(
                              vertical: Space.xs,
                            ),
                            color: p.ink.withValues(alpha: 0.35),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: Space.lg),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      bottom: i < steps.length - 1 ? Space.xl : 0,
                    ),
                    child: MergeSemantics(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: Space.sm),
                          Text(
                            '${i + 1}. ${steps[i].$2}',
                            style: text.titleMedium,
                          ),
                          const SizedBox(height: Space.xs),
                          Text(steps[i].$3, style: text.bodyMedium),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
