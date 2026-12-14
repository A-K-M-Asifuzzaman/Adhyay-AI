// D: the maths and physics behind each visualization, checked without painting.
import 'dart:math' as math;

import 'package:adhyay/features/visual/visual_models.dart';
import 'package:flutter_test/flutter_test.dart';

Visualization? parse(String type, Map<String, dynamic> params) =>
    Visualization.parse({'type': type, 'params': params, 'alt_text': 'alt'});

void main() {
  group('payload validation', () {
    test('every contract type parses with valid params', () {
      expect(
        parse('number_line', {
          'min': -5,
          'max': 5,
          'marks': [-2, 3.5],
        }),
        isA<NumberLineModel>(),
      );
      expect(
        parse('fraction', {
          'fractions': [
            [3, 4],
            [7, 4],
          ],
        }),
        isA<FractionModel>(),
      );
      expect(
        parse('linear_equation', {'a': 2, 'b': 3, 'c': 7}),
        isA<LinearEquationModel>(),
      );
      expect(
        parse('coordinate_graph', {'m': 2, 'c': 1, 'x_min': -5, 'x_max': 5}),
        isA<CoordinateGraphModel>(),
      );
      expect(parse('pythagoras', {'a': 3, 'b': 4}), isA<PythagorasModel>());
      expect(
        parse('motion', {'u': 0, 'a': 2, 't_max': 10}),
        isA<MotionModel>(),
      );
      expect(
        parse('wave', {'amplitude': 1, 'frequency': 2, 'wavelength': 3}),
        isA<WaveModel>(),
      );
    });

    test('unknown types, extra keys and out-of-bound params are rejected', () {
      final bad = <Object?>[
        null,
        'number_line',
        {'type': 'script', 'params': <String, dynamic>{}},
        {
          'type': 'pythagoras',
          'params': {'a': 3, 'b': 4},
          'html': '<b>',
        },
        {
          'type': 'pythagoras',
          'params': {'a': 3, 'b': 4},
          'alt_text': 7,
        },
        {
          'type': 'pythagoras',
          'params': {'a': 3},
        },
        {
          'type': 'pythagoras',
          'params': {'a': 3, 'b': 4, 'c': 5},
        },
        {
          'type': 'pythagoras',
          'params': {'a': 0, 'b': 4},
        },
        {
          'type': 'pythagoras',
          'params': {'a': 101, 'b': 4},
        },
        {
          'type': 'pythagoras',
          'params': {'a': '3', 'b': 4},
        },
        {
          'type': 'pythagoras',
          'params': {'a': true, 'b': 4},
        },
        {
          'type': 'pythagoras',
          'params': {'a': double.nan, 'b': 4},
        },
        {
          'type': 'number_line',
          'params': {'min': 0, 'max': 201, 'marks': []},
        },
        {
          'type': 'number_line',
          'params': {'min': 5, 'max': 5, 'marks': []},
        },
        {
          'type': 'number_line',
          'params': {'min': 0.5, 'max': 5, 'marks': []},
        },
        {
          'type': 'number_line',
          'params': {
            'min': 0,
            'max': 5,
            'marks': [6],
          },
        },
        {
          'type': 'number_line',
          'params': {'min': 0, 'max': 20, 'marks': List.filled(11, 1)},
        },
        {
          'type': 'number_line',
          'params': {
            'min': 0,
            'max': 5,
            'marks': [],
            'interval': [3, 2],
          },
        },
        {
          'type': 'fraction',
          'params': {'fractions': []},
        },
        {
          'type': 'fraction',
          'params': {
            'fractions': [
              [1, 0],
            ],
          },
        },
        {
          'type': 'fraction',
          'params': {
            'fractions': [
              [1, 25],
            ],
          },
        },
        {
          'type': 'fraction',
          'params': {
            'fractions': [
              [13, 4],
            ],
          },
        },
        {
          'type': 'fraction',
          'params': {
            'fractions': [
              [1, 2],
              [1, 2],
              [1, 2],
              [1, 2],
            ],
          },
        },
        {
          'type': 'linear_equation',
          'params': {'a': 0, 'b': 3, 'c': 7},
        },
        {
          'type': 'linear_equation',
          'params': {'a': 2, 'b': 1001, 'c': 7},
        },
        {
          'type': 'coordinate_graph',
          'params': {'m': 1, 'c': 0, 'x_min': 5, 'x_max': 5},
        },
        {
          'type': 'coordinate_graph',
          'params': {'m': 1, 'c': 0, 'x_min': -51, 'x_max': 5},
        },
        {
          'type': 'motion',
          'params': {'u': 0, 'a': 2, 't_max': 0},
        },
        {
          'type': 'motion',
          'params': {'u': 0, 'a': 2, 't_max': 61},
        },
        {
          'type': 'wave',
          'params': {'amplitude': -1, 'frequency': 2, 'wavelength': 3},
        },
      ];
      for (final payload in bad) {
        expect(Visualization.parse(payload), isNull, reason: '$payload');
      }
    });

    test('integral doubles count as integers', () {
      expect(
        parse('number_line', {'min': 0.0, 'max': 10.0, 'marks': []}),
        isA<NumberLineModel>(),
      );
    });

    test('alt text is used only when it is a non-empty string', () {
      expect(Visualization.altText({'alt_text': ' A line '}), 'A line');
      expect(Visualization.altText({'alt_text': ''}), isNull);
      expect(Visualization.altText({'alt_text': 3}), isNull);
    });
  });

  test('number line marks sit at their proportional position', () {
    final line =
        parse('number_line', {
              'min': -10,
              'max': 10,
              'marks': [-10, 0, 5, 10],
              'interval': [-2, 3],
            })!
            as NumberLineModel;
    expect(line.marks.map(line.position), [0, 0.5, 0.75, 1]);
    expect(line.tickStep, 2);
    expect(line.ticks.first, -10);
    expect(line.ticks.last, 10);
    expect(line.segments, 5);
    final wide = NumberLineModel(min: -100, max: 100, marks: const []);
    expect(wide.ticks.length, lessThanOrEqualTo(13));
    expect(wide.ticks, contains(0));
  });

  test('fractions shade the right number of parts in each whole', () {
    expect(FractionModel.shadedPerWhole(3, 4), [3]);
    expect(FractionModel.shadedPerWhole(7, 4), [4, 3]);
    expect(FractionModel.shadedPerWhole(12, 4), [4, 4, 4]);
    expect(FractionModel.shadedPerWhole(0, 5), [0]);
    final f = FractionModel([(1, 2)]).withNumerator(0, 99);
    expect(f.fractions.single, (6, 2));
  });

  group('linear equation', () {
    test('2x + 3 = 7 balances to x = 2', () {
      final eq = LinearEquationModel(a: 2, b: 3, c: 7);
      expect(eq.steps.map((s) => s.equation), [
        '2x + 3 = 7',
        '2x + 3 − 3 = 7 − 3',
        '2x = 4',
        '2x ÷ 2 = 4 ÷ 2',
        'x = 2',
      ]);
      expect(eq.steps.map((s) => s.kind), [
        LinearStepKind.start,
        LinearStepKind.subtract,
        LinearStepKind.simplify,
        LinearStepKind.divide,
        LinearStepKind.solution,
      ]);
      expect(eq.segments, 4);
    });

    test('negative b is added back and the solution is exact', () {
      final eq = LinearEquationModel(a: 3, b: -5, c: 6);
      expect(eq.steps[1].kind, LinearStepKind.add);
      expect(eq.steps[1].operand, Rational(5));
      expect(eq.solution, Rational(11, 3));
      expect(eq.steps.last.equation, 'x = 11/3');
    });

    test('every solution satisfies a·x + b = c exactly', () {
      final rnd = math.Random(7);
      for (var i = 0; i < 200; i++) {
        final a = rnd.nextInt(2001) - 1000;
        if (a == 0) continue;
        final b = rnd.nextInt(2001) - 1000;
        final c = rnd.nextInt(2001) - 1000;
        final eq = LinearEquationModel(a: a, b: b, c: c);
        expect(eq.a * eq.solution + eq.b, Rational(c));
        expect(eq.steps.last.right, '${eq.solution}');
      }
    });

    test('decimal coefficients stay exact', () {
      final eq = LinearEquationModel(a: 0.5, b: 1.5, c: 4);
      expect(eq.solution, Rational(5));
      expect(eq.steps.first.equation, '(1/2)x + 3/2 = 4');
    });

    test('x = c needs no steps; −x divides by −1', () {
      expect(
        LinearEquationModel(a: 1, b: 0, c: 9).steps.single.equation,
        'x = 9',
      );
      final neg = LinearEquationModel(a: -1, b: 0, c: 4);
      expect(neg.steps[1].equation, '−x ÷ (−1) = 4 ÷ (−1)');
      expect(neg.solution, Rational(-4));
    });
  });

  test('coordinate graph points lie on y = mx + c', () {
    final g = CoordinateGraphModel(m: 2, c: -3, xMin: -4, xMax: 6);
    for (var p = 0.0; p <= 1.0; p += 0.1) {
      final x = g.xAt(p);
      expect(g.y(x), closeTo(2 * x - 3, 1e-12));
    }
    expect(g.xAt(0), -4);
    expect(g.xAt(1), 6);
    final (lo, hi) = g.yRange;
    expect(lo, lessThan(g.y(-4)));
    expect(hi, greaterThan(g.y(6)));
    expect(g.segments, 10);
    expect(g.equation, 'y = 2x − 3');
    expect(
      CoordinateGraphModel(m: 0, c: 4, xMin: 0, xMax: 1).yRange.$1,
      lessThan(4),
    );
  });

  group('pythagoras', () {
    test('c = √(a² + b²)', () {
      expect(PythagorasModel(a: 3, b: 4).c, 5);
      expect(PythagorasModel(a: 5, b: 12).c, 13);
      expect(PythagorasModel(a: 1, b: 1).c, closeTo(math.sqrt2, 1e-12));
    });

    test('the hypotenuse square has side c and right angles', () {
      final t = PythagorasModel(a: 3, b: 4);
      final q = t.squareC;
      double len(Pt p, Pt r) =>
          math.sqrt(math.pow(p.$1 - r.$1, 2) + math.pow(p.$2 - r.$2, 2));
      for (var i = 0; i < 4; i++) {
        expect(len(q[i], q[(i + 1) % 4]), closeTo(t.c, 1e-12));
        final (p, r, s) = (q[i], q[(i + 1) % 4], q[(i + 2) % 4]);
        final dot =
            (r.$1 - p.$1) * (s.$1 - r.$1) + (r.$2 - p.$2) * (s.$2 - r.$2);
        expect(dot, closeTo(0, 1e-9));
      }
      // Built outward: away from the right angle at the origin.
      expect(q[2].$1 + q[2].$2, greaterThan(0));
      expect(t.bounds, (-4, -3, 7, 7));
    });
  });

  test('motion follows s = ut + ½at² and v = u + at', () {
    final m = MotionModel(u: 4, a: -2, tMax: 6);
    for (final t in [0.0, 1.0, 2.5, 6.0]) {
      expect(m.s(t), closeTo(4 * t - t * t, 1e-12));
      expect(m.v(t), closeTo(4 - 2 * t, 1e-12));
    }
    expect(m.tAt(0.5), 3);
    // Turning point s(2) = 4 is inside the range; s(6) = −12 is the minimum.
    final (lo, hi) = m.sRange;
    expect(hi, greaterThan(4));
    expect(lo, lessThan(-12));
    final (vlo, vhi) = m.vRange;
    expect(vlo, lessThan(-8));
    expect(vhi, greaterThan(4));
  });

  test('wave speed is fλ and the wave repeats every period and wavelength', () {
    final w = WaveModel(amplitude: 2, frequency: 5, wavelength: 0.4);
    expect(w.speed, closeTo(2, 1e-12));
    expect(w.period, 0.2);
    for (final x in [0.0, 0.13, 0.7]) {
      expect(w.y(x, 0.05), closeTo(w.y(x, 0.05 + w.period), 1e-9));
      expect(w.y(x, 0.05), closeTo(w.y(x + w.wavelength, 0.05), 1e-9));
      // A crest moves v·t to the right.
      expect(w.y(x + w.speed * 0.03, 0.03), closeTo(w.y(x, 0), 1e-9));
    }
    expect(w.y(0.1, 0), closeTo(2, 1e-12)); // crest at λ/4
  });

  test('helpers: nice ticks and number format', () {
    expect(niceTicks(0, 10), [0, 2, 4, 6, 8, 10]);
    expect(niceTicks(-3.2, 7.9), [-2, 0, 2, 4, 6]);
    expect(niceTicks(4, 4), isNotEmpty);
    expect(formatNumber(-2.5), '−2.5');
    expect(formatNumber(3.0), '3');
    expect(formatNumber(-0.001), '0');
    expect(formatNumber(1 / 3), '0.33');
  });
}
