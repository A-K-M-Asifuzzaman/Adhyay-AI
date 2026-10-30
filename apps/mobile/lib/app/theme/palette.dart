import 'package:flutter/material.dart';

/// Adhyay colour tokens. Widgets read these through `context.palette`, never raw hex.
///
/// Values follow the Living Atlas direction selected in Phase 0B (monsoon paper and river
/// teal by day, night atlas by dark). Contrast of every text and boundary pair is enforced
/// by `test/theme/contrast_test.dart`.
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
    required this.regions,
  });

  final Color canvas;
  final Color surface;

  /// Quiet fill for grouped rows and inactive chips.
  final Color surfaceMuted;

  /// Decorative dividers, card edges and map contours (not relied on to convey state).
  final Color border;

  /// Input outlines and other component boundaries that must reach 3:1.
  final Color outlineStrong;
  final Color textPrimary;
  final Color textSecondary;

  /// Primary action fill (the river).
  final Color action;
  final Color onAction;

  /// Tinted backdrop behind action-coloured icons and selected states.
  final Color actionSoft;

  /// Action hue adjusted for text on canvas, surface and surfaceMuted.
  final Color actionInk;

  /// Charts and illustrations only. Never body text on light surfaces.
  final Color science;

  /// Source reference marks (shapla pink). Text on it uses [onSignal].
  final Color signal;
  final Color onSignal;

  /// Background behind a cited passage; body text stays [textPrimary] on it.
  final Color highlight;
  final Color danger;
  final Color success;

  /// Subject region hues for map illustration, in catalogue order. Fills only.
  final List<Color> regions;

  /// Daylight: monsoon paper.
  static const light = AdhyayPalette(
    canvas: Color(0xFFEDF1EA),
    surface: Color(0xFFFAFBF7),
    surfaceMuted: Color(0xFFE4EBE3),
    border: Color(0xFFC9D4CB),
    outlineStrong: Color(0xFF6E837E),
    textPrimary: Color(0xFF14272A),
    textSecondary: Color(0xFF4A5D5F),
    action: Color(0xFF0C6B73),
    onAction: Color(0xFFFFFFFF),
    actionSoft: Color(0xFFD3E6E1),
    actionInk: Color(0xFF0A5D64),
    science: Color(0xFF2C8C93),
    signal: Color(0xFFAD2F68),
    onSignal: Color(0xFFFFFFFF),
    highlight: Color(0xFFF6DDE8),
    danger: Color(0xFFA12E29),
    success: Color(0xFF2A6F3E),
    regions: [
      Color(0xFFAD2F68),
      Color(0xFF3A57A0),
      Color(0xFF94650F),
      Color(0xFF0C6B73),
      Color(0xFF9A4F2C),
      Color(0xFF5A5F9C),
    ],
  );

  /// Night Sky: night atlas.
  static const dark = AdhyayPalette(
    canvas: Color(0xFF0D191A),
    surface: Color(0xFF162829),
    surfaceMuted: Color(0xFF1F3537),
    border: Color(0xFF2C4443),
    outlineStrong: Color(0xFF6A817E),
    textPrimary: Color(0xFFE5EDE8),
    textSecondary: Color(0xFFA2B4B0),
    action: Color(0xFF5CC6BF),
    onAction: Color(0xFF062022),
    actionSoft: Color(0xFF173A3B),
    actionInk: Color(0xFF7FD6CF),
    science: Color(0xFF4FB3AD),
    signal: Color(0xFFF08DB5),
    onSignal: Color(0xFF2A0716),
    highlight: Color(0xFF4A2537),
    danger: Color(0xFFFF9A8F),
    success: Color(0xFF7FD39A),
    regions: [
      Color(0xFFF08DB5),
      Color(0xFF92A9F0),
      Color(0xFFE2B45A),
      Color(0xFF5CC6BF),
      Color(0xFFE39A72),
      Color(0xFFA7ACE8),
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
