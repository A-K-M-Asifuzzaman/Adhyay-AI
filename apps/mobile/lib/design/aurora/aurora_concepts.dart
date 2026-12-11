import 'package:flutter/material.dart';

import 'aurora_tokens.dart';

const _space = <double>[0, 4, 8, 12, 16, 20, 24, 32, 40, 56];

// Font stacks: every Latin family falls back to Bangla faces, and every Bangla display face
// falls back to Inter and Noto Sans Bengali, so mixed text never drops glyphs. All bundled
// fonts are SIL OFL (licences in assets/fonts).
const _interStack = ['NotoSansBengali'];
const _banglaStack = ['Inter', 'NotoSansBengali'];

TextStyle _t(
  String family,
  double size,
  FontWeight weight,
  Color color, {
  double height = 1.3,
  double spacing = 0,
  List<String> fallback = _interStack,
  bool tabular = false,
}) => TextStyle(
  fontFamily: family,
  fontFamilyFallback: fallback,
  fontSize: size,
  fontWeight: weight,
  height: height,
  letterSpacing: spacing,
  color: color,
  fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
);

List<BoxShadow> _shadow(Color tint, {bool raised = false}) => [
  BoxShadow(
    color: tint.withValues(alpha: raised ? 0.10 : 0.06),
    blurRadius: raised ? 3 : 2,
    offset: const Offset(0, 1),
  ),
  BoxShadow(
    color: tint.withValues(alpha: raised ? 0.16 : 0.10),
    blurRadius: raised ? 36 : 24,
    offset: Offset(0, raised ? 14 : 8),
  ),
];

Gradient _sheen(double alpha) => LinearGradient(
  begin: Alignment.topLeft,
  end: const Alignment(0.2, 0.6),
  colors: [
    Colors.white.withValues(alpha: alpha),
    Colors.white.withValues(alpha: 0),
  ],
);

/// The tokens of [concept] in [brightness]. [lightweight] removes backdrop blur, keeps a
/// near-opaque glass (legible without blur) and shortens motion.
AuroraTokens auroraTokens(
  AuroraConcept concept,
  Brightness brightness, {
  bool lightweight = false,
}) {
  final dark = brightness == Brightness.dark;
  final tokens = switch ((concept, dark)) {
    (AuroraConcept.forest, true) => _forestDark(),
    (AuroraConcept.forest, false) => _forestLight(),
    (AuroraConcept.obsidian, true) => _obsidianDark(),
    (AuroraConcept.obsidian, false) => _obsidianLight(),
    (AuroraConcept.celestial, true) => _celestialDark(),
    (AuroraConcept.celestial, false) => _celestialLight(),
  };
  return lightweight ? tokens.copyWith(lightweight: true) : tokens;
}

/// A complete theme for the showcase: Material components pick up the concept's colours
/// and type, and the tokens ride along as a ThemeExtension.
ThemeData auroraTheme(AuroraTokens t) {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: t.accent,
        brightness: t.brightness,
      ).copyWith(
        primary: t.accent,
        onPrimary: t.onAccent,
        surface: t.glassSolid.withValues(alpha: 1),
        onSurface: t.ink,
        onSurfaceVariant: t.inkMuted,
        error: t.danger,
        outline: t.hairline,
      );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: t.canvas,
    fontFamily: t.body.fontFamily,
    fontFamilyFallback: t.body.fontFamilyFallback,
    textTheme: TextTheme(
      displaySmall: t.display,
      headlineSmall: t.headline,
      titleMedium: t.title,
      bodyMedium: t.body,
      bodyLarge: t.body,
      labelLarge: t.label,
      bodySmall: t.caption,
    ),
    focusColor: t.focusRing.withValues(alpha: 0.35),
    splashFactory: InkSparkle.constantTurbulenceSeedSplashFactory,
    extensions: [t],
  );
}

// ---------------------------------------------------------------------------------------
// A. Aurora Forest: deep emerald, mint, warm academic gold; frosted, calm, cinematic.

