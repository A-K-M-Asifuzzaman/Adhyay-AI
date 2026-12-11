import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'aurora_tokens.dart';

/// The atmospheric background of a concept, painted in code (no photographs or third-party
/// artwork). Static and isolated in a repaint boundary: it is painted once per size and
/// never repaints with the content scrolling over it. The lightweight appearance paints a
/// plain gradient instead.
class AuroraBackdrop extends StatelessWidget {
  const AuroraBackdrop({super.key, this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final t = AuroraTokens.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(
            painter: t.lightweight
                ? _PlainBackdrop(t.backdrop, t.dark)
                : switch (t.concept) {
                    AuroraConcept.forest => _ForestBackdrop(t.backdrop, t.dark),
                    AuroraConcept.obsidian => _ObsidianBackdrop(
                      t.backdrop,
                      t.dark,
                    ),
                    AuroraConcept.celestial => _CelestialBackdrop(
                      t.backdrop,
                      t.dark,
                    ),
                  },
          ),
        ),
        ?child,
      ],
    );
  }
}

abstract class _Backdrop extends CustomPainter {
  _Backdrop(this.c, this.dark);

  /// backdrop[0..3] deep to light, [4] the concept's warm light.
  final List<Color> c;
  final bool dark;

  @override
  bool shouldRepaint(covariant _Backdrop old) => old.c != c || old.dark != dark;

  void glow(
    Canvas canvas,
    Offset at,
    double radius,
    Color color,
    double alpha,
  ) {
    canvas.drawCircle(
      at,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: alpha),
            color.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: at, radius: radius)),
    );
  }
}

class _PlainBackdrop extends _Backdrop {
  _PlainBackdrop(super.c, super.dark);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark ? [c[0], c[1], c[2]] : [c[0], c[1], c[1]],
        ).createShader(rect),
    );
  }
}

/// Ridges under an aurora: mountains in layers, ribbons of light, mist, low warm sun.
class _ForestBackdrop extends _Backdrop {
  _ForestBackdrop(super.c, super.dark);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark ? [c[0], c[1], c[2]] : [c[0], c[1], c[2]],
          stops: const [0, 0.55, 1],
        ).createShader(rect),
    );
    glow(
      canvas,
      Offset(w * 0.78, h * 0.42),
      w * 0.55,
      c[4],
      dark ? 0.20 : 0.35,
    );
    // Aurora ribbons across the upper sky.
    final ribbon = dark ? Color.lerp(c[3], Colors.white, 0.35)! : c[3];
    for (var i = 0; i < 3; i++) {
      final y = h * (0.02 + i * 0.06);
      final path = Path()..moveTo(-w * 0.1, y + 40);
      for (var x = 0.0; x <= w * 1.2; x += w / 8) {
        path.lineTo(x, y + math.sin(x / w * math.pi * 2 + i) * h * 0.035);
      }
      path
        ..lineTo(w * 1.2, y + h * 0.16)
        ..lineTo(-w * 0.1, y + h * 0.16)
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 26 + i * 8.0)
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              ribbon.withValues(alpha: 0),
              ribbon.withValues(alpha: dark ? 0.55 - i * 0.12 : 0.42 - i * 0.1),
              ribbon.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromLTWH(0, y - 20, w, h * 0.2)),
      );
    }
    // Ridges, far to near.
    final ridges = dark
        ? [c[2].withValues(alpha: 0.75), c[1], c[0]]
        : [c[2].withValues(alpha: 0.55), c[3].withValues(alpha: 0.7), c[3]];
    for (var i = 0; i < ridges.length; i++) {
      final base = h * (0.56 + i * 0.13);
      final path = Path()..moveTo(0, base);
      final rnd = math.Random(7 + i);
      for (var x = 0.0; x <= w; x += w / 6) {
        path.lineTo(x, base - rnd.nextDouble() * h * (0.12 - i * 0.025));
      }
      path
        ..lineTo(w, base)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();
      canvas.drawPath(path, Paint()..color = ridges[i]);
      // Mist along each ridge.
      canvas.drawRect(
        Rect.fromLTWH(0, base - h * 0.05, w, h * 0.1),
        Paint()
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 30)
          ..color = (dark ? c[3] : Colors.white).withValues(
            alpha: dark ? 0.08 : 0.35,
          ),
      );
    }
  }
}

