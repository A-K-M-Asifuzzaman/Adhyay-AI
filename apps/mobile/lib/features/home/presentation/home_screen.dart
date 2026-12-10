import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/auth/auth.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/models.dart';
import '../../../core/content/scope.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/progress/practice_repository.dart';
import '../../../core/progress/reader_position.dart';
import '../../../core/study/learning_repository.dart';
import '../../../design/aurora/aurora.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/catalogue_problem.dart';
import '../../../shared/widgets/next_activity.dart';
import '../../../shared/widgets/notices.dart';
import '../../../shared/widgets/states.dart';
import 'atlas_map.dart';

/// Aurora 3.0 Home Screen — Reference Implementation (U-01).
///
/// Built on the Soft Ivory / Midnight Canopy visual language with Inter + Hind Siliguri
/// typography, semantic learning tokens, tactile hairline cards, and reduced-motion-safe
/// primitives. Every metric, task, chapter, and link is connected strictly to live
/// application state; no statistics or capabilities are fabricated.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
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
    final online = api && visible != null && visible.book.offlineSince == null;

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

    final mainColumn = <Widget>[
      AuroraStaggeredEntrance(
        index: 0,
        child: _HomeHeader(book: visible?.book),
      ),
      const SizedBox(height: AuroraSpace.md),
      if (!api || visible?.book.isDemonstration == true) ...[
        AuroraStaggeredEntrance(
          index: 1,
          child: _DemoModeBanner(message: l10n.demoBookShort),
        ),
        const SizedBox(height: AuroraSpace.md),
      ],
      AuroraStaggeredEntrance(
        index: 2,
        child: switch (journey) {
          AsyncData(:final value) => _BookJourneyHero(outline: value),
          AsyncError(:final error) =>
            catalogueProblem(context, error) ??
                AuroraV3ErrorState(
                  title: l10n.errorTitle,
                  message: describeError(l10n, error),
                  retryLabel: l10n.retry,
                  onRetry: () => retryCatalogue(ref),
                ),
          _ => AuroraCardSkeleton(label: l10n.loading),
        },
      ),
      if (online) const _NextRecommendationBanner(),
      const SizedBox(height: AuroraSpace.lg),
      AuroraStaggeredEntrance(index: 3, child: _AiTeacherSpotlight(api: api)),
      const SizedBox(height: AuroraSpace.xl),
      AuroraStaggeredEntrance(
        index: 4,
        child: _QuickStudyStudio(api: api, online: online),
      ),
      if (online) ...[
        const SizedBox(height: AuroraSpace.xl),
        AuroraStaggeredEntrance(
          index: 5,
          child: _StudyPlanAndCardsStrip(outline: visible),
        ),
      ],
    ];

    final asideColumn = <Widget>[
      if (visible != null) ...[
        AuroraStaggeredEntrance(
          index: 6,
          child: _LearningOverviewSection(outline: visible, online: online),
        ),
        const SizedBox(height: AuroraSpace.xl),
        AuroraStaggeredEntrance(
          index: 7,
          child: _BookChaptersSection(outline: visible),
        ),
        const SizedBox(height: AuroraSpace.xl),
      ],
      AuroraStaggeredEntrance(
        index: 8,
        child: _HowLessonWorksCard(
          title: l10n.homeHowTitle,
          headline: l10n.homeHeadline,
          steps: [
            (
              Icons.menu_book_outlined,
              l10n.homeStepReadTitle,
              l10n.homeStepReadBody,
              v3.verifiedEvidence,
            ),
            (
              Icons.auto_awesome_outlined,
              l10n.homeStepAskTitle,
              l10n.homeStepAskBody,
              v3.aiContent,
            ),
            (
              Icons.fact_check_outlined,
              l10n.homeStepCheckTitle,
              l10n.homeStepCheckBody,
              v3.learningProgress,
            ),
            (
              Icons.insights_outlined,
              l10n.homeStepPracticeTitle,
              l10n.homeStepPracticeBody,
              v3.mastery,
            ),
          ],
        ),
      ),
    ];

    return Scaffold(
      backgroundColor: v3.canvas,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final gutter = AuroraLayout.gutterFor(width);
            final wide =
                width >= Breakpoints.wide ||
                (width >= 680 &&
                    MediaQuery.textScalerOf(context).scale(16) <= 20);
            return CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    gutter,
                    AuroraSpace.md,
                    gutter,
                    AuroraSpace.xxl,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: wide
                              ? AuroraSpace.wideContentWidth
                              : AuroraSpace.maxContentWidth,
                        ),
                        child: wide
                            ? Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    flex: 6,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: mainColumn,
                                    ),
                                  ),
                                  const SizedBox(width: AuroraSpace.xl),
                                  Expanded(
                                    flex: 5,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: asideColumn,
                                    ),
                                  ),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  ...mainColumn,
                                  const SizedBox(height: AuroraSpace.xl),
                                  ...asideColumn,
                                ],
                              ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ============================================================================
