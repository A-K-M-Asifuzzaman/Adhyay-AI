// CustomPainters for the visualizations. Every value painted is computed by the models
// in visual_models.dart; the painters only map model units to pixels.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'visual_models.dart';

/// Colours and text style for one frame, read from the Aurora theme (light or dark).
class VisualPalette {
  const VisualPalette({
    required this.ink,
    required this.muted,
    required this.grid,
    required this.primary,
    required this.secondary,
    required this.accent,
    required this.text,
  });

  final Color ink;
  final Color muted;
  final Color grid;
  final Color primary;
  final Color secondary;
  final Color accent;
  final TextStyle text;
}

/// Shared helpers. [state] is the completed step and [t] the progress (0..1) of the
/// transition into the next one, derived from the overall progress `p`.
abstract class _VisualPainter extends CustomPainter {
  _VisualPainter(this.palette, this.number);

  final VisualPalette palette;
  final String Function(num) number;

  Paint stroke(Color c, [double w = 1.5]) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round;

  Paint fill(Color c) => Paint()..color = c;

  /// Draws [text] anchored at [at] by [align]; shrinks it to [maxWidth] when needed.
  void label(
    Canvas canvas,
    String text,
    Offset at, {
    Color? color,
    double size = 11,
    FontWeight? weight,
    Alignment align = Alignment.center,
    double? maxWidth,
    double opacity = 1,
  }) {
    if (opacity <= 0) return;
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: palette.text.copyWith(
          fontSize: size,
          fontWeight: weight,
          height: 1.1,
          color: (color ?? palette.ink).withValues(
            alpha: (color ?? palette.ink).a * opacity.clamp(0.0, 1.0),
          ),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final scale = maxWidth != null && tp.width > maxWidth
        ? maxWidth / tp.width
        : 1.0;
    final w = tp.width * scale, h = tp.height * scale;
    final origin = Offset(
      at.dx - w / 2 - align.x * w / 2,
      at.dy - h / 2 - align.y * h / 2,
    );
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.scale(scale);
    tp.paint(canvas, Offset.zero);
    canvas.restore();
    tp.dispose();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

(int, double) stepOf(double p, int segments, [int? last]) {
  final raw = p.clamp(0.0, 1.0) * segments;
  final state = (raw + 1e-9).floor().clamp(0, last ?? segments);
  final t = state >= (last ?? segments) ? 0.0 : (raw - state).clamp(0.0, 1.0);
  return (state, t);
}

class NumberLinePainter extends _VisualPainter {
  NumberLinePainter(this.model, this.p, super.palette, super.number);

  final NumberLineModel model;
  final double p;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 22.0;
    final y = size.height * 0.58;
    double x(double v) => pad + model.position(v) * (size.width - 2 * pad);
    final (state, t) = stepOf(p, model.segments);
    final marks = model.marks.length;

    final iv = model.interval;
    if (iv != null && state >= marks) {
      final reveal = state > marks ? 1.0 : t;
      final band = Rect.fromLTRB(
        x(iv.$1),
        y - 5,
        x(iv.$1) + (x(iv.$2) - x(iv.$1)) * reveal,
        y + 5,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(band, const Radius.circular(5)),
        fill(palette.secondary.withValues(alpha: 0.45)),
      );
    }

    final line = stroke(palette.ink, 2);
    canvas.drawLine(
      Offset(pad - 12, y),
      Offset(size.width - pad + 12, y),
      line,
    );
    for (final dir in [-1.0, 1.0]) {
      final tip = Offset(dir < 0 ? pad - 14 : size.width - pad + 14, y);
      canvas.drawLine(tip, tip + Offset(-dir * 7, -5), line);
      canvas.drawLine(tip, tip + Offset(-dir * 7, 5), line);
    }
    for (final tick in model.ticks) {
      final tx = x(tick.toDouble());
      canvas.drawLine(
        Offset(tx, y - 5),
        Offset(tx, y + 5),
        stroke(palette.muted),
      );
      label(canvas, number(tick), Offset(tx, y + 16), color: palette.muted);
    }

    for (var i = 0; i < marks; i++) {
      final s = i < state ? 1.0 : (i == state ? t : 0.0);
      if (s <= 0) continue;
      final at = Offset(x(model.marks[i]), y);
      canvas.drawCircle(at, 7 * s, fill(palette.primary));
      canvas.drawLine(at, at - Offset(0, 22 * s), stroke(palette.primary, 1.5));
      label(
        canvas,
        number(model.marks[i]),
        at - Offset(0, 32 * s),
        weight: FontWeight.w700,
        size: 12,
        opacity: s,
      );
    }
  }
}

class FractionPainter extends _VisualPainter {
  FractionPainter(this.model, this.p, super.palette, super.number);

  final FractionModel model;
  final double p;

  @override
  void paint(Canvas canvas, Size size) {
    final rows = model.fractions.length;
    final rowH = size.height / rows;
    const labelW = 44.0;
    final (state, t) = stepOf(p, model.segments);
    final colors = [palette.primary, palette.secondary, palette.accent];
    for (var i = 0; i < rows; i++) {
      final (n, d) = model.fractions[i];
      final cy = rowH * (i + 0.5);
      final fillAmount = i < state ? 1.0 : (i == state ? t : 0.0);
      // Stacked n over d.
      label(
        canvas,
        number(n),
        Offset(labelW / 2, cy - 9),
        size: 14,
        weight: FontWeight.w700,
      );
      canvas.drawLine(
        Offset(10, cy),
        Offset(labelW - 10, cy),
        stroke(palette.ink, 1.5),
      );
      label(
        canvas,
        number(d),
        Offset(labelW / 2, cy + 10),
        size: 14,
        weight: FontWeight.w700,
      );

      final wholes = FractionModel.shadedPerWhole(n, d);
      final r = math.min(
        rowH * 0.4,
        (size.width - labelW) / (wholes.length * 2.5),
      );
      for (var w = 0; w < wholes.length; w++) {
        final c = Offset(labelW + r * 1.25 + w * r * 2.5, cy);
        final rect = Rect.fromCircle(center: c, radius: r);
        final sweep = 2 * math.pi * wholes[w] / d * fillAmount;
        if (sweep > 0) {
          canvas.drawArc(
            rect,
            -math.pi / 2,
            sweep,
            true,
            fill(colors[i].withValues(alpha: 0.75)),
          );
        }
        if (d > 1) {
          for (var k = 0; k < d; k++) {
            final a = -math.pi / 2 + 2 * math.pi * k / d;
            canvas.drawLine(
              c,
              c + Offset(math.cos(a), math.sin(a)) * r,
              stroke(palette.muted, 1),
            );
          }
        }
        canvas.drawCircle(c, r, stroke(palette.ink, 1.5));
      }
    }
  }
}

class LinearEquationPainter extends _VisualPainter {
  LinearEquationPainter(this.model, this.p, super.palette, super.number);

  final LinearEquationModel model;
  final double p;

  @override
  void paint(Canvas canvas, Size size) {
    final steps = model.steps;
    final (state, t) = stepOf(p, model.segments, steps.length - 1);
    final cx = size.width / 2;
    final beamY = size.height * 0.36;
    final panY = size.height * 0.74;
    final half = size.width * 0.27;
    final panW = size.width * 0.42;

    // Fulcrum and beam: always level, the equation stays balanced at every step.
    final fulcrum = Path()
      ..moveTo(cx, beamY)
      ..lineTo(cx - 16, size.height - 4)
      ..lineTo(cx + 16, size.height - 4)
      ..close();
    canvas.drawPath(fulcrum, fill(palette.muted.withValues(alpha: 0.5)));
    canvas.drawLine(
      Offset(cx - half, beamY),
      Offset(cx + half, beamY),
      stroke(palette.ink, 4),
    );
    canvas.drawCircle(Offset(cx, beamY), 5, fill(palette.ink));

    for (final side in [-1.0, 1.0]) {
      final ex = cx + side * half;
      final plate = Offset(ex, panY);
      canvas.drawLine(
        Offset(ex, beamY),
        plate - Offset(panW / 2.4, 0),
        stroke(palette.muted, 1),
      );
      canvas.drawLine(
        Offset(ex, beamY),
        plate + Offset(panW / 2.4, 0),
        stroke(palette.muted, 1),
      );
      canvas.drawLine(
        plate - Offset(panW / 2, 0),
        plate + Offset(panW / 2, 0),
        stroke(palette.primary, 4),
      );

      String text(LinearStep s) => side < 0 ? s.left : s.right;
      final current = steps[state];
      label(
        canvas,
        text(current),
        plate - const Offset(0, 16),
        size: 17,
        weight: FontWeight.w700,
        maxWidth: panW,
        opacity: 1 - t,
      );
      if (t > 0) {
        final next = steps[state + 1];
        label(
          canvas,
          text(next),
          plate - const Offset(0, 16),
          size: 17,
          weight: FontWeight.w700,
          maxWidth: panW,
          opacity: t,
        );
        final op = switch (next.kind) {
          LinearStepKind.subtract => '− ${next.operand}',
          LinearStepKind.add => '+ ${next.operand}',
          LinearStepKind.divide => '÷ ${next.operand}',
          _ => null,
        };
        if (op != null) {
          // The same operation drops onto both pans: the scale stays level.
          label(
            canvas,
            op,
            Offset(ex, beamY - 24 + (panY - beamY - 20) * t),
            size: 15,
            weight: FontWeight.w800,
            color: palette.accent,
            opacity: math.sin(math.pi * t),
          );
        }
      }
    }
  }
}

/// Plot frame shared by the line graph and the motion graphs.
class _Frame {
  _Frame(this.rect, this.x0, this.x1, this.y0, this.y1);

  final Rect rect;
  final double x0, x1, y0, y1;

  Offset at(double x, double y) => Offset(
    rect.left + unit(x, x0, x1) * rect.width,
    rect.bottom - unit(y, y0, y1) * rect.height,
  );
}

void _axes(
  _VisualPainter p,
  Canvas canvas,
  _Frame f, {
  int ticks = 5,
  String? xName,
  String? yName,
}) {
  final grid = p.stroke(p.palette.grid, 1);
  for (final x in niceTicks(f.x0, f.x1, count: ticks)) {
    final o = f.at(x, f.y0);
    canvas.drawLine(Offset(o.dx, f.rect.top), o, grid);
    p.label(
      canvas,
      p.number(x),
      o + const Offset(0, 10),
      color: p.palette.muted,
      size: 10,
    );
  }
  for (final y in niceTicks(f.y0, f.y1, count: ticks)) {
    final o = f.at(f.x0, y);
    canvas.drawLine(o, Offset(f.rect.right, o.dy), grid);
    p.label(
      canvas,
      p.number(y),
      o - const Offset(4, 0),
      color: p.palette.muted,
      size: 10,
      align: Alignment.centerRight,
    );
  }
  final axis = p.stroke(p.palette.muted, 1.5);
  if (f.y0 <= 0 && f.y1 >= 0) {
    canvas.drawLine(f.at(f.x0, 0), f.at(f.x1, 0), axis);
  }
  if (f.x0 <= 0 && f.x1 >= 0) {
    canvas.drawLine(f.at(0, f.y0), f.at(0, f.y1), axis);
  }
  canvas.drawRect(f.rect, p.stroke(p.palette.grid, 1));
  if (xName != null) {
    p.label(
      canvas,
      xName,
      Offset(f.rect.right, f.rect.bottom + 20),
      color: p.palette.muted,
      size: 10,
      align: Alignment.centerRight,
    );
  }
  if (yName != null) {
    p.label(
      canvas,
      yName,
      Offset(f.rect.left + 4, f.rect.top + 8),
      color: p.palette.muted,
      size: 10,
      align: Alignment.centerLeft,
    );
  }
}

class CoordinateGraphPainter extends _VisualPainter {
  CoordinateGraphPainter(this.model, this.x, super.palette, super.number);

  final CoordinateGraphModel model;
  final double x;

  static const _left = 40.0, _right = 14.0;

  /// A touch at [dx] on a canvas [width] wide, as 0..1 across the plot area.
  static double plotFraction(double dx, double width) =>
      ((dx - _left) / (width - _left - _right)).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    final (y0, y1) = model.yRange;
    final f = _Frame(
      Rect.fromLTRB(_left, 10, size.width - _right, size.height - 24),
      model.xMin,
      model.xMax,
      y0,
      y1,
    );
    _axes(this, canvas, f, xName: 'x', yName: 'y');
    canvas.drawLine(
      f.at(model.xMin, model.y(model.xMin)),
      f.at(model.xMax, model.y(model.xMax)),
      stroke(palette.primary, 2.5),
    );

    final y = model.y(x);
    final point = f.at(x, y);
    final guide = stroke(palette.accent.withValues(alpha: 0.6), 1);
    canvas.drawLine(point, f.at(x, 0.0.clamp(y0, y1)), guide);
    canvas.drawLine(point, f.at(0.0.clamp(model.xMin, model.xMax), y), guide);
    canvas.drawCircle(point, 7, fill(palette.accent));
    canvas.drawCircle(point, 7, stroke(palette.ink, 1.5));
    final right = point.dx > f.rect.center.dx;
    label(
      canvas,
      '(${number(x)}, ${number(y)})',
      point + Offset(right ? -10 : 10, point.dy < f.rect.top + 24 ? 16 : -16),
      weight: FontWeight.w700,
      size: 12,
      align: right ? Alignment.centerRight : Alignment.centerLeft,
    );
  }
}

class PythagorasPainter extends _VisualPainter {
  PythagorasPainter(this.model, this.p, super.palette, super.number);

