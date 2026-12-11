import 'package:flutter/material.dart';

import '../../design/aurora/aurora_concepts.dart';
import '../../design/aurora/aurora_tokens.dart';

/// Adhyay colour tokens. Widgets read these through `context.palette`, never raw hex.
///
/// Identity: **Aurora Forest** (chosen in UI-01): emerald depths, mint light and a warm
/// academic gold. These are the Forest design tokens (`lib/design/aurora`) expressed for
/// opaque surfaces, so every screen shares one design language with the glass shell.
/// Contrast of every text and boundary pair is enforced by `test/theme/contrast_test.dart`.
@immutable
class AdhyayPalette extends ThemeExtension<AdhyayPalette> {
  const AdhyayPalette({
    required this.canvas,
    required this.surface,
    required this.surfaceMuted,
    required this.border,
    required this.outlineStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.action,
    required this.onAction,
    required this.actionSoft,
    required this.actionInk,
    required this.science,
    required this.signal,
    required this.onSignal,
    required this.highlight,
    required this.danger,
    required this.success,
    required this.ink,
    required this.accent,
    required this.onAccent,
    required this.hero,
    required this.onHero,
    required this.regions,
  });

  final Color canvas;
  final Color surface;

  /// Quiet fill for grouped rows and inactive chips.
  final Color surfaceMuted;

  /// Decorative dividers and quiet card edges (not relied on to convey state).
  final Color border;

  /// Input outlines and other component boundaries that must reach 3:1.
  final Color outlineStrong;
  final Color textPrimary;
  final Color textSecondary;

  /// Primary action fill.
  final Color action;
  final Color onAction;

  /// Tinted backdrop behind action-coloured icons and selected states.
  final Color actionSoft;

  /// Action hue adjusted for text on canvas, surface and surfaceMuted.
  final Color actionInk;

  /// Charts and illustrations only. Never body text on light surfaces.
  final Color science;

  /// Source reference marks (terracotta). Text on it uses [onSignal].
  final Color signal;
  final Color onSignal;

  /// Background behind a cited passage (marigold wash); body text stays [textPrimary].
  final Color highlight;
  final Color danger;
  final Color success;

  /// The woven outline and hard shadow of signature surfaces.
  final Color ink;

  /// Marigold thread: badges, progress marks and motif accents. Text on it: [onAccent].
  final Color accent;
  final Color onAccent;

  /// Deep indigo ground of hero panels in both themes, with its text colour.
  final Color hero;
  final Color onHero;

  /// Subject region hues for illustration, in catalogue order. Fills only.
  final List<Color> regions;

  static final light = fromForest(
    auroraTokens(AuroraConcept.forest, Brightness.light),
  );
  static final dark = fromForest(
    auroraTokens(AuroraConcept.forest, Brightness.dark),
  );

  /// Opaque reading and form colours share the shell's ink and accent tokens.
  static AdhyayPalette fromForest(AuroraTokens t) => !t.dark
      ? AdhyayPalette(
          canvas: t.canvas,
          surface: t.glassSolid.withValues(alpha: 1),
          surfaceMuted: Color(0xFFDDEAE2),
          border: Color(0xFFC2D5CA),
          outlineStrong: Color(0xFF5B7869),
          textPrimary: t.ink,
          textSecondary: t.inkMuted,
          action: t.accent,
          onAction: t.onAccent,
          actionSoft: Color(0xFFCFE8DB),
          actionInk: t.accent,
          science: t.chart[2],
          signal: Color(0xFF8A4B00),
          onSignal: Color(0xFFFFFFFF),
          highlight: Color(0xFFF5E2B0),
          danger: t.danger,
          success: t.success,
          ink: t.ink,
          accent: Color(0xFFE2B45C),
          onAccent: Color(0xFF1E1600),
          hero: Color(0xFF0B3A2C),
          onHero: Color(0xFFF3F8F4),
          regions: t.chart,
        )
      : AdhyayPalette(
          canvas: t.canvas,
          surface: Color(0xFF0D2219),
          surfaceMuted: Color(0xFF132E24),
          border: Color(0xFF24473A),
          outlineStrong: Color(0xFF7FA594),
          textPrimary: t.ink,
          textSecondary: t.inkMuted,
          action: t.accent,
          onAction: t.onAccent,
          actionSoft: Color(0xFF1D4A3B),
          actionInk: Color(0xFF9AEBCB),
          science: t.chart[2],
          signal: t.highlight,
          onSignal: Color(0xFF241800),
          highlight: Color(0xFF3B3216),
          danger: t.danger,
          success: t.success,
          ink: Color(0xFF000000),
          accent: t.highlight,
          onAccent: Color(0xFF241800),
          hero: Color(0xFF10402F),
          onHero: t.ink,
          regions: t.chart,
        );

  @override
  AdhyayPalette copyWith() => this;

  @override
  AdhyayPalette lerp(AdhyayPalette? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AdhyayPalette(
      canvas: mix(canvas, other.canvas),
      surface: mix(surface, other.surface),
      surfaceMuted: mix(surfaceMuted, other.surfaceMuted),
      border: mix(border, other.border),
      outlineStrong: mix(outlineStrong, other.outlineStrong),
      textPrimary: mix(textPrimary, other.textPrimary),
      textSecondary: mix(textSecondary, other.textSecondary),
      action: mix(action, other.action),
      onAction: mix(onAction, other.onAction),
      actionSoft: mix(actionSoft, other.actionSoft),
      actionInk: mix(actionInk, other.actionInk),
      science: mix(science, other.science),
      signal: mix(signal, other.signal),
      onSignal: mix(onSignal, other.onSignal),
      highlight: mix(highlight, other.highlight),
      danger: mix(danger, other.danger),
      success: mix(success, other.success),
      ink: mix(ink, other.ink),
      accent: mix(accent, other.accent),
      onAccent: mix(onAccent, other.onAccent),
      hero: mix(hero, other.hero),
      onHero: mix(onHero, other.onHero),
      regions: [
        for (var i = 0; i < regions.length; i++)
          mix(regions[i], other.regions[i]),
      ],
    );
  }
}

extension PaletteContext on BuildContext {
  AdhyayPalette get palette => Theme.of(this).extension<AdhyayPalette>()!;
}