AuroraTokens _forestDark() {
  const ink = Color(0xFFEEF6F0), muted = Color(0xFFB9D2C4);
  const display = 'AnekBangla', text = 'Inter';
  return AuroraTokens(
    concept: AuroraConcept.forest,
    brightness: Brightness.dark,
    lightweight: false,
    ink: ink,
    inkMuted: muted,
    inkFaint: const Color(0xFF7E9A8B),
    accent: const Color(0xFF86E3BE),
    onAccent: const Color(0xFF04231A),
    accentSoft: const Color(0x2E86E3BE),
    highlight: const Color(0xFFE9C57E),
    success: const Color(0xFF79DBA2),
    warning: const Color(0xFFF2C65A),
    danger: const Color(0xFFFF9C92),
    info: const Color(0xFF9BCDFF),
    canvas: const Color(0xFF06120E),
    backdrop: const [
      Color(0xFF041510),
      Color(0xFF0B2E24),
      Color(0xFF155A43),
      Color(0xFF2E8A64),
      Color(0xFFE9C57E),
    ],
    glassFill: const Color(0x8C0C2A21),
    glassFillStrong: const Color(0xC20A231B),
    glassSolid: const Color(0xF20D261D),
    rim: const Color(0x38FFFFFF),
    hairline: const Color(0x1FFFFFFF),
    sheen: _sheen(0.14),
    scrim: const Color(0xA6020806),
    focusRing: const Color(0xFFB8F5DA),
    blurSigma: 22,
    blurSaturation: 1.55,
    shadow: _shadow(const Color(0xFF000000)),
    shadowRaised: _shadow(const Color(0xFF000000), raised: true),
    radiusSm: 12,
    radiusMd: 18,
    radiusLg: 26,
    radiusXl: 32,
    space: _space,
    display: _t(
      display,
      34,
      FontWeight.w600,
      ink,
      height: 1.12,
      fallback: _banglaStack,
    ),
    headline: _t(
      display,
      24,
      FontWeight.w600,
      ink,
      height: 1.2,
      fallback: _banglaStack,
    ),
    title: _t(text, 17, FontWeight.w600, ink),
    body: _t(text, 15, FontWeight.w400, ink, height: 1.5),
    label: _t(text, 13, FontWeight.w600, ink, spacing: 0.2),
    caption: _t(text, 12.5, FontWeight.w500, muted, height: 1.35),
    numeric: _t(text, 30, FontWeight.w700, ink, height: 1, tabular: true),
    chart: const [
      Color(0xFF86E3BE),
      Color(0xFFE9C57E),
      Color(0xFF9BCDFF),
      Color(0xFFF4A3B5),
      Color(0xFFC6B6FF),
      Color(0xFF5FC2A0),
    ],
    motionFast: const Duration(milliseconds: 160),
    motionBase: const Duration(milliseconds: 320),
    motionSlow: const Duration(milliseconds: 560),
    ease: const Cubic(0.22, 1, 0.36, 1),
    easeEmphasized: const Cubic(0.2, 0, 0, 1),
  );
}

AuroraTokens _forestLight() {
  const ink = Color(0xFF0D241B), muted = Color(0xFF3A584B);
  final dark = _forestDark();
  return AuroraTokens(
    concept: AuroraConcept.forest,
    brightness: Brightness.light,
    lightweight: false,
    ink: ink,
    inkMuted: muted,
    inkFaint: const Color(0xFF6F8B7E),
    accent: const Color(0xFF0A5A40),
    onAccent: Colors.white,
    accentSoft: const Color(0x240A5A40),
    highlight: const Color(0xFF6B4705),
    success: const Color(0xFF136B3F),
    warning: const Color(0xFF7D5400),
    danger: const Color(0xFFB3261E),
    info: const Color(0xFF1B5C9E),
    canvas: const Color(0xFFE7F0EA),
    backdrop: const [
      Color(0xFFF3F7F2),
      Color(0xFFD5E7DC),
      Color(0xFFA9CDB9),
      Color(0xFF6FAE8E),
      Color(0xFFF1D9A4),
    ],
    glassFill: const Color(0xA6FFFFFF),
    glassFillStrong: const Color(0xD1FFFFFF),
    glassSolid: const Color(0xF5F7FBF8),
    rim: const Color(0xE6FFFFFF),
    hairline: const Color(0x1A0D241B),
    sheen: _sheen(0.55),
    scrim: const Color(0x660D241B),
    focusRing: const Color(0xFF0A5A40),
    blurSigma: 22,
    blurSaturation: 1.4,
    shadow: _shadow(const Color(0xFF1C4A38)),
    shadowRaised: _shadow(const Color(0xFF1C4A38), raised: true),
    radiusSm: dark.radiusSm,
    radiusMd: dark.radiusMd,
    radiusLg: dark.radiusLg,
    radiusXl: dark.radiusXl,
    space: _space,
    display: dark.display.copyWith(color: ink),
    headline: dark.headline.copyWith(color: ink),
    title: dark.title.copyWith(color: ink),
    body: dark.body.copyWith(color: ink),
    label: dark.label.copyWith(color: ink),
    caption: dark.caption.copyWith(color: muted),
    numeric: dark.numeric.copyWith(color: ink),
    chart: const [
      Color(0xFF0A5A40),
      Color(0xFFB07A12),
      Color(0xFF2A6FB8),
      Color(0xFFB8456A),
      Color(0xFF6A55C9),
      Color(0xFF3E9A78),
    ],
    motionFast: dark.motionFast,
    motionBase: dark.motionBase,
    motionSlow: dark.motionSlow,
    ease: dark.ease,
    easeEmphasized: dark.easeEmphasized,
  );
}