  final PythagorasModel model;
  final double p;

  @override
  void paint(Canvas canvas, Size size) {
    final (left, bottom, right, top) = model.bounds;
    final s =
        math.min(size.width / (right - left), size.height / (top - bottom)) *
        0.92;
    final ox = (size.width - (right - left) * s) / 2;
    final oy = (size.height + (top - bottom) * s) / 2;
    Offset at(Pt q) => Offset(ox + (q.$1 - left) * s, oy - (q.$2 - bottom) * s);
    Path poly(List<Pt> pts) => Path()..addPolygon(pts.map(at).toList(), true);
    final (state, t) = stepOf(p, model.segments);

    final a2 = model.a * model.a, b2 = model.b * model.b;
    final squares = [
      (model.squareA, palette.primary, 'a² = ${number(a2)}'),
      (model.squareB, palette.secondary, 'b² = ${number(b2)}'),
      (
        model.squareC,
        palette.accent,
        state >= 4 || (state == 3 && t > 0.5)
            ? '${number(a2)} + ${number(b2)} = ${number(a2 + b2)}'
            : 'c² = ${number(a2 + b2)}',
      ),
    ];
    for (var i = 0; i < 3; i++) {
      final reveal = i < state ? 1.0 : (i == state ? t : 0.0);
      if (reveal <= 0) continue;
      final (pts, color, text) = squares[i];
      final path = poly(pts);
      canvas.drawPath(path, fill(color.withValues(alpha: 0.28 * reveal)));
      canvas.drawPath(path, stroke(color.withValues(alpha: reveal), 2));
      final centre = pts.map(at).reduce((u, v) => u + v) / 4;
      final side = (at(pts[0]) - at(pts[1])).distance;
      label(
        canvas,
        text,
        centre,
        size: 12,
        weight: FontWeight.w700,
        maxWidth: side * 0.9,
        opacity: reveal,
      );
    }

    final tri = poly([model.right, model.endA, model.endB]);
    canvas.drawPath(tri, fill(palette.grid));
    canvas.drawPath(tri, stroke(palette.ink, 2.5));
    final mark = 10.0;
    final o = at(model.right);
    canvas.drawPath(
      Path()
        ..moveTo(o.dx + mark, o.dy)
        ..lineTo(o.dx + mark, o.dy - mark)
        ..lineTo(o.dx, o.dy - mark),
      stroke(palette.ink, 1.2),
    );
    final mid = (at(model.endA) + at(model.endB)) / 2;
    label(
      canvas,
      'c = ${number(model.c)}',
      mid + const Offset(-6, -6),
      size: 11,
      weight: FontWeight.w700,
      align: Alignment.bottomRight,
      maxWidth: size.width * 0.4,
    );
  }
}

class MotionPainter extends _VisualPainter {
  MotionPainter(this.model, this.time, super.palette, super.number);

