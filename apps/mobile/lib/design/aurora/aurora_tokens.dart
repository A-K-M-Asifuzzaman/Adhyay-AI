import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

/// The three Adhyay Aurora directions under review (UI-01). One is chosen for production
/// in a later phase; until then they live only in the design showcase.
enum AuroraConcept { forest, obsidian, celestial }

extension AuroraConceptName on AuroraConcept {
  String get title => switch (this) {
    AuroraConcept.forest => 'Aurora Forest',
    AuroraConcept.obsidian => 'Obsidian Intelligence',
    AuroraConcept.celestial => 'Celestial Scholar',
  };
}

/// Every visual decision of a concept, as data. Widgets read these; nothing visual is
/// hard-coded in a component, and nothing here knows about learners, books or rights.
@immutable
class AuroraTokens extends ThemeExtension<AuroraTokens> {
  const AuroraTokens({
    required this.concept,
    required this.brightness,
    required this.lightweight,
    // Colour: semantic.
    required this.ink,
    required this.inkMuted,
    required this.inkFaint,
    required this.accent,
    required this.onAccent,
    required this.accentSoft,
    required this.highlight,
    required this.success,
    required this.warning,
    required this.danger,
    required this.info,
    // Colour: surfaces and backdrop.
    required this.canvas,
    required this.backdrop,
    required this.glassFill,
    required this.glassFillStrong,
    required this.glassSolid,
    required this.rim,
    required this.hairline,
    required this.sheen,
    required this.scrim,
    required this.focusRing,
    // Material.
    required this.blurSigma,
    required this.blurSaturation,
    required this.shadow,
    required this.shadowRaised,
    // Shape and space.
    required this.radiusSm,
    required this.radiusMd,
    required this.radiusLg,
    required this.radiusXl,
    required this.space,
    // Type.
    required this.display,
    required this.headline,
    required this.title,
    required this.body,
    required this.label,
    required this.caption,
    required this.numeric,
    // Data.
    required this.chart,
    // Motion.
    required this.motionFast,
    required this.motionBase,
    required this.motionSlow,
    required this.ease,
    required this.easeEmphasized,
  });

  final AuroraConcept concept;
  final Brightness brightness;

  /// Lightweight appearance: no backdrop blur, simplified backdrop, limited motion.
  final bool lightweight;

  final Color ink, inkMuted, inkFaint;
  final Color accent, onAccent, accentSoft, highlight;
  final Color success, warning, danger, info;

  final Color canvas;
  final List<Color> backdrop;
  final Color glassFill, glassFillStrong, glassSolid;
  final Color rim, hairline, scrim, focusRing;
  final Gradient sheen;

  /// Gaussian blur sigma for glass (0 in lightweight mode: no BackdropFilter at all).
  final double blurSigma;

  /// Extra saturation behind glass (1 = none), applied with the blur.
  final double blurSaturation;
  final List<BoxShadow> shadow, shadowRaised;

  final double radiusSm, radiusMd, radiusLg, radiusXl;

  /// 4-point spacing scale: space[0] = 0, [1] = 4, [2] = 8, [3] = 12, [4] = 16,
  /// [5] = 20, [6] = 24, [7] = 32, [8] = 40, [9] = 56.
  final List<double> space;

  final TextStyle display, headline, title, body, label, caption, numeric;
  final List<Color> chart;

  final Duration motionFast, motionBase, motionSlow;
  final Curve ease, easeEmphasized;

  /// Icon sizes: inline with text, standard controls, feature icons.
  static const iconSm = 18.0, iconMd = 22.0, iconLg = 28.0;

  /// The smallest touch target any control may have.
  static const minTouch = 48.0;

  /// Minimum contrast for text and its background (WCAG 2.2 AA, normal text).
  static const minTextContrast = 4.5;

  bool get dark => brightness == Brightness.dark;
  bool get blurs => !lightweight && blurSigma > 0;

  static AuroraTokens of(BuildContext context) =>
      Theme.of(context).extension<AuroraTokens>()!;

