import 'package:flutter/material.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/widgets/adhyay_card.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/tab_page.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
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
        EmptyState(
          icon: Icons.school_outlined,
          title: l10n.homeClassEmptyTitle,
          body: l10n.homeClassEmptyBody,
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
          Text('ADHYAY', style: text.labelSmall!.copyWith(letterSpacing: 1.6)),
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
                          child: Icon(steps[i].$1, size: 20, color: p.action),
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