  final MotionModel model;
  final double time;

  @override
  void paint(Canvas canvas, Size size) {
    final (s0, s1) = model.sRange;
    // Track: the body's position s(t) along a line.
    const trackY = 18.0;
    final track = Rect.fromLTRB(16, trackY, size.width - 16, trackY);
    canvas.drawLine(
      track.centerLeft,
      track.centerRight,
      stroke(palette.muted, 2),
    );
    final bx = track.left + unit(model.s(time), s0, s1) * track.width;
    final zero = track.left + unit(0, s0, s1) * track.width;
    canvas.drawLine(
      Offset(zero, trackY - 6),
      Offset(zero, trackY + 6),
      stroke(palette.muted),
    );
    canvas.drawCircle(Offset(bx, trackY), 9, fill(palette.accent));
    canvas.drawCircle(Offset(bx, trackY), 9, stroke(palette.ink, 1.5));

    final top = trackY + 26;
    const gap = 12.0;
    final hw = (size.width - gap) / 2;
    Rect half(int i) => Rect.fromLTRB(
      i * (hw + gap) + 34,
      top,
      i * (hw + gap) + hw - 4,
      size.height - 24,
    );
    final graphs = [
      (
        _Frame(half(0), 0, model.tMax, s0, s1),
        model.s,
        's (m)',
        palette.primary,
      ),
      (
        _Frame(half(1), 0, model.tMax, model.vRange.$1, model.vRange.$2),
        model.v,
        'v (m/s)',
        palette.secondary,
      ),
    ];
    for (final (f, fn, name, color) in graphs) {
      _axes(this, canvas, f, ticks: 3, xName: 't (s)', yName: name);
      Path curve(double until) {
        final path = Path();
        const n = 60;
        for (var k = 0; k <= n; k++) {
          final tk = until * k / n;
          final o = f.at(tk, fn(tk));
          k == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
        }
        return path;
      }

      canvas.drawPath(
        curve(model.tMax),
        stroke(color.withValues(alpha: 0.25), 2),
      );
      canvas.drawPath(curve(time), stroke(color, 2.5));
      canvas.drawCircle(f.at(time, fn(time)), 5, fill(palette.accent));
    }
  }
}

class WavePainter extends _VisualPainter {
  WavePainter(
    this.model,
    this.window,
    this.maxAmplitude,
    this.time,
    super.palette,
    super.number,
  );

