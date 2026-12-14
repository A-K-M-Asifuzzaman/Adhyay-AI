// Animated, interactive visualization for a tutor answer (contract §4.3).
// The payload is validated by Visualization.parse; anything else shows only its alt
// text (or nothing). Every value is recomputed from params; nothing in the payload runs.
import 'package:flutter/material.dart';

import '../../design/aurora/aurora.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/format.dart';
import 'visual_models.dart';
import 'visual_painters.dart';

class VisualizationView extends StatefulWidget {
  const VisualizationView({super.key, required this.payload});

  final Map<String, dynamic> payload;

  @override
  State<VisualizationView> createState() => _VisualizationViewState();
}

class _VisualizationViewState extends State<VisualizationView>
    with SingleTickerProviderStateMixin {
  // Listeners see the final status on the last tick, so the play icon stays in step.
  late final AnimationController _progress = AnimationController(vsync: this);

  /// As parsed (fixes slider ranges and scales) and as edited by the controls.
  Visualization? _initial;
  Visualization? _viz;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(VisualizationView old) {
    super.didUpdateWidget(old);
    if (old.payload != widget.payload) {
      _load();
      _started = false;
      _start();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _start();
  }

  void _load() {
    _progress.stop();
    _initial = _viz = Visualization.parse(widget.payload);
  }

  bool get _reduced => auroraReducedMotion(context);

  /// Steps play once on arrival; graphs wait for the learner. Reduced motion shows the
  /// finished state straight away.
  void _start() {
    if (_started || _viz == null) return;
    _started = true;
    switch (_viz!) {
      case CoordinateGraphModel():
        _progress.value = 0.5;
      case WaveModel():
        _progress.value = 0;
      default:
        _progress.value = _reduced ? 1 : 0;
        if (!_reduced) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _play());
        }
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  int get _segments => _viz!.segments;

  /// Distinct states shown by the step counter.
  int get _states => switch (_viz!) {
    LinearEquationModel(:final steps) => steps.length,
    _ => _segments + 1,
  };

  Duration get _total => switch (_viz!) {
    CoordinateGraphModel() ||
    MotionModel() ||
    WaveModel() => const Duration(seconds: 4),
    _ => const Duration(milliseconds: 900) * _segments,
  };

  void _play() {
    if (!mounted) return;
    if (_viz is WaveModel) {
      if (_reduced) return _step(1);
      _progress.repeat(period: _total);
      return;
    }
    if (_progress.value >= 1) _progress.value = 0;
    if (_reduced) {
      _progress.value = 1;
      return;
    }
    _progress.animateTo(1, duration: _total * (1 - _progress.value));
  }

  void _pause() => setState(_progress.stop);

  void _replay() {
    _progress.stop();
    _progress.value = 0;
    _play();
  }

  void _step(int dir) {
    _progress.stop();
    final n = _segments;
    final raw = _progress.value * n;
    var k = dir > 0 ? (raw + 1e-6).floor() + 1 : (raw - 1e-6).ceil() - 1;
    if (_viz is WaveModel) k %= n; // the wave loops
    final target = (k / n).clamp(0.0, 1.0);
    if (_reduced) {
      setState(() => _progress.value = target);
    } else {
      _progress.animateTo(target, duration: AuroraV3Motion.emphasize);
    }
  }

  void _edit(Visualization next) {
    setState(() => _viz = next);
  }

  @override
  Widget build(BuildContext context) {
    final viz = _viz;
    final v3 = AuroraV3Theme.of(context);
    if (viz == null) {
      final alt = Visualization.altText(widget.payload);
      return alt == null
          ? const SizedBox.shrink()
          : Text(
              alt,
              style: v3.typography.body.copyWith(color: v3.textSecondary),
            );
    }
    final l10n = AppLocalizations.of(context);
    String fmt(num v) => localDigits(context, formatNumber(v));
    final palette = VisualPalette(
      ink: v3.textPrimary,
      muted: v3.textSecondary,
      grid: v3.divider,
      primary: v3.learningProgress.accent,
      secondary: v3.aiContent.accent,
      accent: v3.mastery.accent,
      text: v3.typography.caption,
    );
    final title = switch (viz) {
      NumberLineModel() => l10n.visualNumberLine,
      FractionModel() => l10n.visualFraction,
      LinearEquationModel() => l10n.visualLinearEquation,
      CoordinateGraphModel() => l10n.visualCoordinateGraph,
      PythagorasModel() => l10n.visualPythagoras,
      MotionModel() => l10n.visualMotion,
      WaveModel() => l10n.visualWave,
    };
    return AuroraLearningCard(
      variant: AuroraCardVariant.outlined,
      padding: const EdgeInsets.all(AuroraSpace.md),
      child: ListenableBuilder(
        listenable: _progress,
        builder: (context, _) {
          final p = _progress.value;
          final frame = _frame(viz, p, palette, l10n, fmt);
          final discrete =
              viz is! CoordinateGraphModel &&
              viz is! MotionModel &&
              viz is! WaveModel;
          final (state, _) = stepOf(p, _segments);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, style: v3.typography.title),
              const SizedBox(height: AuroraSpace.sm),
              Semantics(
                container: true,
                image: true,
                label: frame.description,
                child: ExcludeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: frame.height,
                        child: frame.onDrag == null
                            ? CustomPaint(painter: frame.painter)
                            : LayoutBuilder(
                                builder: (context, box) => GestureDetector(
                                  onPanDown: (d) => frame.onDrag!(
                                    d.localPosition.dx,
                                    box.maxWidth,
                                  ),
                                  onPanUpdate: (d) => frame.onDrag!(
                                    d.localPosition.dx,
                                    box.maxWidth,
                                  ),
                                  child: CustomPaint(
                                    painter: frame.painter,
                                    size: Size.infinite,
                                  ),
                                ),
                              ),
                      ),
                      const SizedBox(height: AuroraSpace.sm),
                      AuroraMathText(
                        frame.caption ?? frame.description,
                        style: v3.typography.bodySmall.copyWith(
                          color: v3.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              ...frame.controls,
              const SizedBox(height: AuroraSpace.xs),
              Row(
                children: [
                  if (discrete)
                    Expanded(
                      child: Text(
                        l10n.visualStep(
                          localDigits(context, (state + 1).clamp(1, _states)),
                          localDigits(context, _states),
                        ),
                        style: v3.typography.caption,
                      ),
                    )
                  else
                    const Spacer(),
                  IconButton(
                    tooltip: l10n.visualReplay,
                    onPressed: _replay,
                    icon: const Icon(Icons.replay_rounded),
                  ),
                  IconButton(
                    tooltip: l10n.visualStepBack,
                    onPressed: () => _step(-1),
                    icon: const Icon(Icons.skip_previous_rounded),
                  ),
                  IconButton.filledTonal(
                    tooltip: _progress.isAnimating
                        ? l10n.visualPause
                        : l10n.visualPlay,
                    onPressed: _progress.isAnimating ? _pause : _play,
                    icon: Icon(
                      _progress.isAnimating
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.visualStepForward,
                    onPressed: () => _step(1),
                    icon: const Icon(Icons.skip_next_rounded),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  _VisualFrame _frame(
    Visualization viz,
    double p,
    VisualPalette palette,
    AppLocalizations l10n,
    String Function(num) fmt,
  ) {
    switch (viz) {
      case NumberLineModel():
        final (state, _) = stepOf(p, viz.segments);
        final shown = viz.marks.take(state).map(fmt).join(', ');
        final iv = viz.interval;
        return _VisualFrame(
          painter: NumberLinePainter(viz, p, palette, fmt),
          height: 96,
          description: [
            l10n.visualNumberLineState(fmt(viz.min), fmt(viz.max)),
            if (shown.isNotEmpty) l10n.visualMarked(shown),
            if (iv != null && state > viz.marks.length)
              l10n.visualIntervalState(fmt(iv.$1), fmt(iv.$2)),
          ].join(' '),
        );
      case FractionModel():
        return _VisualFrame(
          painter: FractionPainter(viz, p, palette, fmt),
          height: 76.0 * viz.fractions.length,
          description: [
            for (final (n, d) in viz.fractions)
              l10n.visualFractionState('${fmt(n)}/${fmt(d)}', fmt(n), fmt(d)),
          ].join(' '),
          controls: [
            for (var i = 0; i < viz.fractions.length; i++)
              _Stepper(
                name: l10n.visualNumerator(
                  '${fmt(viz.fractions[i].$1)}/${fmt(viz.fractions[i].$2)}',
                ),
                value: fmt(viz.fractions[i].$1),
                onChange: (delta) {
                  final (n, d) = viz.fractions[i];
                  if (n + delta < 0 || n + delta > 3 * d) return;
                  _edit(viz.withNumerator(i, n + delta));
                },
              ),
          ],
        );
      case LinearEquationModel():
        final steps = viz.steps;
        final (state, _) = stepOf(p, viz.segments, steps.length - 1);
        String line(LinearStep s) {
          final eq = s.equation;
          final op = fmt(s.operand?.value ?? 0);
          final operand = s.operand?.d == 1 ? op : '${s.operand}';
          return switch (s.kind) {
            LinearStepKind.start => l10n.visualLinearStart(eq),
            LinearStepKind.subtract => l10n.visualLinearSubtract(operand, eq),
            LinearStepKind.add => l10n.visualLinearAdd(operand, eq),
            LinearStepKind.simplify => l10n.visualLinearSimplify(eq),
            LinearStepKind.divide => l10n.visualLinearDivide(operand, eq),
            LinearStepKind.solution => l10n.visualLinearSolution(eq),
          };
        }

        final lines = [
          for (final s in steps.take(state + 1)) localDigits(context, line(s)),
        ];
        return _VisualFrame(
          painter: LinearEquationPainter(viz, p, palette, fmt),
          height: 170,
          description: lines.last,
          caption: lines.join('\n'),
        );
      case CoordinateGraphModel():
        final x = viz.xAt(p);
        final initial = _initial! as CoordinateGraphModel;
        return _VisualFrame(
          painter: CoordinateGraphPainter(viz, x, palette, fmt),
          height: 220,
          description: l10n.visualGraphState(
            localDigits(context, viz.equation),
            fmt(x),
            fmt(viz.y(x)),
          ),
          onDrag: (dx, width) {
            _progress.stop();
            final n = viz.segments;
            final at = CoordinateGraphPainter.plotFraction(dx, width);
            _progress.value = (at * n).round() / n;
          },
          controls: [
            _Slider(
              name: l10n.visualXValue,
              value: x,
              min: initial.xMin,
              max: initial.xMax,
              divisions: viz.segments,
              format: fmt,
              onChanged: (v) {
                _progress.stop();
                _progress.value = unit(v, viz.xMin, viz.xMax);
              },
            ),
          ],
        );
      case PythagorasModel():
        final a2 = viz.a * viz.a, b2 = viz.b * viz.b;
        return _VisualFrame(
          painter: PythagorasPainter(viz, p, palette, fmt),
          height: 240,
          description: l10n.visualPythagorasState(
            fmt(viz.a),
            fmt(viz.b),
            fmt(a2),
            fmt(b2),
            fmt(a2 + b2),
            fmt(viz.c),
          ),
          controls: [
            for (final (name, value, set) in [
              (
                l10n.visualSideA,
                viz.a,
                (double v) => PythagorasModel(a: v, b: viz.b),
              ),
              (
                l10n.visualSideB,
                viz.b,
                (double v) => PythagorasModel(a: viz.a, b: v),
              ),
            ])
              _Slider(
                name: name,
                value: value,
                min: value < 1 ? value : 1,
                max: PythagorasModel.maxLeg,
                format: fmt,
                onChanged: (v) => _edit(set(_round(v, 0.5))),
              ),
          ],
        );
      case MotionModel():
        final t = viz.tAt(p);
        final initial = _initial! as MotionModel;
        return _VisualFrame(
          painter: MotionPainter(viz, t, palette, fmt),
          height: 210,
          description: l10n.visualMotionState(
            fmt(t),
            fmt(viz.s(t)),
            fmt(viz.v(t)),
          ),
          controls: [
            _Slider(
              name: l10n.visualInitialVelocity,
              value: viz.u,
              min: _lo(-50, initial.u),
              max: _hi(50, initial.u),
              format: fmt,
              onChanged: (v) => _edit(
                MotionModel(u: _round(v, 0.5), a: viz.a, tMax: viz.tMax),
              ),
            ),
            _Slider(
              name: l10n.visualAcceleration,
              value: viz.a,
              min: _lo(-20, initial.a),
              max: _hi(20, initial.a),
              format: fmt,
              onChanged: (v) => _edit(
                MotionModel(u: viz.u, a: _round(v, 0.5), tMax: viz.tMax),
              ),
            ),
          ],
        );
      case WaveModel():
        final initial = _initial! as WaveModel;
        // Four periods of the starting frequency, so a higher frequency moves faster.
        final time = p * 4 / initial.frequency;
        (double, double) range(double v, double bound) =>
            (v / 4, v * 4 > bound ? bound : v * 4);
        final amp = range(initial.amplitude, WaveModel.maxAmplitude);
        final freq = range(initial.frequency, WaveModel.maxFrequency);
        final lambda = range(initial.wavelength, WaveModel.maxWavelength);
        WaveModel wave({double? a, double? f, double? l}) => WaveModel(
          amplitude: a ?? viz.amplitude,
          frequency: f ?? viz.frequency,
          wavelength: l ?? viz.wavelength,
        );
        return _VisualFrame(
          painter: WavePainter(
            viz,
            4 * initial.wavelength,
            amp.$2,
            time,
            palette,
            fmt,
          ),
          height: 170,
          description: l10n.visualWaveState(
            fmt(viz.amplitude),
            fmt(viz.frequency),
            fmt(viz.wavelength),
            fmt(viz.speed),
          ),
          controls: [
            _Slider(
              name: l10n.visualAmplitude,
              value: viz.amplitude,
              min: amp.$1,
              max: amp.$2,
              format: fmt,
              onChanged: (v) => _edit(wave(a: v)),
            ),
            _Slider(
              name: l10n.visualFrequency,
              value: viz.frequency,
              min: freq.$1,
              max: freq.$2,
              format: fmt,
              onChanged: (v) => _edit(wave(f: v)),
            ),
            _Slider(
              name: l10n.visualWavelength,
              value: viz.wavelength,
              min: lambda.$1,
              max: lambda.$2,
              format: fmt,
              onChanged: (v) => _edit(wave(l: v)),
            ),
          ],
        );
    }
  }
}

double _lo(double friendly, double v) => v < friendly ? v : friendly;
double _hi(double friendly, double v) => v > friendly ? v : friendly;
double _round(double v, double step) => (v / step).round() * step;

class _VisualFrame {
  const _VisualFrame({
    required this.painter,
    required this.height,
    required this.description,
    this.caption,
    this.controls = const [],
    this.onDrag,
  });

  final CustomPainter painter;
  final double height;

  /// What a screen reader hears for the current state (localized, local digits).
  final String description;
  final String? caption;
  final List<Widget> controls;

  /// Horizontal drag across the canvas: touch x and canvas width, in pixels.
  final void Function(double dx, double width)? onDrag;
}

class _Slider extends StatelessWidget {
  const _Slider({
    required this.name,
    required this.value,
    required this.min,
    required this.max,
    required this.format,
    required this.onChanged,
    this.divisions,
  });

  final String name;
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final String Function(num) format;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    return Row(
      children: [
        SizedBox(
          width: 112,
          child: Text('$name: ${format(value)}', style: v3.typography.caption),
        ),
        Expanded(
          child: Semantics(
            label: name,
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              divisions: divisions,
              semanticFormatterCallback: format,
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.name,
    required this.value,
    required this.onChange,
  });

  final String name;
  final String value;
  final ValueChanged<int> onChange;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        Expanded(child: Text('$name: $value', style: v3.typography.caption)),
        IconButton(
          tooltip: l10n.visualDecrease(name),
          onPressed: () => onChange(-1),
          icon: const Icon(Icons.remove_rounded),
        ),
        IconButton(
          tooltip: l10n.visualIncrease(name),
          onPressed: () => onChange(1),
          icon: const Icon(Icons.add_rounded),
        ),
      ],
    );
  }
}
