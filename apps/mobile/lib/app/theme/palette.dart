import 'package:flutter/material.dart';

/// Adhyay colour tokens. Widgets read these through `context.palette`, never raw hex.
///
/// The six brand tokens (canvas, surface, textPrimary, textSecondary, action,
/// science) are fixed by the approved design. The rest are derived tones whose
/// contrast is enforced by `test/theme/contrast_test.dart`.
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
    required this.science,
    required this.danger,
    required this.success,
  });

  final Color canvas;
  final Color surface;

  /// Quiet fill for grouped rows and inactive chips. Action-coloured text must not sit on it
  /// (Daylight violet reaches only 4.3:1 here); use textPrimary/textSecondary instead.
  final Color surfaceMuted;

  /// Decorative dividers and card edges (not relied on to convey state).
  final Color border;

  /// Input outlines and other component boundaries that must reach 3:1.
  final Color outlineStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color action;
  final Color onAction;

  /// Tinted backdrop behind action-coloured icons.
  final Color actionSoft;

  /// Charts and illustrations only. Never body text on light surfaces.
  final Color science;
  final Color danger;
  final Color success;

  /// Daylight Scholar.
  static const light = AdhyayPalette(
    canvas: Color(0xFFF8FAFF),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFF2F5FC),
    border: Color(0xFFDCE2F0),
    outlineStrong: Color(0xFF7F8AA6),
    textPrimary: Color(0xFF171F48),
    textSecondary: Color(0xFF60708C),
    action: Color(0xFF675CF6),
    onAction: Color(0xFFFFFFFF),
    actionSoft: Color(0xFFECEAFE),
    science: Color(0xFF37B7C9),
    danger: Color(0xFFB42345),
    success: Color(0xFF1C7C54),
  );

  /// Night Sky.
  static const dark = AdhyayPalette(
    canvas: Color(0xFF0B1430),
    surface: Color(0xFF172343),
    surfaceMuted: Color(0xFF1E2C52),
    border: Color(0xFF2C3C68),
    outlineStrong: Color(0xFF6A7AA6),
    textPrimary: Color(0xFFF5F7FF),
    textSecondary: Color(0xFFA9B8D8),
    action: Color(0xFF9890FF),
    onAction: Color(0xFF0B1430),
    actionSoft: Color(0xFF2A2E6B),
    science: Color(0xFF37B7C9),
    danger: Color(0xFFFF8FA3),
    success: Color(0xFF6FD6A8),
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
      science: mix(science, other.science),
      danger: mix(danger, other.danger),
      success: mix(success, other.success),
    );
  }
}

extension PaletteContext on BuildContext {
  AdhyayPalette get palette => Theme.of(this).extension<AdhyayPalette>()!;
}
