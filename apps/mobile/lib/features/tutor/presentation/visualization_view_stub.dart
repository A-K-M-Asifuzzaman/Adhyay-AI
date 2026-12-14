import 'package:flutter/material.dart';

import '../../../design/aurora/aurora_v3_tokens.dart';

/// Stand-in for workstream D's `VisualizationView` (`features/visual/`). It shows only the
/// payload's `alt_text`; once D merges, the import in `answer_extras_view.dart` is pointed at
/// D's widget and this file is deleted.
class VisualizationView extends StatelessWidget {
  const VisualizationView({super.key, required this.payload});

  final Map<String, dynamic> payload;

  @override
  Widget build(BuildContext context) {
    final alt = payload['alt_text'];
    if (alt is! String || alt.isEmpty) return const SizedBox.shrink();
    final v3 = AuroraV3Theme.of(context);
    return Text(
      alt,
      style: v3.typography.body.copyWith(color: v3.textSecondary),
    );
  }
}