  final WaveModel model;

  /// Visible length along x and the y half-height, fixed by the payload so the
  /// sliders visibly change the wave.
  final double window;
  final double maxAmplitude;
  final double time;

  @override
  void paint(Canvas canvas, Size size) {
    const padX = 16.0;
    final mid = size.height * 0.55;
    final half = size.height * 0.36;
    double px(double x) => padX + x / window * (size.width - 2 * padX);
    double py(double y) => mid - y / maxAmplitude * half;

    canvas.drawLine(
      Offset(padX, mid),
      Offset(size.width - padX, mid),
      stroke(palette.muted, 1),
    );
    final path = Path();
    const n = 240;
    for (var k = 0; k <= n; k++) {
      final x = window * k / n;
      final o = Offset(px(x), py(model.y(x, time)));
      k == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(path, stroke(palette.primary, 2.5));

    // First crest at or after x = 0: x/λ − f·t = ¼ + k.
    final phase = 0.25 + model.frequency * time;
    final crest = model.wavelength * (phase - (phase / 1).floorToDouble());
    if (crest + model.wavelength <= window) {
      final y = py(model.amplitude) - 12;
      final a = Offset(px(crest), y),
          b = Offset(px(crest + model.wavelength), y);
      final bracket = stroke(palette.accent, 1.5);
      canvas.drawLine(a, b, bracket);
      canvas.drawLine(a, a + const Offset(0, 6), bracket);
      canvas.drawLine(b, b + const Offset(0, 6), bracket);
      label(
        canvas,
        'λ = ${number(model.wavelength)}',
        (a + b) / 2 - const Offset(0, 9),
        size: 11,
        weight: FontWeight.w700,
        color: palette.accent,
      );
    }
    if (crest <= window) {
      final c = px(crest);
      canvas.drawLine(
        Offset(c, mid),
        Offset(c, py(model.amplitude)),
        stroke(palette.secondary, 1.5),
      );
      label(
        canvas,
        'A',
        Offset(c + 8, (mid + py(model.amplitude)) / 2),
        size: 11,
        weight: FontWeight.w700,
        color: palette.secondary,
        align: Alignment.centerLeft,
      );
    }
    // One particle of the medium only moves up and down.
    final x = window / 2;
    canvas.drawCircle(
      Offset(px(x), py(model.y(x, time))),
      6,
      fill(palette.accent),
    );
  }
}
