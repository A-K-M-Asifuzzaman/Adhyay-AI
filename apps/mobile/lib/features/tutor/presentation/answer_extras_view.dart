import 'package:flutter/material.dart';

import '../../../design/aurora/aurora_v3_components.dart';
import '../../../design/aurora/aurora_v3_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../data/answer_extras.dart';
// Swap for `../../visual/...` once workstream D's VisualizationView is merged.
import '../../../shared/visual/visualization_view.dart';

/// Contract 4.2 verification as badges. States only, never a percentage.
class VerificationBadges extends StatelessWidget {
  const VerificationBadges({super.key, required this.verification});

  final AnswerVerification verification;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final badges = <AuroraBadge>[
      ...switch (verification.source) {
        'verified' => [
          AuroraBadge(
            label: l10n.verifySourceVerified,
            icon: Icons.verified_outlined,
            tone: v3.verifiedEvidence,
          ),
        ],
        'insufficient' => [
          AuroraBadge(
            label: l10n.verifyEvidenceInsufficient,
            icon: Icons.help_outline_rounded,
            tone: v3.warning,
          ),
        ],
        'unavailable' => [
          AuroraBadge(
            label: l10n.verifyUnavailable,
            icon: Icons.hourglass_empty_rounded,
            tone: v3.warning,
          ),
        ],
        _ => const <AuroraBadge>[],
      },
      ...switch (verification.calculation) {
        'verified' => [
          AuroraBadge(
            label: l10n.verifyCalculationVerified,
            icon: Icons.calculate_outlined,
            tone: v3.correct,
          ),
        ],
        'failed' => [
          AuroraBadge(
            label: l10n.verifyCalculationFailed,
            icon: Icons.error_outline_rounded,
            tone: v3.mistake,
          ),
        ],
        // Only once: a missing source check already shows the same label.
        'unavailable' when verification.source != 'unavailable' => [
          AuroraBadge(
            label: l10n.verifyUnavailable,
            icon: Icons.hourglass_empty_rounded,
            tone: v3.warning,
          ),
        ],
        _ => const <AuroraBadge>[],
      },
    ];
    if (badges.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: AuroraSpace.xs,
      runSpacing: AuroraSpace.xxs,
      children: badges,
    );
  }
}

/// The worked maths: concept, given, formula, steps, final answer and its check.
class MathWorkCard extends StatelessWidget {
  const MathWorkCard({super.key, required this.math});

  final AnswerMath math;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final body = v3.typography.body.copyWith(color: v3.textPrimary);
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(
        top: AuroraSpace.sm,
        bottom: AuroraSpace.xxs,
      ),
      child: Text(text, style: v3.typography.overline),
    );
    final passed = math.checkPassed;
    return Container(
      key: const ValueKey('math-work'),
      width: double.infinity,
      padding: const EdgeInsets.all(AuroraSpace.sm),
      decoration: BoxDecoration(
        color: v3.surfaceSubtle,
        borderRadius: BorderRadius.circular(AuroraRadius.md),
        border: Border.all(color: v3.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (math.concept case final concept?) ...[
            heading(l10n.mathConcept),
            Text(concept, style: body),
          ],
          if (math.given.isNotEmpty) ...[
            heading(l10n.mathGiven),
            for (final g in math.given) Text('• $g', style: body),
          ],
          if (math.formula case final formula?) ...[
            heading(l10n.mathFormula),
            Text(formula, style: body),
          ],
          if (math.steps.isNotEmpty) ...[
            heading(l10n.mathSteps),
            for (var i = 0; i < math.steps.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: AuroraSpace.xxs),
                child: Text(
                  '${localDigits(context, i + 1)}. ${math.steps[i]}',
                  style: body,
                ),
              ),
          ],
          if (math.finalAnswer case final finalAnswer?) ...[
            heading(l10n.mathFinalAnswer),
            Text(
              finalAnswer,
              style: v3.typography.titleSmall.copyWith(color: v3.textPrimary),
            ),
          ],
          if (passed != null) ...[
            const SizedBox(height: AuroraSpace.sm),
            AuroraBadge(
              label: passed ? l10n.mathCheckPassed : l10n.mathCheckFailed,
              icon: passed
                  ? Icons.check_circle_outline_rounded
                  : Icons.error_outline_rounded,
              tone: passed ? v3.correct : v3.mistake,
            ),
            if (math.checkDetail case final detail?)
              Padding(
                padding: const EdgeInsets.only(top: AuroraSpace.xxs),
                child: Text(
                  detail,
                  style: v3.typography.caption.copyWith(
                    color: v3.textSecondary,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Host slot for a contract 4.3 visualization; the view validates and may draw nothing.
class VisualizationSlot extends StatelessWidget {
  const VisualizationSlot({super.key, required this.payload});

  final Map<String, dynamic> payload;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AuroraSpace.sm),
    child: VisualizationView(payload: payload),
  );
}

/// `needs_clarification`: the question matched several places in the book. Each candidate
/// asks again about exactly that page; otherwise the learner picks a page in the reader.
class ClarificationCard extends StatelessWidget {
  const ClarificationCard({
    super.key,
    required this.reference,
    required this.onCandidate,
    required this.onPickPage,
  });

  final AnswerReference? reference;
  final ValueChanged<ReferenceCandidate>? onCandidate;
  final VoidCallback onPickPage;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final candidates = reference?.candidates ?? const <ReferenceCandidate>[];
    return AuroraLearningCard(
      variant: AuroraCardVariant.tinted,
      tone: v3.aiContent,
      padding: const EdgeInsets.all(AuroraSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.clarifyTitle, style: v3.typography.titleLarge),
          const SizedBox(height: AuroraSpace.xs),
          Text(
            candidates.isEmpty ? l10n.clarifyNoCandidates : l10n.clarifyBody,
            style: v3.typography.body.copyWith(color: v3.textSecondary),
          ),
          const SizedBox(height: AuroraSpace.sm),
          Wrap(
            spacing: AuroraSpace.xs,
            runSpacing: AuroraSpace.xs,
            children: [
              for (final c in candidates)
                ActionChip(
                  key: ValueKey('clarify-${c.pageId}'),
                  avatar: const Icon(Icons.description_outlined, size: 18),
                  label: Text(
                    c.label ??
                        l10n.clarifyPage(
                          localDigits(context, c.printedPage ?? '?'),
                        ),
                  ),
                  onPressed: onCandidate == null ? null : () => onCandidate!(c),
                ),
              ActionChip(
                key: const ValueKey('clarify-pick-page'),
                avatar: const Icon(Icons.menu_book_outlined, size: 18),
                label: Text(l10n.clarifyPickPage),
                onPressed: onPickPage,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
