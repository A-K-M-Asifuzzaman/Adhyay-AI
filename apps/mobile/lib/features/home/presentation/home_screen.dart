import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/models.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/adhyay_card.dart';
import '../../../shared/widgets/notices.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/tab_page.dart';
import '../../curriculum/presentation/choose_book_screen.dart';
import '../../curriculum/presentation/section_tile.dart';
import '../../reader/application/reader_position.dart';
import '../../tutor/application/teacher_controller.dart';
import '../../tutor/data/tutor_repository.dart';
import 'atlas_map.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    return TabPage(
      eyebrow: const _Wordmark(),
      title: l10n.homeHeadline,
      children: [
        const SizedBox(height: Space.md),
        Text(
          l10n.homeSubtitle,
          style: text.bodyLarge!.copyWith(color: context.palette.textSecondary),
        ),
        const SizedBox(height: Space.xl),
        AsyncValueView(
          value: ref.watch(bookOutlineProvider),
          onRetry: () => retryCatalogue(ref),
          error: catalogueProblem,
          data: (outline) => _BookJourney(outline: outline),
        ),
        SectionHeader(l10n.homeHowTitle),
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
    );
  }
}

/// Map, continue panel and the section list (the accessible equivalent of the map).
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
    final current = stops.indexWhere((s) => s.$2.id == position?.sectionId);
    final (chapter, section) = stops[current < 0 ? 0 : current];
    // The map yields height to content on short landscape screens.
    final mapHeight = math.min(240.0, MediaQuery.sizeOf(context).height * 0.3);
    final panel = _ContinuePanel(
      book: outline.book,
      chapter: chapter,
      section: section,
      resuming: current >= 0,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stack(
          children: [
            SizedBox(
              height: mapHeight,
              child: AtlasMap(
                stops: [
                  for (var i = 0; i < stops.length; i++)
                    localDigits(context, i + 1),
                ],
                current: current < 0 ? null : current,
                semanticLabel: current < 0
                    ? l10n.homeMapLabelStart
                    : l10n.homeMapLabel(section.title),
              ),
            ),
            // The panel overlaps the map's lower edge so the map reads as ground.
            Padding(
              padding: EdgeInsets.only(top: mapHeight - 36),
              child: panel,
            ),
          ],
        ),
        SectionHeader(l10n.homeChaptersTitle),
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
        for (final (_, s) in stops)
          SectionTile(section: s, current: s.id == position?.sectionId),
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
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        Space.lg,
        Space.lg,
        Space.lg,
        Space.lg,
      ),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.border),
        boxShadow: [
          BoxShadow(
            color: p.textPrimary.withValues(alpha: 0.08),
            offset: const Offset(0, 10),
            blurRadius: 28,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            resuming ? l10n.homeContinueTitle : l10n.homeStartTitle,
            style: text.labelMedium,
          ),
          const SizedBox(height: Space.xs),
          Text(
            section.title,
            style: text.headlineSmall,
            textScaler: headingScaler(context),
          ),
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
                      .read(teacherProvider.notifier)
                      .setScope(scopeFor(ref, book, chapter));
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
                        decoration: BoxDecoration(
                          color: p.actionSoft,
                          borderRadius: BorderRadius.circular(Radii.control),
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
                            color: p.science.withValues(alpha: 0.55),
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