// ---------------------------------------------------------------------------------------
// B. Obsidian Intelligence: charcoal and navy, restrained violet and icy blue;
// architectural panels, precise type, crisp motion.

AuroraTokens _obsidianDark() {
  const ink = Color(0xFFEEF1F8), muted = Color(0xFFA9B2C6);
  const f = 'Inter';
  return AuroraTokens(
    concept: AuroraConcept.obsidian,
    brightness: Brightness.dark,
    lightweight: false,
    ink: ink,
    inkMuted: muted,
    inkFaint: const Color(0xFF6E778D),
    accent: const Color(0xFF93D5FF),
    onAccent: const Color(0xFF041320),
    accentSoft: const Color(0x2493D5FF),
    highlight: const Color(0xFFBBA6FF),
    success: const Color(0xFF7FD8B0),
    warning: const Color(0xFFF0C46A),
    danger: const Color(0xFFFF9A9A),
    info: const Color(0xFF93D5FF),
    canvas: const Color(0xFF07090E),
    backdrop: const [
      Color(0xFF07090E),
      Color(0xFF0E1320),
      Color(0xFF161D33),
      Color(0xFF2A2557),
      Color(0xFF93D5FF),
    ],
    glassFill: const Color(0xA3121622),
    glassFillStrong: const Color(0xD10F131D),
    glassSolid: const Color(0xF5111520),
    rim: const Color(0x2EFFFFFF),
    hairline: const Color(0x17FFFFFF),
    sheen: _sheen(0.07),
    scrim: const Color(0xB3030408),
    focusRing: const Color(0xFFBFE6FF),
    blurSigma: 16,
    blurSaturation: 1.25,
    shadow: _shadow(const Color(0xFF000000)),
    shadowRaised: _shadow(const Color(0xFF000000), raised: true),
    radiusSm: 6,
    radiusMd: 10,
    radiusLg: 14,
    radiusXl: 18,
    space: _space,
    display: _t(f, 32, FontWeight.w700, ink, height: 1.08, spacing: -0.9),
    headline: _t(f, 21, FontWeight.w600, ink, height: 1.2, spacing: -0.3),
    title: _t(f, 15.5, FontWeight.w600, ink, spacing: -0.1),
    body: _t(f, 15, FontWeight.w400, ink, height: 1.5),
    label: _t(f, 11.5, FontWeight.w600, muted, spacing: 1.1),
    caption: _t(f, 12.5, FontWeight.w500, muted, height: 1.35),
    numeric: _t(
      f,
      30,
      FontWeight.w600,
      ink,
      height: 1,
      spacing: -0.8,
      tabular: true,
    ),
    chart: const [
      Color(0xFF93D5FF),
      Color(0xFFBBA6FF),
      Color(0xFF7FD8B0),
      Color(0xFFF0C46A),
      Color(0xFFFF9AC4),
      Color(0xFF6E8BFF),
    ],
    motionFast: const Duration(milliseconds: 120),
    motionBase: const Duration(milliseconds: 220),
    motionSlow: const Duration(milliseconds: 380),
    ease: const Cubic(0.3, 0, 0, 1),
    easeEmphasized: const Cubic(0.05, 0.7, 0.1, 1),
  );
}

