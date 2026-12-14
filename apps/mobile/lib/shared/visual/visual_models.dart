// Visualization payloads (contract §4.3) and the maths/physics behind each one.
// Pure Dart: no Flutter imports, so every value here is unit-tested without painting.
// The server's services/api/visualization.py applies the same bounds; keep them in step.
import 'dart:math' as math;

/// An exact fraction, used so the equation steps reach the exact solution.
class Rational {
  factory Rational(int n, [int d = 1]) {
    if (d == 0) throw ArgumentError('zero denominator');
    if (d < 0) (n, d) = (-n, -d);
    final g = _gcd(n.abs(), d);
    return Rational._(n ~/ g, d ~/ g);
  }

  const Rational._(this.n, this.d);

  /// Decimals are read to six places, enough for any school coefficient.
  factory Rational.fromNum(num v) =>
      v is int ? Rational(v) : Rational((v * 1000000).round(), 1000000);

  final int n;
  final int d;

  static int _gcd(int a, int b) => b == 0 ? (a == 0 ? 1 : a) : _gcd(b, a % b);

  Rational operator +(Rational o) => Rational(n * o.d + o.n * d, d * o.d);
  Rational operator -(Rational o) => Rational(n * o.d - o.n * d, d * o.d);
  Rational operator *(Rational o) => Rational(n * o.n, d * o.d);
  Rational operator /(Rational o) => Rational(n * o.d, d * o.n);
  Rational operator -() => Rational(-n, d);

  bool get isZero => n == 0;
  bool get isNegative => n < 0;
  Rational abs() => Rational(n.abs(), d);
  double get value => n / d;

  @override
  bool operator ==(Object other) =>
      other is Rational && other.n == n && other.d == d;

  @override
  int get hashCode => Object.hash(n, d);

  @override
  String toString() {
    final sign = n < 0 ? '−' : '';
    return d == 1 ? '$sign${n.abs()}' : '$sign${n.abs()}/$d';
  }
}

/// Up to [decimals] places, trailing zeros dropped, a true minus sign.
String formatNumber(num v, {int decimals = 2}) {
  if (!v.isFinite) return '—';
  var s = v.toStringAsFixed(decimals);
  if (s.contains('.')) s = s.replaceFirst(RegExp(r'\.?0+$'), '');
  if (s == '-0') s = '0';
  return s.startsWith('-') ? '−${s.substring(1)}' : s;
}

/// Clean axis ticks (1, 2 or 5 × 10ⁿ) covering [min, max].
List<double> niceTicks(double min, double max, {int count = 5}) {
  if (min == max) {
    final pad = min.abs() == 0 ? 1.0 : min.abs() * 0.5;
    min -= pad;
    max += pad;
  }
  final raw = (max - min) / math.max(1, count);
  final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  final norm = raw / mag;
  final step =
      (norm >= 7.5
          ? 10
          : norm >= 3.5
          ? 5
          : norm >= 1.5
          ? 2
          : 1) *
      mag;
  final start = (min / step).ceil();
  final end = (max / step).floor();
  return [
    for (var k = start; k <= end; k++)
      double.parse((k * step).toStringAsFixed(10)),
  ];
}

/// Maps [v] in [lo, hi] to 0..1.
double unit(double v, double lo, double hi) =>
    hi == lo ? 0.5 : (v - lo) / (hi - lo);

// ---------------------------------------------------------------------------
// Payload validation
// ---------------------------------------------------------------------------

const maxAltText = 500;

/// A validated visualization. [parse] returns null for anything the contract
/// does not allow, and the view then shows only the alt text (or nothing).
sealed class Visualization {
  const Visualization();

  /// Animation segments: step forward/back moves by one.
  int get segments;

  static Visualization? parse(Object? payload) {
    if (payload is! Map) return null;
    if (!_onlyKeys(payload, const {'type', 'params', 'alt_text'})) return null;
    final alt = payload['alt_text'];
    if (alt != null && (alt is! String || alt.length > maxAltText)) return null;
    final p = payload['params'];
    if (p is! Map) return null;
    try {
      return switch (payload['type']) {
        'number_line' => NumberLineModel._parse(p),
        'fraction' => FractionModel._parse(p),
        'linear_equation' => LinearEquationModel._parse(p),
        'coordinate_graph' => CoordinateGraphModel._parse(p),
        'pythagoras' => PythagorasModel._parse(p),
        'motion' => MotionModel._parse(p),
        'wave' => WaveModel._parse(p),
        _ => null,
      };
    } on FormatException {
      return null;
    }
  }

