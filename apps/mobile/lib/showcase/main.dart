import 'package:flutter/material.dart';

import 'showcase_app.dart';

/// Adhyay Aurora design showcase (UI-01): developer-only, never the production entry point.
///
///     flutter run -t lib/showcase/main.dart
///     flutter run -t lib/showcase/main.dart --dart-define=AURORA_TOUR=true
void main() {
  runApp(const AuroraShowcaseApp(tour: bool.fromEnvironment('AURORA_TOUR')));
}