AuroraTokens _obsidianLight() {
  const ink = Color(0xFF0C1019), muted = Color(0xFF465066);
  final dark = _obsidianDark();
  return AuroraTokens(
    concept: AuroraConcept.obsidian,
    brightness: Brightness.light,
    lightweight: false,
    ink: ink,
    inkMuted: muted,
    inkFaint: const Color(0xFF7C8599),
    accent: const Color(0xFF2F49C9),
    onAccent: Colors.white,
    accentSoft: const Color(0x1F2F49C9),
    highlight: const Color(0xFF5B3FC4),
    success: const Color(0xFF136B4A),
    warning: const Color(0xFF7A5200),
    danger: const Color(0xFFB3261E),
    info: const Color(0xFF2F49C9),
    canvas: const Color(0xFFE9ECF2),
    backdrop: const [
      Color(0xFFF4F5F9),
      Color(0xFFE2E6EF),
      Color(0xFFCDD4E5),
      Color(0xFFB9B3E3),
      Color(0xFF2F49C9),
    ],
    glassFill: const Color(0xB3FFFFFF),
    glassFillStrong: const Color(0xDBFFFFFF),
    glassSolid: const Color(0xF7FAFBFD),
    rim: const Color(0xF2FFFFFF),
    hairline: const Color(0x1A0C1019),
    sheen: _sheen(0.6),
    scrim: const Color(0x660C1019),
    focusRing: const Color(0xFF2F49C9),
    blurSigma: 16,
    blurSaturation: 1.2,
    shadow: _shadow(const Color(0xFF1B2340)),
    shadowRaised: _shadow(const Color(0xFF1B2340), raised: true),
    radiusSm: dark.radiusSm,
    radiusMd: dark.radiusMd,
    radiusLg: dark.radiusLg,
    radiusXl: dark.radiusXl,
    space: _space,
    display: dark.display.copyWith(color: ink),
    headline: dark.headline.copyWith(color: ink),
    title: dark.title.copyWith(color: ink),
    body: dark.body.copyWith(color: ink),
    label: dark.label.copyWith(color: muted),
    caption: dark.caption.copyWith(color: muted),
    numeric: dark.numeric.copyWith(color: ink),
    chart: const [
      Color(0xFF2F49C9),
      Color(0xFF5B3FC4),
      Color(0xFF13805A),
      Color(0xFFA36A00),
      Color(0xFFB83A78),
      Color(0xFF3B7FD0),
    ],
    motionFast: dark.motionFast,
    motionBase: dark.motionBase,
    motionSlow: dark.motionSlow,
    ease: dark.ease,
    easeEmphasized: dark.easeEmphasized,
  );
}

// ---------------------------------------------------------------------------------------
// C. Celestial Scholar: midnight blue, soft lavender, warm ivory; atmospheric light,
// editorial serif headings, slow floating motion.

