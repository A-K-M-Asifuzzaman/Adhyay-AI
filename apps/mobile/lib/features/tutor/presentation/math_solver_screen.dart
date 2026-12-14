import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/study/study_tools.dart';
import '../../../design/aurora/aurora_motion.dart';
import '../../../design/aurora/aurora_v3_components.dart';
import '../../../design/aurora/aurora_v3_motion.dart';
import '../../../design/aurora/aurora_v3_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/visual/visualization_view.dart';
import '../../../shared/widgets/adhyay_text_field.dart';
import '../../../shared/widgets/states.dart';

/// Aurora 3.0 Mathematical Workspace (F-03): exact steps computed on the server by a
/// restricted deterministic SymPy solver, never generated text. Supports Bangla and
/// English numerals, arithmetic, fractions, percentages, powers, and one-variable
/// linear/quadratic equations.
class MathSolverScreen extends ConsumerStatefulWidget {
  const MathSolverScreen({super.key, this.initial});

  /// A problem handed over, e.g. text read from a photo (the learner can edit it).
  final String? initial;

  @override
  ConsumerState<MathSolverScreen> createState() => _MathSolverScreenState();
}

class _MathSolverScreenState extends ConsumerState<MathSolverScreen> {
  late final _problem = TextEditingController(text: widget.initial ?? '');
  MathSolution? _solution;
  Object? _error;
  bool _busy = false;

  @override
  void dispose() {
    _problem.dispose();
    super.dispose();
  }

  Future<void> _solve() async {
    final tools = ref.read(studyToolsProvider);
    final problem = _problem.text.trim();
    if (tools == null || problem.isEmpty || _busy) return;
    AuroraHaptics.trigger(AuroraHapticKind.light);
    FocusManager.instance.primaryFocus?.unfocus();
    final language = Localizations.localeOf(context).languageCode == 'bn'
        ? 'bn'
        : 'en';
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final solution = await tools.solve(problem, language);
      if (mounted) {
        AuroraHaptics.trigger(AuroraHapticKind.success);
        setState(() => _solution = solution);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _solution = null;
          _error = e;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _errorText(AppLocalizations l10n, Object error) =>
      error is ApiException && error.code == 'validation_error'
      ? l10n.mathUnsupported
      : describeError(l10n, error);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final side = math.max(
      Space.gutter,
      (MediaQuery.sizeOf(context).width - Space.maxContentWidth) / 2,
    );
    final available = ref.watch(studyToolsProvider) != null;
    final solution = _solution;
    final bn = Localizations.localeOf(context).languageCode == 'bn';
    final supportedTags = bn
        ? const ['পাটিগণিত', 'ভগ্নাংশ', 'শতকরা', 'সূচক', 'সরল ও দ্বিঘাত সমীকরণ']
        : const [
            'Arithmetic',
            'Fractions',
            'Percentages',
            'Powers',
            'Linear & quadratic',
          ];

    return Scaffold(
      backgroundColor: v3.canvas,
      appBar: AppBar(title: Text(l10n.mathTitle)),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          side,
          AuroraSpace.md,
          side,
          AuroraSpace.xxxl + 64,
        ),
        children: [
          AuroraLearningCard(
            variant: AuroraCardVariant.elevated,
            padding: EdgeInsets.zero,
            child: Container(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: v3.simulation.accent.withValues(alpha: 0.75),
                    width: 3,
                  ),
                ),
              ),
              padding: const EdgeInsets.all(AuroraSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.mathIntro,
                    style: v3.typography.body.copyWith(color: v3.textSecondary),
                  ),
                  const SizedBox(height: AuroraSpace.sm),
                  AdhyayTextField(
                    label: l10n.mathProblemLabel,
                    controller: _problem,
                    enabled: available && !_busy,
                    maxLines: 2,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _solve(),
                  ),
                  const SizedBox(height: AuroraSpace.xs),
                  AuroraMathSymbolBar(
                    controller: _problem,
                    enabled: available && !_busy,
                  ),
                  const SizedBox(height: AuroraSpace.sm),
                  FilledButton.icon(
                    onPressed: available && !_busy ? _solve : null,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(AuroraV3Theme.minTouchTarget, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AuroraRadius.pill),
                      ),
                    ),
                    icon: _busy
                        ? SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              value: auroraLoadingValue(context),
                            ),
                          )
                        : const Icon(Icons.calculate_outlined),
                    label: Text(l10n.mathSolve),
                  ),
                  const SizedBox(height: AuroraSpace.sm),
                  Wrap(
                    spacing: AuroraSpace.xxs,
                    runSpacing: AuroraSpace.xxs,
                    children: [
                      for (final tag in supportedTags)
                        AuroraBadge(label: tag, tone: v3.simulation),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (!available) ...[
            const SizedBox(height: AuroraSpace.md),
            AuroraLearningCard(
              variant: AuroraCardVariant.tinted,
              tone: v3.warning,
              padding: const EdgeInsets.all(AuroraSpace.md),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.cloud_off_outlined, color: v3.warning.foreground),
                  const SizedBox(width: AuroraSpace.sm),
                  Expanded(
                    child: Text(
                      l10n.mathNeedsServer,
                      style: v3.typography.body.copyWith(
                        color: v3.warning.foreground,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (_error case final error?) ...[
            const SizedBox(height: AuroraSpace.md),
            AuroraLearningCard(
              variant: AuroraCardVariant.tinted,
              tone: v3.mistake,
              padding: const EdgeInsets.all(AuroraSpace.md),
              child: Semantics(
                liveRegion: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.error_outline, color: v3.mistake.foreground),
                    const SizedBox(width: AuroraSpace.sm),
                    Expanded(
                      child: Text(
                        _errorText(l10n, error),
                        style: v3.typography.body.copyWith(
                          color: v3.mistake.foreground,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (solution != null) ...[
            const SizedBox(height: AuroraSpace.lg),
            AuroraStaggeredEntrance(
              index: 0,
              offsetY: 8,
              child: AuroraLearningCard(
                variant: AuroraCardVariant.elevated,
                padding: const EdgeInsets.all(AuroraSpace.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AuroraMathExpressionView(
                      expression: solution.problem,
                      label: l10n.mathProblemLabel,
                      tone: v3.simulation,
                    ),
                    const SizedBox(height: AuroraSpace.md),
                    Semantics(
                      header: true,
                      child: Text(l10n.mathSteps, style: v3.typography.title),
                    ),
                    const SizedBox(height: AuroraSpace.sm),
                    for (final (i, step) in solution.steps.indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AuroraSpace.xs),
                        child: AuroraMathStepCard(
                          stepNumber: localDigits(context, i + 1),
                          text: step,
                        ),
                      ),
                    const SizedBox(height: AuroraSpace.sm),
                    Container(
                      padding: const EdgeInsets.all(AuroraSpace.md),
                      decoration: BoxDecoration(
                        color: v3.correct.surface,
                        borderRadius: BorderRadius.circular(AuroraRadius.md),
                        border: Border.all(
                          color: v3.correct.border,
                          width: 1.25,
                        ),
                      ),
                      child: Semantics(
                        liveRegion: true,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.check_circle_rounded,
                              color: v3.correct.foreground,
                              size: 22,
                            ),
                            const SizedBox(width: AuroraSpace.sm),
                            Expanded(
                              child: SelectionArea(
                                child: Text(
                                  '${l10n.mathAnswer}: ${solution.answer}',
                                  style: v3.typography.title.copyWith(
                                    color: v3.correct.foreground,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (solution.visualization case final picture?) ...[
                      const SizedBox(height: AuroraSpace.md),
                      VisualizationView(payload: picture),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
