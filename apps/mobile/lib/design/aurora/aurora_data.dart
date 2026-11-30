import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'aurora_glass.dart';
import 'aurora_motion.dart';
import 'aurora_tokens.dart';

/// A ring showing [value] (0–1), animated from empty on first build (instantly under
/// reduced motion). It announces itself as a progress value with [label].
class AuroraProgressRing extends StatelessWidget {
  const AuroraProgressRing({
    super.key,
    required this.value,
    required this.label,
    this.size = 72,
    this.stroke = 7,
    this.center,
    this.color,
  });

  final double value;
  final String label;
  final double size, stroke;
  final Widget? center;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = AuroraTokens.of(context);
    final v = value.clamp(0.0, 1.0);
    final still = auroraReducedMotion(context);
    return Semantics(
      label: label,
      value: '${(v * 100).round()}%',
      child: SizedBox.square(
        dimension: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: still ? v : 0, end: v),
          duration: still ? Duration.zero : t.motionSlow,
          curve: t.ease,
          builder: (context, p, child) => CustomPaint(
            painter: _RingPainter(
              p,
              stroke,
              color ?? t.accent,
              (color ?? t.accent).withValues(alpha: t.dark ? 0.16 : 0.14),
              t.highlight,
            ),
            child: child,
          ),
          // The centre is part of the graphic: it shrinks to fit the ring rather than
          // wrap, and the value is announced through the ring's own semantics.
          child: ExcludeSemantics(
            child: Padding(
              padding: EdgeInsets.all(stroke + 6),
              child: Center(
                child: FittedBox(fit: BoxFit.scaleDown, child: center),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.stroke, this.color, this.track, this.tip);

  final double value, stroke;
  final Color color, track, tip;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = track,
    );
    if (value <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * value,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          startAngle: -math.pi / 2,
          endAngle: -math.pi / 2 + math.pi * 2,
          transform: const GradientRotation(-math.pi / 2),
          colors: [
            color.withValues(alpha: 0.55),
            color,
            Color.lerp(color, tip, 0.5)!,
          ],
          stops: const [0, 0.7, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color;
}

/// A section title with an optional action ("See all").
class AuroraSectionHeader extends StatelessWidget {
  const AuroraSectionHeader({
    super.key,
    required this.title,
    this.eyebrow,
    this.action,
    this.onAction,
  });

  final String title;
  final String? eyebrow, action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final t = AuroraTokens.of(context);
    final eyebrowStyle = t.concept == AuroraConcept.obsidian
        ? t.label
        : t.caption.copyWith(color: t.highlight, fontWeight: FontWeight.w600);
    return Semantics(
      header: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (eyebrow != null)
                  Text(
                    t.concept == AuroraConcept.obsidian
                        ? eyebrow!.toUpperCase()
                        : eyebrow!,
                    style: eyebrowStyle,
                  ),
                Text(title, style: t.headline),
              ],
            ),
          ),
          if (action != null)
            AuroraGlassButton(
              label: action!,
              onPressed: onAction,
              kind: AuroraButtonKind.quiet,
            ),
        ],
      ),
    );
  }
}

/// One figure with its meaning: an icon, a value, a caption, an optional change and an
/// optional sparkline. The whole card reads as one sentence to a screen reader.
class AuroraStatCard extends StatelessWidget {
  const AuroraStatCard({
    super.key,
    required this.value,
    required this.caption,
    required this.icon,
    this.delta,
    this.trend,
    this.color,
  });