AuroraTokens _celestialDark() {
  const ink = Color(0xFFF6F1E6), muted = Color(0xFFCAC4DC);
  const serif = 'TiroBangla', text = 'Inter';
  return AuroraTokens(
    concept: AuroraConcept.celestial,
    brightness: Brightness.dark,
    lightweight: false,
    ink: ink,
    inkMuted: muted,
    inkFaint: const Color(0xFF8C86A6),
    accent: const Color(0xFFCBBDFF),
    onAccent: const Color(0xFF17113A),
    accentSoft: const Color(0x2ECBBDFF),
    highlight: const Color(0xFFF2D9A6),
    success: const Color(0xFF9BE2C0),
    warning: const Color(0xFFF2D9A6),
    danger: const Color(0xFFFFA3A8),
    info: const Color(0xFFA9C8FF),
    canvas: const Color(0xFF060918),
    backdrop: const [
      Color(0xFF050817),
      Color(0xFF0C1235),
      Color(0xFF1E2263),
      Color(0xFF574C9A),
      Color(0xFFF2D9A6),
    ],
    glassFill: const Color(0x7A151A40),
    glassFillStrong: const Color(0xB8121638),
    glassSolid: const Color(0xF2131838),
    rim: const Color(0x42FFFFFF),
    hairline: const Color(0x24FFFFFF),
    sheen: _sheen(0.12),
    scrim: const Color(0xB3030515),
    focusRing: const Color(0xFFE4DBFF),
    blurSigma: 28,
    blurSaturation: 1.5,
    shadow: _shadow(const Color(0xFF02030C)),
    shadowRaised: _shadow(const Color(0xFF02030C), raised: true),
    radiusSm: 14,
    radiusMd: 20,
    radiusLg: 28,
    radiusXl: 36,
    space: _space,
    display: _t(
      serif,
      38,
      FontWeight.w400,
      ink,
      height: 1.1,
      fallback: _banglaStack,
    ),
    headline: _t(
      serif,
      26,
      FontWeight.w400,
      ink,
      height: 1.2,
      fallback: _banglaStack,
    ),
    title: _t(text, 16, FontWeight.w600, ink),
    body: _t(text, 15.5, FontWeight.w400, ink, height: 1.6),
    label: _t(text, 13, FontWeight.w500, ink, spacing: 0.4),
    caption: _t(text, 12.5, FontWeight.w500, muted, height: 1.4),
    numeric: _t(
      serif,
      34,
      FontWeight.w400,
      ink,
      height: 1,
      fallback: _banglaStack,
    ),
    chart: const [
      Color(0xFFCBBDFF),
      Color(0xFFF2D9A6),
      Color(0xFFA9C8FF),
      Color(0xFF9BE2C0),
      Color(0xFFFFB4C8),
      Color(0xFF8F84E8),
    ],
    motionFast: const Duration(milliseconds: 180),
    motionBase: const Duration(milliseconds: 380),
    motionSlow: const Duration(milliseconds: 680),
    ease: const Cubic(0.16, 1, 0.3, 1),
    easeEmphasized: const Cubic(0.33, 0, 0, 1),
  );
}

AuroraTokens _celestialLight() {
  const ink = Color(0xFF1B1736), muted = Color(0xFF4B4568);
  final dark = _celestialDark();
  return AuroraTokens(
    concept: AuroraConcept.celestial,
    brightness: Brightness.light,
    lightweight: false,
    ink: ink,
    inkMuted: muted,
    inkFaint: const Color(0xFF857FA0),
    accent: const Color(0xFF5543C0),
    onAccent: Colors.white,
    accentSoft: const Color(0x1F5543C0),
    highlight: const Color(0xFF6C4606),
    success: const Color(0xFF17694B),
    warning: const Color(0xFF7D5400),
    danger: const Color(0xFFB3261E),
    info: const Color(0xFF2D5BB0),
    canvas: const Color(0xFFF6F1E7),
    backdrop: const [
      Color(0xFFFBF7EF),
      Color(0xFFEDE5F4),
      Color(0xFFD8CEF0),
      Color(0xFFB7A8E6),
      Color(0xFFF2D9A6),
    ],
    glassFill: const Color(0x9EFFFFFF),
    glassFillStrong: const Color(0xD1FFFDF8),
    glassSolid: const Color(0xF7FFFCF6),
    rim: const Color(0xF2FFFFFF),
    hairline: const Color(0x1F1B1736),
    sheen: _sheen(0.6),
    scrim: const Color(0x661B1736),
    focusRing: const Color(0xFF5543C0),
    blurSigma: 28,
    blurSaturation: 1.3,
    shadow: _shadow(const Color(0xFF3A2F6E)),
    shadowRaised: _shadow(const Color(0xFF3A2F6E), raised: true),
    radiusSm: dark.radiusSm,
    radiusMd: dark.radiusMd,
    radiusLg: dark.radiusLg,
    radiusXl: dark.radiusXl,
    space: _space,
    display: dark.display.copyWith(color: ink),
    headline: dark.headline.copyWith(color: ink),
    title: dark.title.copyWith(color: ink),
    body: dark.body.copyWith(color: ink),
    label: dark.label.copyWith(color: ink),
    caption: dark.caption.copyWith(color: muted),
    numeric: dark.numeric.copyWith(color: ink),
    chart: const [
      Color(0xFF5543C0),
      Color(0xFF9C6A10),
      Color(0xFF2D5BB0),
      Color(0xFF17795A),
      Color(0xFFB0416B),
      Color(0xFF7B6FD6),
    ],
    motionFast: dark.motionFast,
    motionBase: dark.motionBase,
    motionSlow: dark.motionSlow,
    ease: dark.ease,
    easeEmphasized: dark.easeEmphasized,
  );
}