// Header & Brand Wordmark
// ============================================================================

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({required this.book});

  final Book? book;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final activeBook = book;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _AuroraWordmark(),
              const SizedBox(height: AuroraSpace.sm),
              Semantics(
                header: true,
                child: Text(
                  l10n.homeDashboardTitle,
                  style: v3.typography.display,
                  textScaler: headingScaler(context),
                ),
              ),
              if (activeBook != null) ...[
                const SizedBox(height: AuroraSpace.xxs),
                Text(
                  activeBook.grades.isEmpty
                      ? activeBook.title
                      : '${activeBook.title} · ${l10n.bookMeta(localDigits(context, activeBook.grades.first), localDigits(context, activeBook.editionYear))}',
                  style: v3.typography.bodySmall,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: AuroraSpace.sm),
        const _AuroraProfileButton(),
      ],
    );
  }
}

class _AuroraWordmark extends StatelessWidget {
  const _AuroraWordmark();

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    return Semantics(
      label: AppLocalizations.of(context).appName,
      excludeSemantics: true,
      child: Wrap(
        spacing: AuroraSpace.xs,
        runSpacing: 2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: v3.learningProgress.accent,
              shape: BoxShape.circle,
            ),
          ),
          Text(
            'অধ্যায়',
            style: v3.typography.title.copyWith(
              fontWeight: FontWeight.w700,
              color: v3.textPrimary,
            ),
          ),
          Text(
            'Adhyay',
            style: v3.typography.caption.copyWith(
              color: v3.textTertiary,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _AuroraProfileButton extends StatelessWidget {
  const _AuroraProfileButton();

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final label = AppLocalizations.of(context).profileOpen;
    return Tooltip(
      message: label,
      child: AuroraInteractiveCard(
        onTap: () => context.push(Routes.profile),
        borderRadius: BorderRadius.circular(AuroraRadius.pill),
        semanticLabel: label,
        child: Container(
          width: AuroraV3Theme.minTouchTarget,
          height: AuroraV3Theme.minTouchTarget,
          decoration: BoxDecoration(
            color: v3.surfaceElevated,
            shape: BoxShape.circle,
            border: Border.all(color: v3.borderSubtle),
            boxShadow: v3.elevation.subtle,
          ),
          child: Icon(
            Icons.person_outline_rounded,
            color: v3.textPrimary,
            size: AuroraIconSize.md,
          ),
        ),
      ),
    );
  }
}

class _DemoModeBanner extends StatelessWidget {
  const _DemoModeBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    return AuroraLearningCard(
      variant: AuroraCardVariant.tinted,
      tone: v3.warning,
      padding: const EdgeInsets.symmetric(
        horizontal: AuroraSpace.md,
        vertical: AuroraSpace.sm,
      ),
      radius: AuroraRadius.md,
      child: Row(
        children: [
          Icon(
            Icons.science_outlined,
            size: AuroraIconSize.sm,
            color: v3.warning.foreground,
          ),
          const SizedBox(width: AuroraSpace.xs),
          Expanded(
            child: Text(
              message,
              style: v3.typography.bodySmall.copyWith(
                color: v3.warning.foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Hero: Continue / Start Learning Card
// ============================================================================

class _BookJourneyHero extends ConsumerWidget {
  const _BookJourneyHero({required this.outline});

  final BookOutline outline;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final position = ref.watch(readerPositionProvider);
    final stops = [
      for (final (chapter, sections) in outline.chapters)
        for (final section in sections) (chapter, section),
    ];
    if (stops.isEmpty) {
      return AuroraV3EmptyState(
        icon: Icons.auto_stories_outlined,
        title: l10n.readerMissingTitle,
        message: l10n.readerMissingBody,
      );
    }
    final current = stops.indexWhere(
      (s) => s.$1.id == position?.chapterId && s.$2.id == position?.sectionId,
    );
    final activeIndex = current < 0 ? 0 : current;
    final (chapter, section) = stops[activeIndex];
    final resuming = current >= 0;
    final largeText = auroraLargeText(context);

    final progressRing = AuroraV3ProgressRing(
      value: (activeIndex + 1) / stops.length,
      label: l10n.homeChaptersTitle,
      centerLabel:
          '${localDigits(context, activeIndex + 1)}/${localDigits(context, stops.length)}',
      size: 62,
      strokeWidth: 5.5,
      onHero: true,
    );

    final heroContent = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AuroraSpace.xs,
          runSpacing: AuroraSpace.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            AuroraBadge(
              label: resuming ? l10n.homeContinueTitle : l10n.homeStartTitle,
              icon: Icons.bookmark_rounded,
              onHero: true,
            ),
            if (outline.book.isDemonstration) const DemoBadge(),
          ],
        ),
        const SizedBox(height: AuroraSpace.md),
        if (largeText) ...[
          Text(
            section.title,
            style: v3.typography.headline.copyWith(color: v3.heroText),
          ),
          const SizedBox(height: AuroraSpace.xxs),
          Text(
            '${outline.book.title}, ${chapter.title}',
            style: v3.typography.bodySmall.copyWith(color: v3.heroMuted),
          ),
          const SizedBox(height: AuroraSpace.sm),
          progressRing,
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      section.title,
                      style: v3.typography.headline.copyWith(
                        color: v3.heroText,
                      ),
                    ),
                    const SizedBox(height: AuroraSpace.xxs),
                    Text(
                      '${outline.book.title}, ${chapter.title}',
                      style: v3.typography.bodySmall.copyWith(
                        color: v3.heroMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AuroraSpace.md),
              progressRing,
            ],
          ),
        const SizedBox(height: AuroraSpace.md),
        Wrap(
          spacing: AuroraSpace.xs,
          runSpacing: AuroraSpace.xs,
          children: [
            AuroraAnimatedButton(
              label: resuming ? l10n.homeContinueAction : l10n.homeStartAction,
              icon: Icons.menu_book_rounded,
              style: AuroraAnimatedButtonStyle.heroLime,
              compact: true,
              onPressed: () =>
                  context.go(Routes.section(chapter.id, section.id)),
            ),
            _HeroSecondaryButton(
              label: l10n.homeAskAction,
              icon: Icons.auto_awesome_outlined,
              onPressed: () {
                ref
                    .read(askAboutProvider.notifier)
                    .ask(scopeFor(ref, outline.book, chapter));
                context.go(Routes.teacher);
              },
            ),
          ],
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (outline.book.offlineSince case final downloaded?) ...[
          AuroraLearningCard(
            variant: AuroraCardVariant.tinted,
            tone: v3.verifiedEvidence,
            padding: const EdgeInsets.symmetric(
              horizontal: AuroraSpace.md,
              vertical: AuroraSpace.sm,
            ),
            radius: AuroraRadius.md,
            child: Row(
              children: [
                Icon(
                  Icons.offline_pin_outlined,
                  size: AuroraIconSize.sm,
                  color: v3.verifiedEvidence.foreground,
                ),
                const SizedBox(width: AuroraSpace.xs),
                Expanded(
                  child: Text(
                    l10n.offlineReading(
                      MaterialLocalizations.of(
                        context,
                      ).formatMediumDate(downloaded.toLocal()),
                    ),
                    style: v3.typography.bodySmall.copyWith(
                      color: v3.verifiedEvidence.foreground,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AuroraSpace.md),
        ],
        AuroraLearningCard(
          variant: AuroraCardVariant.hero,
          padding: const EdgeInsets.all(AuroraSpace.lg),
          radius: AuroraRadius.xl,
          child: heroContent,
        ),
      ],
    );
  }
}

class _HeroSecondaryButton extends StatelessWidget {
  const _HeroSecondaryButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final radius = BorderRadius.circular(AuroraRadius.pill);
    return AuroraHapticButton(
      onPressed: onPressed,
      borderRadius: radius,
      semanticLabel: label,
      child: Container(
        constraints: const BoxConstraints(
          minHeight: AuroraV3Theme.minTouchTarget,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: AuroraSpace.sm,
        ),
        decoration: BoxDecoration(
          color: v3.heroText.withValues(alpha: 0.12),
          borderRadius: radius,
          border: Border.all(
            color: v3.heroText.withValues(alpha: 0.28),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: AuroraIconSize.sm, color: v3.heroText),
            const SizedBox(width: AuroraSpace.xs),
            Flexible(
              child: Text(
                label,
                style: v3.typography.labelLarge.copyWith(color: v3.heroText),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Next Recommended Step (Online Server Data Only)
// ============================================================================

class _NextRecommendationBanner extends ConsumerWidget {
  const _NextRecommendationBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final recs = ref.watch(recommendationsProvider).asData?.value ?? const [];
    if (recs.isEmpty) return const SizedBox.shrink();
    final rec = recs.first;
    return Padding(
      padding: const EdgeInsets.only(top: AuroraSpace.md),
      child: AuroraLearningCard(
        variant: AuroraCardVariant.tinted,
        tone: v3.learningProgress,
        padding: const EdgeInsets.all(AuroraSpace.md),
        onTap: () => context.push(recommendationRoute(rec)),
        semanticLabel: l10n.recTitle,
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: v3.surface,
                borderRadius: BorderRadius.circular(AuroraRadius.sm),
                border: Border.all(color: v3.learningProgress.border),
              ),
              child: Icon(
                Icons.lightbulb_outline_rounded,
                color: v3.learningProgress.foreground,
                size: AuroraIconSize.md,
              ),
            ),
            const SizedBox(width: AuroraSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.recTitle,
                    style: v3.typography.label.copyWith(
                      color: v3.learningProgress.foreground,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    recommendationText(l10n, context, rec),
                    style: v3.typography.bodySmall.copyWith(
                      color: v3.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AuroraSpace.xs),
            Icon(
              Icons.chevron_right_rounded,
              color: v3.learningProgress.foreground,
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// AI Teacher Spotlight (Prominent Access + Violet Semantic Identity)
// ============================================================================

class _AiTeacherSpotlight extends StatelessWidget {
  const _AiTeacherSpotlight({required this.api});

  final bool api;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final largeText = auroraLargeText(context);
    const orb = ExcludeSemantics(
      child: AuroraAssistantOrb(size: 42, idleBreaths: 1),
    );
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AuroraBadge(
          label: l10n.teacherWorkspace,
          icon: Icons.auto_awesome_rounded,
          tone: v3.aiContent,
        ),
        const SizedBox(height: AuroraSpace.xs),
        Text(l10n.homeStepAskTitle, style: v3.typography.title),
        const SizedBox(height: 2),
        Text(
          api ? l10n.homeTeacherService : l10n.teacherDemoShort,
          style: v3.typography.bodySmall,
        ),
      ],
    );
    final arrow = Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: v3.aiContent.surface,
        shape: BoxShape.circle,
        border: Border.all(color: v3.aiContent.border),
      ),
      child: Icon(
        Icons.arrow_forward_rounded,
        size: AuroraIconSize.sm,
        color: v3.aiContent.foreground,
      ),
    );

    return AuroraLearningCard(
      variant: AuroraCardVariant.elevated,
      padding: const EdgeInsets.all(AuroraSpace.md),
      onTap: () => context.go(Routes.teacher),
      semanticLabel:
          '${l10n.homeStepAskTitle}. ${api ? l10n.homeTeacherService : l10n.teacherDemoShort}',
      child: largeText
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [orb, arrow],
                ),
                const SizedBox(height: AuroraSpace.sm),
                copy,
              ],
            )
          : Row(
              children: [
                orb,
                const SizedBox(width: AuroraSpace.sm),
                Expanded(child: copy),
                const SizedBox(width: AuroraSpace.sm),
                arrow,
              ],
            ),
    );
  }
}

// ============================================================================
// Quick-Access Study Studio Grid (100% Connected to Live Routes)
// ============================================================================

class _QuickStudyStudio extends StatelessWidget {
  const _QuickStudyStudio({required this.api, required this.online});

  final bool api;
  final bool online;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final largeText = auroraLargeText(context);

    final actions =
        <
          ({
            String label,
            String? subtitle,
            IconData icon,
            AuroraSemanticTone tone,
            VoidCallback onTap,
          })
        >[
          (
            label: api ? l10n.homeBrowseCatalogue : l10n.learnTitle,
            subtitle: l10n.libraryCollection,
            icon: Icons.auto_stories_rounded,
            tone: v3.verifiedEvidence,
            onTap: () => context.go(api ? Routes.choose : Routes.learn),
          ),
          (
            label: l10n.practiceWorkspace,
            subtitle: l10n.practiceOutcomeSummary,
            icon: Icons.fact_check_outlined,
            tone: v3.learningProgress,
            onTap: () => context.go(Routes.practice),
          ),
          (
            label: l10n.photoTitle,
            subtitle: l10n.photoLocalOnly,
            icon: Icons.photo_camera_outlined,
            tone: v3.aiContent,
            onTap: () => context.push(Routes.photo),
          ),
          if (api) ...[
            (
              label: l10n.mathTitle,
              subtitle: l10n.mathSteps,
              icon: Icons.functions_rounded,
              tone: v3.simulation,
              onTap: () => context.push(Routes.math),
            ),
            if (online) ...[
              (
                label: l10n.planTitle,
                subtitle: l10n.planToday,
                icon: Icons.event_note_outlined,
                tone: v3.warning,
                onTap: () => context.push(Routes.plan),
              ),
              (
                label: l10n.cardsTitle,
                subtitle: l10n.cardsReview,
                icon: Icons.style_outlined,
                tone: v3.mastery,
                onTap: () => context.push(Routes.cards),
              ),
            ],
          ] else
            (
              label: l10n.officialTitle,
              subtitle: l10n.officialLinkOnly,
              icon: Icons.menu_book_outlined,
              tone: v3.simulation,
              onTap: () => context.push(Routes.official),
            ),
        ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuroraV3SectionHeader(title: l10n.homeSubjectsTitle),
        const SizedBox(height: AuroraSpace.sm),
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = largeText ? 1 : (constraints.maxWidth >= 560 ? 3 : 2);
            final gap = AuroraSpace.sm;
            final tileWidth = (constraints.maxWidth - gap * (cols - 1)) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final a in actions)
                  SizedBox(
                    width: tileWidth,
                    child: AuroraQuickActionButton(
                      label: a.label,
                      subtitle: a.subtitle,
                      icon: a.icon,
                      tone: a.tone,
                      compact: constraints.maxWidth < 370,
                      onTap: a.onTap,
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

// ============================================================================
// Live Daily Study Plan & Flashcards Strip (Online API Mode Only)
// ============================================================================

class _StudyPlanAndCardsStrip extends ConsumerWidget {
  const _StudyPlanAndCardsStrip({required this.outline});

  final BookOutline? outline;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final recs = ref.watch(recommendationsProvider).asData?.value ?? const [];
    if (recs.isEmpty) return const SizedBox.shrink();
    final plan = ref.watch(studyPlanProvider).asData?.value;
    final decks = ref.watch(decksProvider).asData?.value ?? const <Deck>[];

    final chapterIds = {
      if (outline != null)
        for (final (chapter, _) in outline!.chapters) chapter.id,
    };
    final upcoming = plan == null
        ? const <PlanActivity>[]
        : plan.activities
              .where(
                (a) =>
                    a.status == 'pending' &&
                    (chapterIds.isEmpty || chapterIds.contains(a.chapterId)),
              )
              .take(2)
              .toList();
    final totalCards = decks.fold<int>(0, (sum, d) => sum + d.cards);
    final dueCards = decks.fold<int>(0, (sum, d) => sum + d.due);

    if (upcoming.isEmpty && dueCards == 0) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (upcoming.isNotEmpty) ...[
          AuroraV3SectionHeader(
            title: l10n.planTitle,
            actionLabel: l10n.planToday,
            onAction: () => context.push(Routes.plan),
          ),
          const SizedBox(height: AuroraSpace.xs),
          AuroraLearningCard(
            variant: AuroraCardVariant.outlined,
            padding: const EdgeInsets.all(AuroraSpace.md),
            onTap: () => context.push(Routes.plan),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < upcoming.length; i++) ...[
                  if (i > 0) ...[
                    const SizedBox(height: AuroraSpace.xs),
                    Divider(color: v3.divider, height: 1),
                    const SizedBox(height: AuroraSpace.xs),
                  ],
                  _PlanTaskRow(activity: upcoming[i]),
                ],
              ],
            ),
          ),
        ],
        if (dueCards > 0) ...[
          if (upcoming.isNotEmpty) const SizedBox(height: AuroraSpace.md),
          AuroraAchievementCard(
            title: l10n.cardsTitle,
            metric: l10n.cardsDeckCounts(
              localDigits(context, totalCards),
              localDigits(context, dueCards),
            ),
            subtitle: l10n.cardsReview,
            icon: Icons.style_outlined,
            tone: v3.mastery,
            onTap: () => context.push(Routes.cards),
          ),
        ],
      ],
    );
  }
}

class _PlanTaskRow extends StatelessWidget {
  const _PlanTaskRow({required this.activity});

  final PlanActivity activity;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final concept = conceptName(activity.conceptId);
    final label = switch (activity.kind) {
      'read' => l10n.planLearn(concept),
      'practice' => l10n.planPractice(concept),
      'revise' => l10n.planRevise(concept),
      _ => l10n.planMock,
    };
    return Row(
      children: [
        Icon(
          Icons.radio_button_unchecked_rounded,
          size: AuroraIconSize.sm,
          color: v3.warning.foreground,
        ),
        const SizedBox(width: AuroraSpace.xs),
        Expanded(child: Text(label, style: v3.typography.titleSmall)),
        const SizedBox(width: AuroraSpace.xs),
        AuroraBadge(
          label: l10n.minutes(localDigits(context, activity.minutes)),
          tone: v3.warning,
        ),
      ],
    );
  }
}

// ============================================================================
// Learning Overview & Subject Mastery (Strictly Current-Revision Verified)
// ============================================================================

class _LearningOverviewSection extends ConsumerWidget {
  const _LearningOverviewSection({required this.outline, required this.online});

  final BookOutline outline;
  final bool online;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    // Strict offline isolation: never watch progressProvider when offline.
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

    final recent = report?.history.where(onCurrentRevision).take(3).toList();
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
        .take(2)
        .toList();
    final latestScore = report?.recent
        .where(
          (attempt) =>
              attempt.submitted &&
              attempt.correct != null &&
              attempt.total > 0 &&
              attempt.correct! >= 0 &&
              attempt.correct! <= attempt.total,
        )
        .firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuroraV3SectionHeader(
          title: l10n.homeOverviewTitle,
          actionLabel: online ? l10n.practiceProgressLink : null,
          onAction: online ? () => context.go(Routes.progress) : null,
        ),
        const SizedBox(height: AuroraSpace.sm),
        if (progress?.isLoading == true)
          AuroraCardSkeleton(lines: 2, label: l10n.loading)
        else if (progress?.hasError == true)
          AuroraV3ErrorState(
            title: l10n.errorTitle,
            message: describeError(l10n, progress!.error!),
          )
        else if (report == null || report.isEmpty)
          AuroraV3EmptyState(
            icon: Icons.insights_outlined,
            title: online
                ? l10n.progressEmptyTitle
                : outline.book.offlineSince != null
                ? l10n.homeOverviewTitle
                : l10n.progressEmptyTitle,
            message: online
                ? l10n.progressEmptyBody
                : outline.book.offlineSince != null
                ? l10n.errorNetwork
                : l10n.progressEmptyBody,
            tone: v3.learningProgress,
          )
        else
          AuroraLearningCard(
            variant: AuroraCardVariant.outlined,
            padding: const EdgeInsets.all(AuroraSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.progressBasis, style: v3.typography.bodySmall),
                if (completed!.isNotEmpty) ...[
                  const SizedBox(height: AuroraSpace.md),
                  AuroraAchievementCard(
                    title: l10n.progressCompleted,
                    metric: localDigits(context, completed.length),
                    subtitle: l10n.insightsChaptersBasis,
                    icon: Icons.verified_rounded,
                    tone: v3.mastery,
                  ),
                ],
                if (latestScore != null) ...[
                  const SizedBox(height: AuroraSpace.md),
                  Row(
                    children: [
                      AuroraV3ProgressRing(
                        value: latestScore.correct! / latestScore.total,
                        label: l10n.progressRecent,
                        size: 54,
                        strokeWidth: 5,
                        tone: v3.learningProgress,
                      ),
                      const SizedBox(width: AuroraSpace.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.progressRecent,
                              style: v3.typography.titleSmall,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              l10n.practiceScore(
                                localDigits(context, latestScore.correct!),
                                localDigits(context, latestScore.total),
                              ),
                              style: v3.typography.body,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
                if (recent!.isNotEmpty) ...[
                  const SizedBox(height: AuroraSpace.md),
                  Divider(color: v3.divider, height: 1),
                  const SizedBox(height: AuroraSpace.sm),
                  Text(l10n.progressHistory, style: v3.typography.titleSmall),
                  for (final event in recent)
                    Padding(
                      padding: const EdgeInsets.only(top: AuroraSpace.xs),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            event.kind == ReadingEvent.completed
                                ? Icons.check_circle_outline_rounded
                                : Icons.menu_book_outlined,
                            size: AuroraIconSize.xs,
                            color: event.kind == ReadingEvent.completed
                                ? v3.correct.foreground
                                : v3.textSecondary,
                          ),
                          const SizedBox(width: AuroraSpace.xs),
                          Expanded(
                            child: Text(
                              '${chapters[event.chapterId]} · ${event.kind == ReadingEvent.completed ? l10n.progressMarkedRead : l10n.progressOpened}',
                              style: v3.typography.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                if (topics!.isNotEmpty) ...[
                  const SizedBox(height: AuroraSpace.md),
                  Divider(color: v3.divider, height: 1),
                  const SizedBox(height: AuroraSpace.sm),
                  Text(l10n.progressRevise, style: v3.typography.titleSmall),
                  for (final topic in topics) ...[
                    const SizedBox(height: AuroraSpace.sm),
                    AuroraMasteryIndicator(
                      title: chapters[topic.chapterId]!,
                      statusLabel: l10n.masteryNeedsPractice,
                      level: AuroraMasteryLevel.needsPractice,
                      progress: topic.correct / topic.total,
                      detail: l10n.progressWeak(
                        localDigits(context, topic.correct),
                        localDigits(context, topic.total),
                      ),
                    ),
                  ],
                ],
                if (online) ...[
                  const SizedBox(height: AuroraSpace.sm),
                  Wrap(
                    spacing: AuroraSpace.xs,
                    children: [
                      TextButton.icon(
                        onPressed: () => context.push(Routes.insights),
                        icon: const Icon(Icons.insights_outlined, size: 18),
                        label: Text(l10n.insightsTitle),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

// ============================================================================
// In This Book — Chapters & Visual Trail
// ============================================================================

class _BookChaptersSection extends ConsumerWidget {
  const _BookChaptersSection({required this.outline});

  final BookOutline outline;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final position = ref.watch(readerPositionProvider);
    final stops = [for (final (_, sections) in outline.chapters) ...sections];
    if (stops.isEmpty) return const SizedBox.shrink();
    final current = stops.indexWhere(
      (s) => s.chapterId == position?.chapterId && s.id == position?.sectionId,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuroraV3SectionHeader(
          title: l10n.homeChaptersTitle,
          actionLabel: l10n.learnTitle,
          onAction: () => context.go(Routes.learn),
        ),
        const SizedBox(height: AuroraSpace.sm),
        AuroraLearningCard(
          variant: AuroraCardVariant.outlined,
          padding: const EdgeInsets.all(AuroraSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(AuroraRadius.md),
                child: SizedBox(
                  height: math.min(
                    136.0,
                    MediaQuery.sizeOf(context).height * .22,
                  ),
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
              const SizedBox(height: AuroraSpace.sm),
              Wrap(
                spacing: AuroraSpace.xs,
                runSpacing: AuroraSpace.xxs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    outline.book.title,
                    style: v3.typography.label.copyWith(
                      color: v3.textSecondary,
                    ),
                  ),
                  if (outline.book.isDemonstration) const DemoBadge(),
                ],
              ),
              const SizedBox(height: AuroraSpace.sm),
              for (var i = 0; i < stops.length; i++) ...[
                if (i > 0) const SizedBox(height: AuroraSpace.xs),
                AuroraChapterCard(
                  indexLabel: localDigits(context, i + 1),
                  title: stops[i].title,
                  subtitle: stops[i].blocks == null ? l10n.learnPdfOnly : null,
                  isCurrent:
                      stops[i].id == position?.sectionId &&
                      stops[i].chapterId == position?.chapterId,
                  onTap: () => context.go(
                    Routes.section(stops[i].chapterId, stops[i].id),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// How a Lesson Works — Grounded Learning Promise
// ============================================================================

class _HowLessonWorksCard extends StatelessWidget {
  const _HowLessonWorksCard({
    required this.title,
    required this.headline,
    required this.steps,
  });

  final String title;
  final String headline;
  final List<(IconData, String, String, AuroraSemanticTone)> steps;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuroraV3SectionHeader(title: title),
        const SizedBox(height: AuroraSpace.xxs),
        Text(headline, style: v3.typography.body),
        const SizedBox(height: AuroraSpace.sm),
        AuroraLearningCard(
          variant: AuroraCardVariant.outlined,
          padding: const EdgeInsets.all(AuroraSpace.lg),
          child: Column(
            children: [
              for (var i = 0; i < steps.length; i++)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: 36,
                        child: Column(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: steps[i].$4.surface,
                                shape: BoxShape.circle,
                                border: Border.all(color: steps[i].$4.border),
                              ),
                              child: ExcludeSemantics(
                                child: Icon(
                                  steps[i].$1,
                                  size: AuroraIconSize.sm,
                                  color: steps[i].$4.foreground,
                                ),
                              ),
                            ),
                            if (i < steps.length - 1)
                              Expanded(
                                child: Container(
                                  width: 1.5,
                                  margin: const EdgeInsets.symmetric(
                                    vertical: AuroraSpace.xxs,
                                  ),
                                  color: v3.divider,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AuroraSpace.sm),
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            bottom: i < steps.length - 1 ? AuroraSpace.md : 0,
                          ),
                          child: MergeSemantics(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 6),
                                Text(
                                  '${localDigits(context, i + 1)}. ${steps[i].$2}',
                                  style: v3.typography.titleSmall,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  steps[i].$3,
                                  style: v3.typography.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
