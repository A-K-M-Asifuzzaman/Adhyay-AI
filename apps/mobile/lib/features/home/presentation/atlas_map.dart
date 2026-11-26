import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme/palette.dart';

/// The Living Atlas hero: contour terrain, the book's river and one waypoint per section.
///
/// Static geometry is painted once into a raster-cacheable layer; only the small ripple
/// around the current waypoint animates, three times, then rests. Reduced motion shows the
/// resting map. The map is decorative overview: the chapter list beside it is the
/// accessible way to navigate, so callers give it a single summary label.
class AtlasMap extends StatefulWidget {
  const AtlasMap({
    super.key,
    required this.stops,
    required this.current,
    required this.semanticLabel,
    this.regionIndex = 3,
  });

  /// Localised waypoint numbers, in reading order.
  final List<String> stops;

  /// Index into [stops] of the section being read, or null before reading starts.
  final int? current;
  final String semanticLabel;

  /// Region tinted with the subject's hue (catalogue order; 3 is science).
  final int regionIndex;

  @override
  State<AtlasMap> createState() => _AtlasMapState();
}

class _AtlasMapState extends State<AtlasMap>
    with SingleTickerProviderStateMixin {
  // Created eagerly: a lazy controller first touched in dispose() would build a ticker
  // on a deactivated element.
  late final AnimationController _ripple;
  bool _played = false;

  @override
  void initState() {
    super.initState();
    _ripple = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _ripple.stop();
      _ripple.value = 0;
    } else if (!_played && widget.current != null) {
      _played = true;
      _ripple.repeat(count: 3);
    }
  }

  @override
  void dispose() {
    _ripple.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scaler = MediaQuery.textScalerOf(context);
    final number = Theme.of(
      context,
    ).textTheme.labelSmall!.copyWith(fontWeight: FontWeight.w700);
    return Semantics(
      label: widget.semanticLabel,
      image: true,
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, box) {
            final size = box.biggest;
            final geometry = _Geometry(size, widget.stops.length);
            return Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(
                  child: CustomPaint(
                    isComplex: true,
                    painter: _TerrainPainter(
                      palette: p,
                      geometry: geometry,
                      stops: widget.stops,
                      current: widget.current,
                      regionIndex: widget.regionIndex,
                      numberStyle: number,
                      scaler: scaler,
                    ),
                  ),
                ),
                if (widget.current != null)
                  CustomPaint(
                    painter: _RipplePainter(
                      progress: _ripple,
                      color: p.action,
                      center: geometry.stops[widget.current!],
                      radius: _TerrainPainter.nodeRadius(
                        scaler,
                        number,
                        current: true,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Positions derived from the size; computed once per layout and shared by both layers.
class _Geometry {
  _Geometry(this.size, int count) : river = _river(size) {
    final metric = river.computeMetrics().first;
    // Stops sit in the upper part: the continue panel overlaps the map's foot.
    stops = [
      for (var i = 0; i < count; i++)
        metric
            .getTangentForOffset(
              metric.length * (count == 1 ? 0.3 : 0.1 + 0.58 * i / (count - 1)),
            )!
            .position,
    ];
  }

  final Size size;
  final Path river;
  late final List<Offset> stops;

  static Path _river(Size s) => Path()
    ..moveTo(s.width * 0.92, -12)
    ..cubicTo(
      s.width,
      s.height * 0.4,
      s.width * 0.1,
      s.height * 0.3,
      s.width * 0.3,
      s.height * 0.62,
    )
    ..cubicTo(
      s.width * 0.42,
      s.height * 0.86,
      s.width * 0.78,
      s.height * 0.8,
      s.width * 0.66,
      s.height + 12,
    );

  @override
  bool operator ==(Object other) =>
      other is _Geometry &&
      other.size == size &&
      other.stops.length == stops.length;

  @override
  int get hashCode => Object.hash(size, stops.length);
}

/// Fractional centres and radii of the terrain regions.
const _regions = [
  (Offset(0.16, 0.22), 0.20),
  (Offset(0.62, 0.14), 0.17),
  (Offset(0.88, 0.46), 0.19),
  (Offset(0.44, 0.56), 0.30),
  (Offset(0.12, 0.84), 0.22),
  (Offset(0.84, 0.88), 0.18),
];

double _wobble(int seed, double t) =>
    math.sin(t * 1.7 + seed) * 0.5 + math.sin(t * 0.63 + seed * 2.1) * 0.5;

Path _contour(Offset c, double r, int seed) {
  final path = Path();
  for (var a = 0; a <= 64; a++) {
    final angle = a / 64 * 2 * math.pi;
    final rr = r * (1 + 0.11 * _wobble(seed, angle * 3));
    final pt = c + Offset(math.cos(angle) * rr * 1.25, math.sin(angle) * rr);
    a == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
  }
  return path..close();
}

class _TerrainPainter extends CustomPainter {
  _TerrainPainter({
    required this.palette,
    required this.geometry,
    required this.stops,
    required this.current,
    required this.regionIndex,
    required this.numberStyle,
    required this.scaler,
  });

  final AdhyayPalette palette;
  final _Geometry geometry;
  final List<String> stops;
  final int? current;
  final int regionIndex;
  final TextStyle numberStyle;
  final TextScaler scaler;

  /// Waypoints grow with the text size so their numbers always fit.
  static double nodeRadius(
    TextScaler scaler,
    TextStyle style, {
    required bool current,
  }) => math.max(
    current ? 15.0 : 12.0,
    scaler.scale(style.fontSize ?? 12) * 0.95 + 4,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final p = palette;
    final short = math.sqrt(size.width * size.height) * 0.9;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = p.border;
    for (var i = 0; i < _regions.length; i++) {
      final (f, r) = _regions[i];
      final c = Offset(f.dx * size.width, f.dy * size.height);
      // Only the subject this book belongs to is tinted; other terrain stays unnamed.
      if (i == regionIndex) {
        canvas.drawPath(
          _contour(c, r * short, i * 7 + 3),
          Paint()..color = p.regions[i].withValues(alpha: 0.12),
        );
      }
      for (var k = 1; k <= 3; k++) {
        canvas.drawPath(_contour(c, r * short * k / 3.4, i * 7 + 3 + k), line);
      }
    }
    // The river is a woven thread: a marigold band stitched through with ink.
    canvas.drawPath(
      geometry.river,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14
        ..strokeCap = StrokeCap.round
        ..color = p.accent.withValues(alpha: 0.38),
    );
    final stitch = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..color = p.textPrimary.withValues(alpha: 0.8);
    for (final metric in geometry.river.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 14) {
        canvas.drawPath(
          metric.extractPath(d, math.min(d + 8, metric.length)),
          stitch,
        );
      }
    }
    for (var i = 0; i < stops.length; i++) {
      final isCurrent = i == current;
      final r = nodeRadius(scaler, numberStyle, current: isCurrent);
      final c = geometry.stops[i];
      // Each stop is a woven diamond knot; the current one is marigold.
      final k = r * 1.32;
      final knot = Path()
        ..moveTo(c.dx, c.dy - k)
        ..lineTo(c.dx + k, c.dy)
        ..lineTo(c.dx, c.dy + k)
        ..lineTo(c.dx - k, c.dy)
        ..close();
      canvas.drawPath(knot, Paint()..color = isCurrent ? p.accent : p.surface);
      canvas.drawPath(
        knot,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeJoin = StrokeJoin.round
          ..color = p.textPrimary,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: stops[i],
          style: numberStyle.copyWith(
            color: isCurrent ? p.onAccent : p.textPrimary,
          ),
        ),
        textScaler: scaler,
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
      tp.dispose();
    }
  }

  @override
  bool shouldRepaint(_TerrainPainter old) =>
      old.palette != palette ||
      old.geometry != geometry ||
      old.current != current ||
      old.regionIndex != regionIndex ||
      old.numberStyle != numberStyle ||
      old.scaler != scaler ||
      !_sameStops(old.stops, stops);

  static bool _sameStops(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

class _RipplePainter extends CustomPainter {
  _RipplePainter({
    required this.progress,
    required this.color,
    required this.center,
    required this.radius,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color color;
  final Offset center;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    if (t == 0) return;
    canvas.drawCircle(
      center,
      radius + 14 * t,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = color.withValues(alpha: 0.55 * (1 - t)),
    );
  }

  @override
  bool shouldRepaint(_RipplePainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.center != center ||
      old.radius != radius;
}