/// Architectural depth: a perspective grid, two light pools and angled glass planes.
class _ObsidianBackdrop extends _Backdrop {
  _ObsidianBackdrop(super.c, super.dark);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c[0], c[1], c[2]],
        ).createShader(rect),
    );
    glow(canvas, Offset(w * 0.15, h * 0.18), w * 0.9, c[3], dark ? 0.55 : 0.45);
    glow(canvas, Offset(w * 0.95, h * 0.7), w * 0.7, c[4], dark ? 0.16 : 0.12);
    // Perspective floor grid.
    final grid = Paint()
      ..color = (dark ? Colors.white : c[4]).withValues(
        alpha: dark ? 0.05 : 0.07,
      )
      ..strokeWidth = 1;
    final horizon = h * 0.58, vanish = Offset(w * 0.5, horizon);
    for (var i = -8; i <= 8; i++) {
      canvas.drawLine(vanish, Offset(w * 0.5 + i * w * 0.22, h), grid);
    }
    for (var k = 1; k <= 9; k++) {
      final y = horizon + (h - horizon) * math.pow(k / 9, 1.8);
      canvas.drawLine(Offset(0, y), Offset(w, y), grid);
    }
    // Angled glass planes.
    for (final (x, y, a) in [(0.62, 0.08, 0.12), (0.05, 0.36, 0.08)]) {
      canvas.save();
      canvas.translate(w * x, h * y);
      canvas.rotate(-0.32);
      final plane = Rect.fromLTWH(0, 0, w * 0.55, h * 0.16);
      canvas.drawRRect(
        RRect.fromRectAndRadius(plane, const Radius.circular(10)),
        Paint()
          ..shader = LinearGradient(
            colors: [
              Colors.white.withValues(alpha: dark ? a : a * 2.5),
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(plane),
      );
      canvas.restore();
    }
  }
}

/// Night sky: nebulae, a seeded starfield, and a luminous horizon arc.
class _CelestialBackdrop extends _Backdrop {
  _CelestialBackdrop(super.c, super.dark);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [c[0], c[1], c[2]],
          stops: const [0, 0.6, 1],
        ).createShader(rect),
    );
    glow(
      canvas,
      Offset(w * 0.85, h * 0.12),
      w * 0.75,
      c[3],
      dark ? 0.45 : 0.45,
    );
    glow(canvas, Offset(w * 0.05, h * 0.45), w * 0.6, c[2], dark ? 0.5 : 0.35);
    if (dark) {
      final rnd = math.Random(42);
      final star = Paint();
      for (var i = 0; i < (w * h / 2600).clamp(60, 420); i++) {
        final r = rnd.nextDouble();
        star.color = Colors.white.withValues(alpha: 0.25 + r * 0.6);
        canvas.drawCircle(
          Offset(rnd.nextDouble() * w, rnd.nextDouble() * h * 0.8),
          0.4 + r * r * 1.3,
          star,
        );
      }
    }
    // The horizon of a planet, lit from below.
    final centre = Offset(w * 0.5, h * 1.62);
    final radius = h * 0.82;
    canvas.drawCircle(
      centre,
      radius + 40,
      Paint()
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 50)
        ..color = c[4].withValues(alpha: dark ? 0.35 : 0.55),
    );
    canvas.drawCircle(
      centre,
      radius,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -1),
          radius: 0.9,
          colors: dark ? [c[2], c[0]] : [Colors.white, c[1]],
        ).createShader(Rect.fromCircle(center: centre, radius: radius)),
    );
    canvas.drawCircle(
      centre,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = c[4].withValues(alpha: dark ? 0.7 : 0.9),
    );
  }
}
