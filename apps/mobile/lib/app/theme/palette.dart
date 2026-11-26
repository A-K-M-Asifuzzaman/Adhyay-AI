import 'package:flutter/material.dart';

/// Adhyay colour tokens. Widgets read these through `context.palette`, never raw hex.
///
/// Identity: **Jamdani**, after Bangladesh's hand-woven muslin: indigo grounds woven with
/// marigold and terracotta thread. Jamdani Day is cotton paper and indigo ink; Jamdani
/// Night is an indigo dark where marigold carries the action. Contrast of every text and
/// boundary pair is enforced by `test/theme/contrast_test.dart`.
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

  /// Jamdani Day: cotton paper, indigo ink.
  static const light = AdhyayPalette(
    canvas: Color(0xFFF6F1E6),
    surface: Color(0xFFFFFCF5),
    surfaceMuted: Color(0xFFEDE5D3),
    border: Color(0xFFD9CDB6),
    outlineStrong: Color(0xFF7A6C55),
    textPrimary: Color(0xFF16113A),
    textSecondary: Color(0xFF4A4364),
    action: Color(0xFF3522C7),
    onAction: Color(0xFFFFFFFF),
    actionSoft: Color(0xFFE3DEFF),
    actionInk: Color(0xFF2E1CB0),
    science: Color(0xFFE59A00),
    signal: Color(0xFFB23A0E),
    onSignal: Color(0xFFFFFFFF),
    highlight: Color(0xFFFFE4AE),
    danger: Color(0xFFB3261E),
    success: Color(0xFF1C6E46),
    ink: Color(0xFF16113A),
    accent: Color(0xFFFFB81C),
    onAccent: Color(0xFF16113A),
    hero: Color(0xFF1E1758),
    onHero: Color(0xFFFFFCF5),
    regions: [
      Color(0xFF3522C7),
      Color(0xFFB23A0E),
      Color(0xFFE59A00),
      Color(0xFF0E7C78),
      Color(0xFF8E2E8C),
      Color(0xFF2F6FDB),
    ],
  );

  /// Jamdani Night: indigo dark, marigold action.
  static const dark = AdhyayPalette(
    canvas: Color(0xFF0E0B22),
    surface: Color(0xFF18143A),
    surfaceMuted: Color(0xFF221D4B),
    border: Color(0xFF352E66),
    outlineStrong: Color(0xFF8C84C4),
    textPrimary: Color(0xFFF5F2FF),
    textSecondary: Color(0xFFBDB6DE),
    action: Color(0xFFFFC23A),
    onAction: Color(0xFF1A1200),
    actionSoft: Color(0xFF3A3165),
    actionInk: Color(0xFFFFD271),
    science: Color(0xFF8C7BFF),
    signal: Color(0xFFFF8F63),
    onSignal: Color(0xFF2A0A00),
    highlight: Color(0xFF4D3A12),
    danger: Color(0xFFFF8E85),
    success: Color(0xFF6EDB9E),
    ink: Color(0xFF000000),
    accent: Color(0xFFFFC23A),
    onAccent: Color(0xFF1A1200),
    hero: Color(0xFF2A2170),
    onHero: Color(0xFFF5F2FF),
    regions: [
      Color(0xFF9C8CFF),
      Color(0xFFFF8F63),
      Color(0xFFFFC23A),
      Color(0xFF4FD1C5),
      Color(0xFFE48AE2),
      Color(0xFF7FB2FF),
    ],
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
