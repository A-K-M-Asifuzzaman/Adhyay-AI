// Phase E-02: the Figma design tokens are read from the running theme (Aurora Forest), not
// typed by hand. This test fails if docs/design/figma/tokens/aurora-forest.tokens.json drifts
// from the code; regenerate with:
//   ADHYAY_WRITE_TOKENS=1 flutter test test/design/figma_tokens_export_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:adhyay/app/theme/palette.dart';
import 'package:adhyay/app/theme/theme.dart';
import 'package:adhyay/design/aurora/aurora_concepts.dart';
import 'package:adhyay/design/aurora/aurora_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// DTCG colour: #RRGGBB, or #RRGGBBAA when not opaque.
String hex(Color c) {
  final argb = c.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase();
  final rgb = argb.substring(2), alpha = argb.substring(0, 2);
  return alpha == 'FF' ? '#$rgb' : '#$rgb$alpha';
}

Map<String, Object> color(Color c) => {r'$type': 'color', r'$value': hex(c)};

Map<String, Object> dim(num v) => {r'$type': 'dimension', r'$value': '${v}px'};

Map<String, Object> palette(AdhyayPalette p) => {
  'canvas': color(p.canvas),
  'surface': color(p.surface),
  'surfaceMuted': color(p.surfaceMuted),
  'border': color(p.border),
  'outlineStrong': color(p.outlineStrong),
  'textPrimary': color(p.textPrimary),
  'textSecondary': color(p.textSecondary),
  'action': color(p.action),
  'onAction': color(p.onAction),
  'actionSoft': color(p.actionSoft),
  'actionInk': color(p.actionInk),
  'science': color(p.science),
  'signal': color(p.signal),
  'onSignal': color(p.onSignal),
  'highlight': color(p.highlight),
  'danger': color(p.danger),
  'success': color(p.success),
  'ink': color(p.ink),
  'accent': color(p.accent),
  'onAccent': color(p.onAccent),
  'hero': color(p.hero),
  'onHero': color(p.onHero),
  for (var i = 0; i < p.regions.length; i++)
    'region${i + 1}': color(p.regions[i]),
};

Map<String, Object> aurora(AuroraTokens t) => {
  'ink': color(t.ink),
  'inkMuted': color(t.inkMuted),
  'inkFaint': color(t.inkFaint),
  'accent': color(t.accent),
  'onAccent': color(t.onAccent),
  'accentSoft': color(t.accentSoft),
  'highlight': color(t.highlight),
  'success': color(t.success),
  'warning': color(t.warning),
  'danger': color(t.danger),
  'info': color(t.info),
  'canvas': color(t.canvas),
  'glassFill': color(t.glassFill),
  'glassFillStrong': color(t.glassFillStrong),
  'glassSolid': color(t.glassSolid),
  'rim': color(t.rim),
  'hairline': color(t.hairline),
  'scrim': color(t.scrim),
  'focusRing': color(t.focusRing),
};

Map<String, Object> text(TextStyle s) => {
  r'$type': 'typography',
  r'$value': {
    'fontFamily': s.fontFamily ?? 'Inter',
    'fontSize': '${s.fontSize}px',
    'lineHeight': s.height ?? 1.0,
    'fontWeight': s.fontWeight?.value ?? 400,
  },
};

Map<String, Object> tokens() {
  final day = auroraTokens(AuroraConcept.forest, Brightness.light);
  final night = auroraTokens(AuroraConcept.forest, Brightness.dark);
  final theme = buildTheme(Brightness.light).textTheme;
  return {
    r'$description':
        'Aurora Forest, exported from the running Flutter theme by '
        'test/design/figma_tokens_export_test.dart. Do not edit by hand.',
    'palette': {
      'day': palette(AdhyayPalette.light),
      'night': palette(AdhyayPalette.dark),
    },
    'aurora': {'day': aurora(day), 'night': aurora(night)},
    'space': {
      'xs': dim(Space.xs),
      'sm': dim(Space.sm),
      'md': dim(Space.md),
      'lg': dim(Space.lg),
      'xl': dim(Space.xl),
      'xxl': dim(Space.xxl),
      'gutter': dim(Space.gutter),
      'maxContentWidth': dim(Space.maxContentWidth),
    },
    'radius': {
      'card': dim(Radii.card),
      'control': dim(Radii.control),
      'auroraSm': dim(day.radiusSm),
      'auroraMd': dim(day.radiusMd),
      'auroraLg': dim(day.radiusLg),
      'auroraXl': dim(day.radiusXl),
    },
    'size': {
      'minTouch': dim(AuroraTokens.minTouch),
      'iconSm': dim(AuroraTokens.iconSm),
      'iconMd': dim(AuroraTokens.iconMd),
      'iconLg': dim(AuroraTokens.iconLg),
    },
    'breakpoint': {'wide': dim(Breakpoints.wide)},
    'motion': {
      'fast': '${day.motionFast.inMilliseconds}ms',
      'base': '${day.motionBase.inMilliseconds}ms',
      'slow': '${day.motionSlow.inMilliseconds}ms',
      'reducedMotion': '0ms (OS setting or in-app "Reduce motion")',
    },
    'typography': {
      'displayLarge': text(theme.displayLarge!),
      'headlineMedium': text(theme.headlineMedium!),
      'titleLarge': text(theme.titleLarge!),
      'titleMedium': text(theme.titleMedium!),
      'bodyLarge': text(theme.bodyLarge!),
      'bodyMedium': text(theme.bodyMedium!),
      'bodySmall': text(theme.bodySmall!),
      'labelLarge': text(theme.labelLarge!),
      'labelMedium': text(theme.labelMedium!),
    },
  };
}

void main() {
  test('Figma tokens match the running Aurora Forest theme', () {
    final file = File(
      '../../docs/design/figma/tokens/aurora-forest.tokens.json',
    );
    final json = '${const JsonEncoder.withIndent('  ').convert(tokens())}\n';
    if (Platform.environment['ADHYAY_WRITE_TOKENS'] == '1') {
      file.writeAsStringSync(json);
    }
    expect(file.readAsStringSync(), json, reason: 'regenerate the tokens');
  });
}
