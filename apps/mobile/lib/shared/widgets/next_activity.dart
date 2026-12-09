import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/palette.dart';
import '../../app/theme/theme.dart';
import '../../core/navigation/routes.dart';
import '../../core/study/learning_repository.dart';
import '../../l10n/generated/app_localizations.dart';
import '../format.dart';
import 'adhyay_card.dart';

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
    final text = Theme.of(context).textTheme;
    final recs = ref.watch(recommendationsProvider).asData?.value ?? const [];
    if (recs.isEmpty) return const SizedBox.shrink();
    final r = recs.first;
    final card = AdhyayCard(
      emphasis: true,
      onTap: () => context.push(recommendationRoute(r)),
      semanticLabel: l10n.recTitle,
      child: Row(
        children: [
          Icon(Icons.lightbulb_outline, color: context.palette.actionInk),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.recTitle, style: text.labelLarge),
                Text(
                  recommendationText(l10n, context, r),
                  style: text.bodyMedium,
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right),
        ],
      ),
    );
    return Padding(
      padding: EdgeInsets.only(top: gap),
      child: card,
    );
  }
}
