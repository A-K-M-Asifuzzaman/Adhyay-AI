import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme/palette.dart';
import '../../app/theme/theme.dart';

/// The woven diamond of Jamdani muslin: a lozenge with a dot at its heart. Decorative
/// only: every motif here is excluded from semantics and carries no information.
void _diamond(Canvas canvas, Offset c, double r, Paint stroke, Paint dot) {
  final path = Path()
    ..moveTo(c.dx, c.dy - r)
    ..lineTo(c.dx + r, c.dy)
    ..lineTo(c.dx, c.dy + r)
    ..lineTo(c.dx - r, c.dy)
    ..close();
  canvas.drawPath(path, stroke);
  canvas.drawCircle(c, r * 0.22, dot);
}

/// A single row of woven diamonds under a page title.
class JamdaniBand extends StatelessWidget {
  const JamdaniBand({super.key, this.width = 132, this.height = 12});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size(width, height),
        painter: _BandPainter(p.action, p.accent),
      ),
    );
  }
}

class _BandPainter extends CustomPainter {
  _BandPainter(this.thread, this.accent);

  final Color thread;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.height / 2;
    final stroke = Paint()
      ..color = thread
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final dot = Paint()..color = accent;
    final line = Paint()
      ..color = thread
      ..strokeWidth = 1.6;
    var x = r;
    var i = 0;
    while (x + r <= size.width) {
      _diamond(
        canvas,
        Offset(x, r),
        r,
        stroke,
        i.isEven ? dot : (Paint()..color = thread),
      );
      if (x + 3 * r <= size.width) {
        canvas.drawLine(Offset(x + r, r), Offset(x + 2 * r, r), line);
      }
      x += 3 * r;
      i++;
    }
  }

  @override
  bool shouldRepaint(_BandPainter old) =>
      old.thread != thread || old.accent != accent;
}

/// A woven field of diamonds, for hero panels. [opacity] keeps text on top legible.
class JamdaniPattern extends StatelessWidget {
  const JamdaniPattern({
    super.key,
    required this.color,
    required this.accent,
    this.cell = 28,
    this.opacity = 0.22,
  });

  final Color color;
  final Color accent;
  final double cell;
  final double opacity;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _FieldPainter(
          color.withValues(alpha: opacity),
          accent.withValues(alpha: math.min(1, opacity * 3)),
          cell,
        ),
      ),
    ),
  );
}

class _FieldPainter extends CustomPainter {
  _FieldPainter(this.color, this.accent, this.cell);

  final Color color;
  final Color accent;
  final double cell;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final dot = Paint()..color = accent;
    final r = cell * 0.36;
    for (var row = 0; row * cell * 0.5 < size.height + cell; row++) {
      final y = row * cell * 0.5;
      final shift = row.isOdd ? cell / 2 : 0.0;
      for (var x = shift; x < size.width + cell; x += cell) {
        _diamond(canvas, Offset(x, y), r, stroke, dot);
      }
    }
  }

  @override
  bool shouldRepaint(_FieldPainter old) =>
      old.color != color || old.accent != accent || old.cell != cell;
}

/// The indigo hero panel: woven ground, ink edge, hard shadow. Text inside uses the
/// panel's own colours ([AdhyayPalette.onHero]), set through a local text theme.
class HeroPanel extends StatelessWidget {
  const HeroPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Space.xl),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    final text = theme.textTheme.apply(
      bodyColor: p.onHero,
      displayColor: p.onHero,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.card),
        boxShadow: inkShadow(p, depth: 5),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Radii.card),
        child: Container(
          color: p.hero,
          // The outline is drawn over the weave, so no thread crosses it.
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Radii.card),
            border: Border.all(color: p.ink, width: 1.5),
          ),
          child: Stack(
            children: [
              // The weave rises from the lower trailing corner, clear of the text.
              Positioned.fill(
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (rect) => const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0x00000000),
                      Color(0x33000000),
                      Color(0xFF000000),
                    ],
                    stops: [0.25, 0.55, 1],
                  ).createShader(rect),
                  child: JamdaniPattern(color: p.onHero, accent: p.accent),
                ),
              ),
              Padding(
                padding: padding,
                child: Theme(
                  data: theme.copyWith(
                    textTheme: text,
                    iconTheme: theme.iconTheme.copyWith(color: p.onHero),
                    // On indigo the primary action is marigold; secondary is a light outline.
                    filledButtonTheme: FilledButtonThemeData(
                      style: theme.filledButtonTheme.style!.copyWith(
                        backgroundColor: WidgetStatePropertyAll(p.accent),
                        foregroundColor: WidgetStatePropertyAll(p.onAccent),
                        iconColor: WidgetStatePropertyAll(p.onAccent),
                      ),
                    ),
                    outlinedButtonTheme: OutlinedButtonThemeData(
                      style: theme.outlinedButtonTheme.style!.copyWith(
                        backgroundColor: const WidgetStatePropertyAll(
                          Colors.transparent,
                        ),
                        foregroundColor: WidgetStatePropertyAll(p.onHero),
                        side: WidgetStatePropertyAll(
                          BorderSide(color: p.onHero, width: 1.5),
                        ),
                      ),
                    ),
                  ),
                  child: DefaultTextStyle.merge(
                    style: TextStyle(color: p.onHero),
                    child: child,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A woven tally: one diamond per item, marigold for each that counts. Decorative: the
/// same number is always stated in text beside it.
class DiamondTally extends StatelessWidget {
  const DiamondTally({
    super.key,
    required this.total,
    required this.filled,
    this.size = 18,
    this.stroke,
  });

  final int total;
  final int filled;
  final double size;

  /// Outline colour; defaults to the text colour around it.
  final Color? stroke;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final edge =
        stroke ?? DefaultTextStyle.of(context).style.color ?? p.textPrimary;
    return ExcludeSemantics(
      child: Wrap(
        spacing: size * 0.35,
        runSpacing: size * 0.35,
        children: [
          for (var i = 0; i < total; i++)
            Transform.rotate(
              angle: math.pi / 4,
              child: Container(
                width: size * 0.72,
                height: size * 0.72,
                margin: EdgeInsets.all(size * 0.14),
                decoration: BoxDecoration(
                  color: i < filled ? p.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(2),
                  border: Border.all(color: edge, width: 1.6),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
