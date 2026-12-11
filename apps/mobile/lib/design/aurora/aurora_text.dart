import 'package:flutter/widgets.dart';

/// Keeps each mathematical expression on one line: the spaces either side of an operator
/// become no-break spaces, so `x² + ২x − ৮ = ০` never wraps between `x²` and `+`. Spacing
/// between separate expressions is untouched, so a long line still wraps between them.
/// Only existing spaces are changed; the text and its characters stay as written.
String auroraKeepMath(String text) =>
    text.replaceAllMapped(_operator, (m) => '${m[1]} ${m[2]} ');

final _operator = RegExp(r'(\S) +([=+\-−×÷≈<>≤≥±→]) +(?=\S)');

/// Keep a short expression together when it fits. At large text sizes give that
/// space back to the normal word-wrapping algorithm rather than clipping a formula.
class AuroraMathText extends StatelessWidget {
  const AuroraMathText(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final painter = TextPainter(
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      );
      final wrapped = auroraKeepMath(text).replaceAllMapped(
        RegExp(r'[^ \t\r\n]+'),
        (match) {
          final expression = match[0]!;
          if (!expression.contains('\u00a0')) return expression;
          painter.text = TextSpan(text: expression, style: style);
          painter.layout();
          return painter.width <= constraints.maxWidth
              ? expression
              : expression.replaceAll('\u00a0', ' ');
        },
      );
      painter.dispose();
      return Text(wrapped, style: style, semanticsLabel: text);
    },
  );
}
