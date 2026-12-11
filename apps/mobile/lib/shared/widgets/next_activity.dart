import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/navigation/routes.dart';
import '../../core/study/learning_repository.dart';
import '../../design/aurora/aurora_v3_components.dart';
import '../../design/aurora/aurora_v3_tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../format.dart';

String recommendationText(
  AppLocalizations l10n,
  BuildContext context,
  Recommendation r,
) {
  final concept = conceptName(r.conceptId);
  String n(String key) => localDigits(context, r.evidence[key] ?? 0);
  return switch (r.reason) {
    'weak_concept' => l10n.recWeak(concept, n('correct'), n('answers')),
    'insufficient_data' => l10n.recInsufficient(
      concept,
      n('answers'),
      n('needed'),
    ),
    'recent_mistakes' => l10n.recMistakes(n('wrong_this_week')),
    'cards_due' => l10n.recCards(n('due')),
    'continue_reading' => l10n.recRead,
    'planned_today' => l10n.recPlanned(n('minutes'), n('days_to_exam')),
    'all_secure' => l10n.recSecure,
    _ => l10n.recExamSoon,
  };
}

String recommendationRoute(Recommendation r) => switch (r.kind) {
  'flashcards' => Routes.cards,
  'read' => Routes.learn,
  'study_plan' => Routes.plan,
  _ => Routes.practice,
};

/// The single most useful next step, with the evidence behind it.
class NextActivityCard extends ConsumerWidget {
  const NextActivityCard({super.key, this.gap = 0});

  /// Space above the card, only when there is something to show.
  final double gap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final recs = ref.watch(recommendationsProvider).asData?.value ?? const [];
    if (recs.isEmpty) return const SizedBox.shrink();
    final r = recs.first;
    final (icon, tone) = switch (r.kind) {
      'flashcards' => (Icons.style_rounded, v3.aiContent),
      'read' => (Icons.menu_book_rounded, v3.verifiedEvidence),
      'study_plan' => (Icons.event_note_rounded, v3.warning),
      _ => (Icons.lightbulb_outline_rounded, v3.learningProgress),
    };
    final card = AuroraLearningCard(
      variant: AuroraCardVariant.tinted,
      tone: tone,
      padding: const EdgeInsets.all(AuroraSpace.md),
      onTap: () => context.push(recommendationRoute(r)),
      semanticLabel: l10n.recTitle,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: v3.surface,
              borderRadius: BorderRadius.circular(AuroraRadius.sm),
              border: Border.all(color: tone.border),
            ),
            child: Icon(icon, color: tone.foreground, size: AuroraIconSize.md),
          ),
          const SizedBox(width: AuroraSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.recTitle,
                  style: v3.typography.labelLarge.copyWith(
                    color: tone.foreground,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  recommendationText(l10n, context, r),
                  style: v3.typography.body,
                ),
              ],
            ),
          ),
          const SizedBox(width: AuroraSpace.xs),
          Icon(
            Icons.chevron_right_rounded,
            color: tone.foreground,
            size: AuroraIconSize.md,
          ),
        ],
      ),
    );
    return Padding(
      padding: EdgeInsets.only(top: gap),
      child: card,
    );
  }
}