  final String value, caption;
  final IconData icon;
  final String? delta;
  final List<double>? trend;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = AuroraTokens.of(context);
    final c = color ?? t.accent;
    return Semantics(
      container: true,
      label: '$caption: $value${delta == null ? '' : ', $delta'}',
      excludeSemantics: true,
      child: AuroraGlassPanel(
        radius: t.radiusLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: c.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(t.radiusSm),
                  ),
                  child: Icon(icon, color: c, size: AuroraTokens.iconSm),
                ),
                const Spacer(),
                if (delta != null)
                  Text(
                    delta!,
                    style: t.caption.copyWith(
                      color: t.success,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
            SizedBox(height: t.space[3]),
            Text(value, style: t.numeric),
            SizedBox(height: t.space[1]),
            Text(caption, style: t.caption, maxLines: 2),
            if (trend != null) ...[
              SizedBox(height: t.space[3]),
              SizedBox(
                height: 28,
                width: double.infinity,
                child: CustomPaint(
                  painter: _LinePainter(trend!, c, fill: true),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

enum AuroraChartKind { bars, line }

/// A small chart in a panel. Values are drawn, and also given in words through [summary],
/// which is what a screen reader announces.
class AuroraChartCard extends StatelessWidget {
  const AuroraChartCard({
    super.key,
    required this.title,
    required this.summary,
    required this.values,
    required this.labels,
    this.kind = AuroraChartKind.bars,
    this.highlightLast = true,
  });

  final String title, summary;
  final List<double> values;
  final List<String> labels;
  final AuroraChartKind kind;
  final bool highlightLast;

  @override
  Widget build(BuildContext context) {
    final t = AuroraTokens.of(context);
    return Semantics(
      container: true,
      label: '$title. $summary',
      excludeSemantics: true,
      child: AuroraGlassPanel(
        strong: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: t.title),
            SizedBox(height: t.space[1]),
            Text(summary, style: t.caption),
            SizedBox(height: t.space[4]),
            SizedBox(
              height: 120,
              width: double.infinity,
              child: CustomPaint(
                painter: kind == AuroraChartKind.bars
                    ? _BarPainter(
                        values,
                        t.chart[0],
                        t.chart[1],
                        t.hairline,
                        highlightLast,
                      )
                    : _LinePainter(values, t.chart[0], fill: true),
              ),
            ),
            SizedBox(height: t.space[2]),
            Row(
              children: [
                for (final l in labels)
                  Expanded(
                    child: Text(
                      l,
                      textAlign: TextAlign.center,
                      style: t.caption.copyWith(fontSize: 11),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter(
    this.values,
    this.color,
    this.peak,
    this.grid,
    this.highlightLast,
  );

  final List<double> values;
  final Color color, peak, grid;
  final bool highlightLast;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final max = values.reduce(math.max).clamp(1e-6, double.infinity);
    final slot = size.width / values.length;
    final barW = slot * 0.42;
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var k = 0; k <= 3; k++) {
      final y = size.height * k / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    for (var i = 0; i < values.length; i++) {
      final h = size.height * values[i] / max;
      final x = slot * i + (slot - barW) / 2;
      final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, size.height - h, barW, h),
        Radius.circular(barW / 2),
      );
      final last = highlightLast && i == values.length - 1;
      canvas.drawRRect(
        r,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: last
                ? [peak, peak.withValues(alpha: 0.55)]
                : [color.withValues(alpha: 0.9), color.withValues(alpha: 0.3)],
          ).createShader(r.outerRect),
      );
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.values != values || old.color != color;
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.values, this.color, {this.fill = false});

  final List<double> values;
  final Color color;
  final bool fill;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final lo = values.reduce(math.min), hi = values.reduce(math.max);
    final span = (hi - lo).abs() < 1e-6 ? 1.0 : hi - lo;
    Offset at(int i) => Offset(
      size.width * i / (values.length - 1),
      size.height -
          (values[i] - lo) / span * size.height * 0.85 -
          size.height * 0.05,
    );
    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < values.length; i++) {
      final a = at(i - 1), b = at(i);
      final mid = (a.dx + b.dx) / 2;
      path.cubicTo(mid, a.dy, mid, b.dy, b.dx, b.dy);
    }
    if (fill) {
      final area = Path.from(path)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
      canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withValues(alpha: 0.28), color.withValues(alpha: 0)],
          ).createShader(Offset.zero & size),
      );
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
    canvas.drawCircle(at(values.length - 1), 3.5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.values != values || old.color != color;
}