  /// The alt text of a payload, when it is a usable string.
  static String? altText(Object? payload) {
    if (payload is! Map) return null;
    final alt = payload['alt_text'];
    if (alt is! String || alt.trim().isEmpty) return null;
    return alt.length > maxAltText ? alt.substring(0, maxAltText) : alt.trim();
  }
}

bool _onlyKeys(Map m, Set<String> allowed) => m.keys.every(allowed.contains);

void _keys(Map p, Set<String> required, [Set<String> optional = const {}]) {
  if (!required.every(p.containsKey) ||
      !_onlyKeys(p, {...required, ...optional})) {
    throw const FormatException('keys');
  }
}

/// A finite number within [lo, hi] (bool is not a number in Dart JSON).
double _num(Object? v, double lo, double hi) {
  if (v is! num || !v.isFinite || v < lo || v > hi) {
    throw const FormatException('number');
  }
  return v.toDouble();
}

num _exact(Object? v, double lo, double hi) {
  _num(v, lo, hi);
  return v as num;
}

/// An integer within [lo, hi]; integral doubles such as 3.0 are accepted.
int _int(Object? v, int lo, int hi) {
  final d = _num(v, lo.toDouble(), hi.toDouble());
  if (d != d.roundToDouble()) throw const FormatException('integer');
  return d.round();
}

double _positive(Object? v, double hi) {
  final d = _num(v, 0, hi);
  if (d <= 0) throw const FormatException('positive');
  return d;
}

// ---------------------------------------------------------------------------
// number_line {min:int, max:int, marks:[number ≤10], interval?:[lo,hi]}
// ---------------------------------------------------------------------------

class NumberLineModel extends Visualization {
  NumberLineModel({
    required this.min,
    required this.max,
    required this.marks,
    this.interval,
  });

  factory NumberLineModel._parse(Map p) {
    _keys(p, const {'min', 'max', 'marks'}, const {'interval'});
    final min = _int(p['min'], -1000, 1000);
    final max = _int(p['max'], -1000, 1000);
    if (max - min <= 0 || max - min > 200) throw const FormatException('span');
    final marks = p['marks'];
    if (marks is! List || marks.length > 10) {
      throw const FormatException('marks');
    }
    final iv = p['interval'];
    (double, double)? interval;
    if (iv != null) {
      if (iv is! List || iv.length != 2) throw const FormatException('iv');
      final lo = _num(iv[0], min.toDouble(), max.toDouble());
      final hi = _num(iv[1], min.toDouble(), max.toDouble());
      if (lo >= hi) throw const FormatException('iv');
      interval = (lo, hi);
    }
    return NumberLineModel(
      min: min,
      max: max,
      marks: [for (final m in marks) _num(m, min.toDouble(), max.toDouble())],
      interval: interval,
    );
  }

  final int min;
  final int max;
  final List<double> marks;
  final (double, double)? interval;

  /// Position of [v] along the line, 0 at [min] and 1 at [max].
  double position(double v) => unit(v, min.toDouble(), max.toDouble());

  /// Integer tick spacing giving at most about 12 labelled ticks.
  int get tickStep {
    final span = max - min;
    for (final s in const [1, 2, 5, 10, 20, 25, 50]) {
      if (span / s <= 12) return s;
    }
    return 50;
  }

  List<int> get ticks => [
    for (var v = (min / tickStep).ceil() * tickStep; v <= max; v += tickStep) v,
  ];

  /// Marks are revealed one per segment, then the interval.
  @override
  int get segments => math.max(1, marks.length + (interval == null ? 0 : 1));
}

// ---------------------------------------------------------------------------
// fraction {fractions:[[n,d], ≤3]}
// ---------------------------------------------------------------------------

class FractionModel extends Visualization {
  FractionModel(this.fractions);

  factory FractionModel._parse(Map p) {
    _keys(p, const {'fractions'});
    final list = p['fractions'];
    if (list is! List || list.isEmpty || list.length > 3) {
      throw const FormatException('fractions');
    }
    return FractionModel([
      for (final f in list)
        if (f is List && f.length == 2)
          _fraction(f[0], f[1])
        else
          throw const FormatException('fraction'),
    ]);
  }

  static (int, int) _fraction(Object? n, Object? d) {
    final den = _int(d, 1, 24);
    return (_int(n, 0, 3 * den), den);
  }

  final List<(int, int)> fractions;

  static const maxDenominator = 24;

  /// Shaded parts in each whole drawn for n/d: 7/4 is one full whole then 3 of 4.
  static List<int> shadedPerWhole(int n, int d) {
    final wholes = math.max(1, (n / d).ceil());
    return [for (var i = 0; i < wholes; i++) math.min(d, n - i * d)];
  }

  static double value(int n, int d) => n / d;

