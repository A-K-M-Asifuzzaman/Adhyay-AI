import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/study/study_tools.dart';
import '../../../design/aurora/aurora_backdrop.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/widgets/adhyay_card.dart';
import '../../../shared/widgets/adhyay_text_field.dart';
import '../../../shared/widgets/states.dart';

/// Step-by-step school maths (F-03): exact steps computed on the server by a restricted
/// SymPy solver, never generated text. Bangla or English, from typed or photo-read text.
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
    final language = Localizations.localeOf(context).languageCode == 'bn'
        ? 'bn'
        : 'en';
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final solution = await tools.solve(problem, language);
      if (mounted) setState(() => _solution = solution);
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
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    final side = math.max(
      Space.gutter,
      (MediaQuery.sizeOf(context).width - Space.maxContentWidth) / 2,
    );
    final available = ref.watch(studyToolsProvider) != null;
    final solution = _solution;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.mathTitle)),
      body: AuroraBackdrop(
        child: ListView(
          padding: EdgeInsets.fromLTRB(side, Space.lg, side, Space.xxl),
          children: [
            Text(l10n.mathIntro, style: text.bodyMedium),
            const SizedBox(height: Space.md),
            AdhyayTextField(
              label: l10n.mathProblemLabel,
              controller: _problem,
              enabled: available && !_busy,
              maxLines: 3,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _solve(),
            ),
            const SizedBox(height: Space.md),
            FilledButton.icon(
              onPressed: available && !_busy ? _solve : null,
              icon: _busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.calculate_outlined),
              label: Text(l10n.mathSolve),
            ),
            if (!available) ...[
              const SizedBox(height: Space.md),
              Text(l10n.mathNeedsServer, style: text.bodyMedium),
            ],
            if (_error case final error?) ...[
              const SizedBox(height: Space.md),
              Semantics(
                liveRegion: true,
                child: Text(
                  _errorText(l10n, error),
                  style: text.bodyMedium!.copyWith(color: p.danger),
                ),
              ),
            ],
            if (solution != null) ...[
              const SizedBox(height: Space.lg),
              AdhyayCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(l10n.mathSteps, style: text.titleMedium),
                    ),
                    const SizedBox(height: Space.sm),
                    for (final (i, step) in solution.steps.indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: Space.xs),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 28,
                              child: Text('${i + 1}.', style: text.bodyMedium),
                            ),
                            Expanded(
                              child: SelectableText(
                                step,
                                style: text.bodyLarge,
                              ),
                            ),
                          ],
                        ),
                      ),
                    const Divider(),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        '${l10n.mathAnswer}: ${solution.answer}',
                        style: text.titleMedium!.copyWith(color: p.actionInk),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