  @override
  AuroraTokens copyWith({bool? lightweight}) => AuroraTokens(
    concept: concept,
    brightness: brightness,
    lightweight: lightweight ?? this.lightweight,
    ink: ink,
    inkMuted: inkMuted,
    inkFaint: inkFaint,
    accent: accent,
    onAccent: onAccent,
    accentSoft: accentSoft,
    highlight: highlight,
    success: success,
    warning: warning,
    danger: danger,
    info: info,
    canvas: canvas,
    backdrop: backdrop,
    glassFill: glassFill,
    glassFillStrong: glassFillStrong,
    glassSolid: glassSolid,
    rim: rim,
    hairline: hairline,
    sheen: sheen,
    scrim: scrim,
    focusRing: focusRing,
    blurSigma: blurSigma,
    blurSaturation: blurSaturation,
    shadow: shadow,
    shadowRaised: shadowRaised,
    radiusSm: radiusSm,
    radiusMd: radiusMd,
    radiusLg: radiusLg,
    radiusXl: radiusXl,
    space: space,
    display: display,
    headline: headline,
    title: title,
    body: body,
    label: label,
    caption: caption,
    numeric: numeric,
    chart: chart,
    motionFast: motionFast,
    motionBase: motionBase,
    motionSlow: motionSlow,
    ease: ease,
    easeEmphasized: easeEmphasized,
  );

  @override
  AuroraTokens lerp(AuroraTokens? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    double d(double a, double b) => lerpDouble(a, b, t)!;
    List<Color> cs(List<Color> a, List<Color> b) => [
      for (var i = 0; i < a.length && i < b.length; i++) c(a[i], b[i]),
    ];
    final near = t < 0.5 ? this : other;
    return AuroraTokens(
      concept: near.concept,
      brightness: near.brightness,
      lightweight: near.lightweight,
      ink: c(ink, other.ink),
      inkMuted: c(inkMuted, other.inkMuted),
      inkFaint: c(inkFaint, other.inkFaint),
      accent: c(accent, other.accent),
      onAccent: c(onAccent, other.onAccent),
      accentSoft: c(accentSoft, other.accentSoft),
      highlight: c(highlight, other.highlight),
      success: c(success, other.success),
      warning: c(warning, other.warning),
      danger: c(danger, other.danger),
      info: c(info, other.info),
      canvas: c(canvas, other.canvas),
      backdrop: cs(backdrop, other.backdrop),
      glassFill: c(glassFill, other.glassFill),
      glassFillStrong: c(glassFillStrong, other.glassFillStrong),
      glassSolid: c(glassSolid, other.glassSolid),
      rim: c(rim, other.rim),
      hairline: c(hairline, other.hairline),
      sheen: Gradient.lerp(sheen, other.sheen, t)!,
      scrim: c(scrim, other.scrim),
      focusRing: c(focusRing, other.focusRing),
      blurSigma: d(blurSigma, other.blurSigma),
      blurSaturation: d(blurSaturation, other.blurSaturation),
      shadow: BoxShadow.lerpList(shadow, other.shadow, t)!,
      shadowRaised: BoxShadow.lerpList(shadowRaised, other.shadowRaised, t)!,
      radiusSm: d(radiusSm, other.radiusSm),
      radiusMd: d(radiusMd, other.radiusMd),
      radiusLg: d(radiusLg, other.radiusLg),
      radiusXl: d(radiusXl, other.radiusXl),
      space: near.space,
      display: TextStyle.lerp(display, other.display, t)!,
      headline: TextStyle.lerp(headline, other.headline, t)!,
      title: TextStyle.lerp(title, other.title, t)!,
      body: TextStyle.lerp(body, other.body, t)!,
      label: TextStyle.lerp(label, other.label, t)!,
      caption: TextStyle.lerp(caption, other.caption, t)!,
      numeric: TextStyle.lerp(numeric, other.numeric, t)!,
      chart: cs(chart, other.chart),
      motionFast: near.motionFast,
      motionBase: near.motionBase,
      motionSlow: near.motionSlow,
      ease: near.ease,
      easeEmphasized: near.easeEmphasized,
    );
  }
}

/// WCAG relative-luminance contrast ratio between two opaque colours.
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

/// [over] composited on [under] (for translucent glass over its darkest/lightest backdrop).
Color composite(Color over, Color under) => Color.alphaBlend(over, under);