  @override
  int get segments => fractions.length;

  FractionModel withNumerator(int index, int n) => FractionModel([
    for (var i = 0; i < fractions.length; i++)
      i == index
          ? (n.clamp(0, 3 * fractions[i].$2), fractions[i].$2)
          : fractions[i],
  ]);
}

// ---------------------------------------------------------------------------
// linear_equation {a, b, c}: a·x + b = c, a ≠ 0, |values| ≤ 1000
// ---------------------------------------------------------------------------

enum LinearStepKind { start, subtract, add, simplify, divide, solution }

class LinearStep {
  const LinearStep(this.kind, this.left, this.right, [this.operand]);

  final LinearStepKind kind;
  final String left;
  final String right;

  /// The number subtracted, added or divided by, for the explanation.
  final Rational? operand;

  String get equation => '$left = $right';
}

class LinearEquationModel extends Visualization {
  LinearEquationModel({required num a, required num b, required num c})
    : a = Rational.fromNum(a),
      b = Rational.fromNum(b),
      c = Rational.fromNum(c);

  factory LinearEquationModel._parse(Map p) {
    _keys(p, const {'a', 'b', 'c'});
    final a = _exact(p['a'], -1000, 1000);
    if (a == 0) throw const FormatException('a');
    return LinearEquationModel(
      a: a,
      b: _exact(p['b'], -1000, 1000),
      c: _exact(p['c'], -1000, 1000),
    );
  }

  final Rational a;
  final Rational b;
  final Rational c;

  Rational get solution => (c - b) / a;

  static String _coef(Rational k) {
    if (k == Rational(1)) return 'x';
    if (k == Rational(-1)) return '−x';
    return k.d == 1 ? '${k}x' : '($k)x';
  }

  static String _plus(Rational k) => k.isNegative ? ' − ${k.abs()}' : ' + $k';

  /// The balancing steps from a·x + b = c to x = (c − b) / a.
  late final List<LinearStep> steps = () {
    final ax = _coef(a);
    final out = <LinearStep>[
      LinearStep(LinearStepKind.start, b.isZero ? ax : '$ax${_plus(b)}', '$c'),
    ];
    final rest = c - b;
    if (!b.isZero) {
      // Take b away from both sides (adding |b| when b is negative).
      final kind = b.isNegative ? LinearStepKind.add : LinearStepKind.subtract;
      out
        ..add(
          LinearStep(
            kind,
            '$ax${_plus(b)}${_plus(-b)}',
            '$c${_plus(-b)}',
            b.abs(),
          ),
        )
        ..add(LinearStep(LinearStepKind.simplify, ax, '$rest'));
    }
    if (a != Rational(1)) {
      final by = a.isNegative || a.d != 1 ? '($a)' : '$a';
      out
        ..add(LinearStep(LinearStepKind.divide, '$ax ÷ $by', '$rest ÷ $by', a))
        ..add(LinearStep(LinearStepKind.solution, 'x', '$solution'));
    }
    return out;
  }();

  @override
  int get segments => math.max(1, steps.length - 1);
}

// ---------------------------------------------------------------------------
// coordinate_graph {m, c, x_min, x_max}: y = m·x + c, −50 ≤ x_min < x_max ≤ 50
// ---------------------------------------------------------------------------

class CoordinateGraphModel extends Visualization {
  CoordinateGraphModel({
    required this.m,
    required this.c,
    required this.xMin,
    required this.xMax,
  });

  factory CoordinateGraphModel._parse(Map p) {
    _keys(p, const {'m', 'c', 'x_min', 'x_max'});
    final xMin = _num(p['x_min'], -50, 50);
    final xMax = _num(p['x_max'], -50, 50);
    if (xMin >= xMax) throw const FormatException('x range');
    return CoordinateGraphModel(
      m: _num(p['m'], -1000, 1000),
      c: _num(p['c'], -1000, 1000),
      xMin: xMin,
      xMax: xMax,
    );
  }

  final double m;
  final double c;
  final double xMin;
  final double xMax;

  double y(double x) => m * x + c;

  /// x at animation progress [p] (0..1).
  double xAt(double p) => xMin + p.clamp(0.0, 1.0) * (xMax - xMin);

  /// The visible y range: the line's own range, padded, never empty.
  (double, double) get yRange {
    var lo = math.min(y(xMin), y(xMax));
    var hi = math.max(y(xMin), y(xMax));
    if (hi - lo < 1e-9) {
      lo -= 1;
      hi += 1;
    }
    final pad = (hi - lo) * 0.08;
    return (lo - pad, hi + pad);
  }

  /// One unit per step when the domain is a whole number of units (≤ 100).
  @override
  int get segments {
    final span = xMax - xMin;
    return span == span.roundToDouble() && span <= 100 ? span.round() : 20;
  }

  String get equation {
    final mx = m == 0
        ? ''
        : m == 1
        ? 'x'
        : m == -1
        ? '−x'
        : '${formatNumber(m)}x';
    if (mx.isEmpty) return 'y = ${formatNumber(c)}';
    if (c == 0) return 'y = $mx';
    return 'y = $mx ${c < 0 ? '−' : '+'} ${formatNumber(c.abs())}';
  }
}

// ---------------------------------------------------------------------------
// pythagoras {a, b}: legs, 0 < a, b ≤ 100
// ---------------------------------------------------------------------------

typedef Pt = (double, double);

class PythagorasModel extends Visualization {
  PythagorasModel({required this.a, required this.b});

  factory PythagorasModel._parse(Map p) {
    _keys(p, const {'a', 'b'});
    return PythagorasModel(
      a: _positive(p['a'], 100),
      b: _positive(p['b'], 100),
    );
  }

  static const maxLeg = 100.0;

  final double a;
  final double b;

  double get c => math.sqrt(a * a + b * b);

  // Right angle at the origin, leg a along x, leg b along y (y up).
  Pt get right => (0, 0);
  Pt get endA => (a, 0);
  Pt get endB => (0, b);

  List<Pt> get squareA => [(0, 0), (a, 0), (a, -a), (0, -a)];
  List<Pt> get squareB => [(0, 0), (0, b), (-b, b), (-b, 0)];

  /// Square on the hypotenuse, built outward (away from the right angle).
  List<Pt> get squareC => [(a, 0), (0, b), (b, b + a), (a + b, a)];

  /// Bounding box of the whole figure: (left, bottom, right, top).
  (double, double, double, double) get bounds => (-b, -a, a + b, a + b);

  /// Triangle, then the squares on a, b and c, then the sum.
  @override
  int get segments => 4;
}

// ---------------------------------------------------------------------------
// motion {u, a, t_max}: s = u·t + ½·a·t², v = u + a·t, 0 < t_max ≤ 60
// ---------------------------------------------------------------------------

class MotionModel extends Visualization {
  MotionModel({required this.u, required this.a, required this.tMax});

  factory MotionModel._parse(Map p) {
    _keys(p, const {'u', 'a', 't_max'});
    return MotionModel(
      u: _num(p['u'], -1000, 1000),
      a: _num(p['a'], -100, 100),
      tMax: _positive(p['t_max'], 60),
    );
  }

  final double u;
  final double a;
  final double tMax;

  double s(double t) => u * t + 0.5 * a * t * t;
  double v(double t) => u + a * t;
  double tAt(double p) => p.clamp(0.0, 1.0) * tMax;

  /// Exact extremes of s on [0, t_max] (including the turning point), with 0.
  (double, double) get sRange {
    final values = [0.0, s(tMax)];
    if (a != 0) {
      final turn = -u / a;
      if (turn > 0 && turn < tMax) values.add(s(turn));
    }
    return _padded(values);
  }

  (double, double) get vRange => _padded([0.0, v(0), v(tMax)]);

  static (double, double) _padded(List<double> values) {
    var lo = values.reduce(math.min);
    var hi = values.reduce(math.max);
    if (hi - lo < 1e-9) hi = lo + 1;
    final pad = (hi - lo) * 0.08;
    return (lo - pad, hi + pad);
  }

  @override
  int get segments => 10;
}

// ---------------------------------------------------------------------------
// wave {amplitude, frequency, wavelength}: v = f·λ
// ---------------------------------------------------------------------------

class WaveModel extends Visualization {
  WaveModel({
    required this.amplitude,
    required this.frequency,
    required this.wavelength,
  });

  factory WaveModel._parse(Map p) {
    _keys(p, const {'amplitude', 'frequency', 'wavelength'});
    return WaveModel(
      amplitude: _positive(p['amplitude'], maxAmplitude),
      frequency: _positive(p['frequency'], maxFrequency),
      wavelength: _positive(p['wavelength'], maxWavelength),
    );
  }

  static const maxAmplitude = 100.0;
  static const maxFrequency = 1000.0;
  static const maxWavelength = 1000.0;

  final double amplitude;
  final double frequency;
  final double wavelength;

  double get speed => frequency * wavelength;
  double get period => 1 / frequency;

  /// Displacement at position [x] and time [t] of a wave travelling in +x.
  double y(double x, double t) =>
      amplitude * math.sin(2 * math.pi * (x / wavelength - frequency * t));

  /// Quarter-period steps over four periods.
  @override
  int get segments => 16;
}
