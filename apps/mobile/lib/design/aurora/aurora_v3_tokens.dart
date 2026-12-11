import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

/// Core Aurora 3.0 brand palette primitives.
/// Widgets should always read semantic tokens through [AuroraV3Theme.of], never raw hex.
abstract final class AuroraPalette {
  static const deepForest = Color(0xFF092E28);
  static const emerald = Color(0xFF10B981);
  static const emeraldBright = Color(0xFF34D399);
  static const lime = Color(0xFFBDEB75);
  static const softIvory = Color(0xFFF6F8F3);
  static const midnight = Color(0xFF101815);
  static const violet = Color(0xFF8B7CF6);
  static const amber = Color(0xFFF5BE62);
}

/// 4-point spacing scale for Aurora 3.0 layouts.
abstract final class AuroraSpace {
  static const xxs = 4.0;
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 20.0;
  static const xl = 24.0;
  static const xxl = 32.0;
  static const xxxl = 40.0;

  /// Vertical rhythm between major content sections.
  static const section = 28.0;

  /// Default horizontal screen padding on compact phones.
  static const gutter = 20.0;

  /// Comfortable single-column reading measure.
  static const maxContentWidth = 720.0;

  /// Wide two-column dashboard measure on tablets and desktop.
  static const wideContentWidth = 1080.0;
}

/// Consistent border-radius scale across cards, controls, badges, and sheets.
abstract final class AuroraRadius {
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 20.0;
  static const xl = 24.0;
  static const xxl = 28.0;
  static const pill = 999.0;
}

/// Standard iconography sizing tokens.
abstract final class AuroraIconSize {
  static const xs = 16.0;
  static const sm = 18.0;
  static const md = 22.0;
  static const lg = 26.0;
  static const xl = 32.0;
}

/// Responsive layout classification for adaptive phone, foldable, and tablet screens.
enum AuroraSizeClass { compactPhone, phone, tablet, expanded }

abstract final class AuroraLayout {
  static const compactPhoneMax = 379.0;
  static const tabletMin = 600.0;
  static const expandedMin = 960.0;

  static AuroraSizeClass sizeClass(double width) {
    if (width <= compactPhoneMax) return AuroraSizeClass.compactPhone;
    if (width < tabletMin) return AuroraSizeClass.phone;
    if (width < expandedMin) return AuroraSizeClass.tablet;
    return AuroraSizeClass.expanded;
  }

  static double gutterFor(double width) => switch (sizeClass(width)) {
    AuroraSizeClass.compactPhone => AuroraSpace.md,
    AuroraSizeClass.phone => AuroraSpace.lg,
    AuroraSizeClass.tablet => AuroraSpace.xl,
    AuroraSizeClass.expanded => AuroraSpace.xxl,
  };

  static int gridColumns(double width, {bool largeText = false}) {
    if (largeText) return width >= tabletMin ? 2 : 1;
    return switch (sizeClass(width)) {
      AuroraSizeClass.compactPhone || AuroraSizeClass.phone => 2,
      AuroraSizeClass.tablet => 3,
      AuroraSizeClass.expanded => 4,
    };
  }
}

/// A paired semantic color role with guaranteed contrast on both tinted containers and
/// primary canvas/surface backgrounds.
@immutable
class AuroraSemanticTone {
  const AuroraSemanticTone({
    required this.foreground,
    required this.accent,
    required this.surface,
    required this.border,
  });

  /// High-contrast text/icon color (>= 4.5:1 on [surface], canvas, and cards).
  final Color foreground;

  /// Vivid visual signal color for progress fills, rings, and icon badges.
  final Color accent;

  /// Quiet tinted container fill.
  final Color surface;

  /// Hairline structural border for semantic callouts and badges.
  final Color border;

  static AuroraSemanticTone lerp(
    AuroraSemanticTone a,
    AuroraSemanticTone b,
    double t,
  ) => AuroraSemanticTone(
    foreground: Color.lerp(a.foreground, b.foreground, t)!,
    accent: Color.lerp(a.accent, b.accent, t)!,
    surface: Color.lerp(a.surface, b.surface, t)!,
    border: Color.lerp(a.border, b.border, t)!,
  );
}

/// Elevation shadows kept restrained; hairline borders carry primary separation.
@immutable
class AuroraElevation {
  const AuroraElevation({
    required this.subtle,
    required this.raised,
    required this.floating,
  });

  final List<BoxShadow> subtle;
  final List<BoxShadow> raised;
  final List<BoxShadow> floating;

  static const none = AuroraElevation(subtle: [], raised: [], floating: []);

  static AuroraElevation lerp(AuroraElevation a, AuroraElevation b, double t) =>
      AuroraElevation(
        subtle: BoxShadow.lerpList(a.subtle, b.subtle, t) ?? const [],
        raised: BoxShadow.lerpList(a.raised, b.raised, t) ?? const [],
        floating: BoxShadow.lerpList(a.floating, b.floating, t) ?? const [],
      );
}

/// Mixed-language typography scale: Inter for Latin & numerals, Hind Siliguri for Bangla,
/// Noto Sans Bengali as conjunct fallback, and Tiro Bangla for textbook reading passages.
@immutable
class AuroraTypography {
  const AuroraTypography({
    required this.displayLarge,
    required this.display,
    required this.headline,
    required this.titleLarge,
    required this.title,
    required this.titleSmall,
    required this.bodyLarge,
    required this.body,
    required this.bodySmall,
    required this.labelLarge,
    required this.label,
    required this.caption,
    required this.overline,
    required this.numericLarge,
    required this.numeric,
    required this.reading,
  });

  final TextStyle displayLarge;
  final TextStyle display;
  final TextStyle headline;
  final TextStyle titleLarge;
  final TextStyle title;
  final TextStyle titleSmall;
  final TextStyle bodyLarge;
  final TextStyle body;
  final TextStyle bodySmall;
  final TextStyle labelLarge;
  final TextStyle label;
  final TextStyle caption;
  final TextStyle overline;
  final TextStyle numericLarge;
  final TextStyle numeric;
  final TextStyle reading;

  static const _uiFallback = ['HindSiliguri', 'NotoSansBengali'];
  static const _bookFallback = ['Inter', 'HindSiliguri', 'NotoSansBengali'];

  static TextStyle _ui(
    double size,
    double height,
    FontWeight weight,
    Color color, {
    double spacing = 0,
    bool tabular = false,
  }) => TextStyle(
    fontFamily: 'Inter',
    fontFamilyFallback: _uiFallback,
    fontSize: size,
    height: height,
    fontWeight: weight,
    fontVariations: [FontVariation.weight(weight.value.toDouble())],
    letterSpacing: spacing,
    color: color,
    fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
  );

  factory AuroraTypography.forColors({
    required Color primary,
    required Color secondary,
    required Color tertiary,
  }) => AuroraTypography(
    displayLarge: _ui(32, 1.18, FontWeight.w700, primary, spacing: -0.5),
    display: _ui(28, 1.2, FontWeight.w700, primary, spacing: -0.35),
    headline: _ui(22, 1.28, FontWeight.w700, primary, spacing: -0.2),
    titleLarge: _ui(19, 1.32, FontWeight.w600, primary, spacing: -0.1),
    title: _ui(16, 1.42, FontWeight.w600, primary),
    titleSmall: _ui(14.5, 1.4, FontWeight.w600, primary),
    bodyLarge: _ui(16.5, 1.58, FontWeight.w400, primary),
    body: _ui(14.5, 1.54, FontWeight.w400, secondary),
    bodySmall: _ui(13, 1.48, FontWeight.w400, secondary),
    labelLarge: _ui(14.5, 1.32, FontWeight.w600, primary),
    label: _ui(13, 1.34, FontWeight.w600, primary),
    caption: _ui(12, 1.38, FontWeight.w500, secondary),
    overline: _ui(11.5, 1.3, FontWeight.w700, tertiary, spacing: 0.45),
    numericLarge: _ui(
      28,
      1.08,
      FontWeight.w700,
      primary,
      spacing: -0.5,
      tabular: true,
    ),
    numeric: _ui(
      20,
      1.15,
      FontWeight.w700,
      primary,
      spacing: -0.2,
      tabular: true,
    ),
    reading: TextStyle(
      fontFamily: 'TiroBangla',
      fontFamilyFallback: _bookFallback,
      fontSize: 19,
      height: 1.75,
      fontWeight: FontWeight.w400,
      color: primary,
      letterSpacing: 0,
    ),
  );

  static AuroraTypography lerp(
    AuroraTypography a,
    AuroraTypography b,
    double t,
  ) => AuroraTypography(
    displayLarge: TextStyle.lerp(a.displayLarge, b.displayLarge, t)!,
    display: TextStyle.lerp(a.display, b.display, t)!,
    headline: TextStyle.lerp(a.headline, b.headline, t)!,
    titleLarge: TextStyle.lerp(a.titleLarge, b.titleLarge, t)!,
    title: TextStyle.lerp(a.title, b.title, t)!,
    titleSmall: TextStyle.lerp(a.titleSmall, b.titleSmall, t)!,
    bodyLarge: TextStyle.lerp(a.bodyLarge, b.bodyLarge, t)!,
    body: TextStyle.lerp(a.body, b.body, t)!,
    bodySmall: TextStyle.lerp(a.bodySmall, b.bodySmall, t)!,
    labelLarge: TextStyle.lerp(a.labelLarge, b.labelLarge, t)!,
    label: TextStyle.lerp(a.label, b.label, t)!,
    caption: TextStyle.lerp(a.caption, b.caption, t)!,
    overline: TextStyle.lerp(a.overline, b.overline, t)!,
    numericLarge: TextStyle.lerp(a.numericLarge, b.numericLarge, t)!,
    numeric: TextStyle.lerp(a.numeric, b.numeric, t)!,
    reading: TextStyle.lerp(a.reading, b.reading, t)!,
  );
}

/// Complete Aurora 3.0 design token extension attached to [ThemeData].
@immutable
class AuroraV3Theme extends ThemeExtension<AuroraV3Theme> {
  const AuroraV3Theme({
    required this.brightness,
    required this.lightweight,
    // Surfaces & borders.
    required this.canvas,
    required this.surface,
    required this.surfaceElevated,
    required this.surfaceSubtle,
    required this.surfaceTinted,
    required this.heroSurface,
    required this.heroSurfaceEnd,
    required this.heroText,
    required this.heroMuted,
    required this.heroAccent,
    required this.heroBorder,
    required this.borderSubtle,
    required this.borderStrong,
    required this.divider,
    required this.scrim,
    required this.focusRing,
    // Text & core interactive actions.
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.actionPrimary,
    required this.onActionPrimary,
    required this.actionSoft,
    required this.actionText,
    // Semantic educational roles.
    required this.learningProgress,
    required this.mastery,
    required this.correct,
    required this.mistake,
    required this.warning,
    required this.aiContent,
    required this.verifiedEvidence,
    required this.simulation,
    // Charts & categorical subject tones.
    required this.chartSeries,
    // Elevation & typography.
    required this.elevation,
    required this.typography,
    required this.cardRadius,
    required this.controlRadius,
  });

  final Brightness brightness;
  final bool lightweight;

  final Color canvas;
  final Color surface;
  final Color surfaceElevated;
  final Color surfaceSubtle;
  final Color surfaceTinted;
  final Color heroSurface;
  final Color heroSurfaceEnd;
  final Color heroText;
  final Color heroMuted;
  final Color heroAccent;
  final Color heroBorder;
  final Color borderSubtle;
  final Color borderStrong;
  final Color divider;
  final Color scrim;
  final Color focusRing;

  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color actionPrimary;
  final Color onActionPrimary;
  final Color actionSoft;
  final Color actionText;

  /// Semantic token roles for educational signals.
  final AuroraSemanticTone learningProgress;
  final AuroraSemanticTone mastery;
  final AuroraSemanticTone correct;
  final AuroraSemanticTone mistake;
  final AuroraSemanticTone warning;
  final AuroraSemanticTone aiContent;
  final AuroraSemanticTone verifiedEvidence;
  final AuroraSemanticTone simulation;

  final List<Color> chartSeries;
  final AuroraElevation elevation;
  final AuroraTypography typography;
  final double cardRadius;
  final double controlRadius;

  bool get isDark => brightness == Brightness.dark;

  static const minTouchTarget = 48.0;
  static const minTextContrast = 4.5;
  static const minBoundaryContrast = 3.0;

  static AuroraV3Theme of(BuildContext context) {
    final ext = Theme.of(context).extension<AuroraV3Theme>();
    if (ext != null) return ext;
    return Theme.of(context).brightness == Brightness.dark
        ? AuroraV3Theme.dark()
        : AuroraV3Theme.light();
  }

  /// Soft Ivory daylight palette: crisp editorial surfaces, deep forest ink,
  /// emerald growth signals, restrained lime mastery accents, violet AI identity.
  factory AuroraV3Theme.light({bool lightweight = false}) {
    const textPrimary = AuroraPalette.deepForest;
    const textSecondary = Color(0xFF3A544B);
    const textTertiary = Color(0xFF4B665D);
    return AuroraV3Theme(
      brightness: Brightness.light,
      lightweight: lightweight,
      canvas: AuroraPalette.softIvory,
      surface: const Color(0xFFFFFFFF),
      surfaceElevated: const Color(0xFFFFFFFF),
      surfaceSubtle: const Color(0xFFEDF2EA),
      surfaceTinted: const Color(0xFFE3EFE8),
      heroSurface: AuroraPalette.deepForest,
      heroSurfaceEnd: const Color(0xFF0E3D34),
      heroText: AuroraPalette.softIvory,
      heroMuted: const Color(0xFFC5DDD5),
      heroAccent: AuroraPalette.lime,
      heroBorder: const Color(0xFF1E4F45),
      borderSubtle: const Color(0xFFD9E3DC),
      borderStrong: const Color(0xFF526E62),
      divider: const Color(0xFFE1E9E2),
      scrim: const Color(0x66092E28),
      focusRing: const Color(0xFF0B6B4D),
      textPrimary: textPrimary,
      textSecondary: textSecondary,
      textTertiary: textTertiary,
      actionPrimary: AuroraPalette.deepForest,
      onActionPrimary: const Color(0xFFFFFFFF),
      actionSoft: const Color(0xFFDDF0E7),
      actionText: const Color(0xFF0A6649),
      learningProgress: const AuroraSemanticTone(
        foreground: Color(0xFF096649),
        accent: AuroraPalette.emerald,
        surface: Color(0xFFE4F6EE),
        border: Color(0xFFB5E4CF),
      ),
      mastery: const AuroraSemanticTone(
        foreground: Color(0xFF385708),
        accent: AuroraPalette.lime,
        surface: Color(0xFFEDF8D7),
        border: Color(0xFFC8E791),
      ),
      correct: const AuroraSemanticTone(
        foreground: Color(0xFF0B6B41),
        accent: AuroraPalette.emerald,
        surface: Color(0xFFE3F7EC),
        border: Color(0xFFB1E6CA),
      ),
      mistake: const AuroraSemanticTone(
        foreground: Color(0xFFB42318),
        accent: Color(0xFFD92D20),
        surface: Color(0xFFFEECEB),
        border: Color(0xFFF7C3BE),
      ),
      warning: const AuroraSemanticTone(
        foreground: Color(0xFF824B08),
        accent: AuroraPalette.amber,
        surface: Color(0xFFFEF4DF),
        border: Color(0xFFF3D59B),
      ),
      aiContent: const AuroraSemanticTone(
        foreground: Color(0xFF543EC4),
        accent: AuroraPalette.violet,
        surface: Color(0xFFF0EDFE),
        border: Color(0xFFD5CEFA),
      ),
      verifiedEvidence: const AuroraSemanticTone(
        foreground: Color(0xFF0C5A50),
        accent: Color(0xFF0F766E),
        surface: Color(0xFFE1F3EF),
        border: Color(0xFFB3DDD4),
      ),
      simulation: const AuroraSemanticTone(
        foreground: Color(0xFF075985),
        accent: Color(0xFF0284C7),
        surface: Color(0xFFE4F2FC),
        border: Color(0xFFB8DCF5),
      ),
      chartSeries: const [
        Color(0xFF0A7A58),
        Color(0xFF6B5CE7),
        Color(0xFFC5841A),
        Color(0xFF0284C7),
        Color(0xFF5E8A1D),
        Color(0xFFB8456A),
      ],
      elevation: lightweight
          ? AuroraElevation.none
          : const AuroraElevation(
              subtle: [
                BoxShadow(
                  color: Color(0x0A092E28),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
              raised: [
                BoxShadow(
                  color: Color(0x10092E28),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ],
              floating: [
                BoxShadow(
                  color: Color(0x18092E28),
                  blurRadius: 24,
                  offset: Offset(0, 10),
                ),
              ],
            ),
      typography: AuroraTypography.forColors(
        primary: textPrimary,
        secondary: textSecondary,
        tertiary: textTertiary,
      ),
      cardRadius: AuroraRadius.lg,
      controlRadius: AuroraRadius.md,
    );
  }

  /// Midnight Canopy dark palette: deep charcoal-forest ground, calm layered stone
  /// cards, luminous emerald/lime/violet signals, zero glare.
  factory AuroraV3Theme.dark({bool lightweight = false}) {
    const textPrimary = Color(0xFFF2F6F2);
    const textSecondary = Color(0xFFB6CAC0);
    const textTertiary = Color(0xFF90A89D);
    return AuroraV3Theme(
      brightness: Brightness.dark,
      lightweight: lightweight,
      canvas: AuroraPalette.midnight,
      surface: const Color(0xFF16221E),
      surfaceElevated: const Color(0xFF1C2B26),
      surfaceSubtle: const Color(0xFF192622),
      surfaceTinted: const Color(0xFF1E322B),
      heroSurface: const Color(0xFF0D332B),
      heroSurfaceEnd: const Color(0xFF144237),
      heroText: const Color(0xFFF4F8F4),
      heroMuted: const Color(0xFFC0D9D0),
      heroAccent: AuroraPalette.lime,
      heroBorder: const Color(0xFF28554A),
      borderSubtle: const Color(0xFF263831),
      borderStrong: const Color(0xFF76998B),
      divider: const Color(0xFF22332C),
      scrim: const Color(0xA6050A08),
      focusRing: AuroraPalette.lime,
      textPrimary: textPrimary,
      textSecondary: textSecondary,
      textTertiary: textTertiary,
      actionPrimary: AuroraPalette.emeraldBright,
      onActionPrimary: const Color(0xFF05241A),
      actionSoft: const Color(0xFF1A3A2F),
      actionText: const Color(0xFF6EE7B7),
      learningProgress: const AuroraSemanticTone(
        foreground: Color(0xFF6EE7B7),
        accent: AuroraPalette.emeraldBright,
        surface: Color(0xFF123026),
        border: Color(0xFF215241),
      ),
      mastery: const AuroraSemanticTone(
        foreground: Color(0xFFCAF288),
        accent: AuroraPalette.lime,
        surface: Color(0xFF203217),
        border: Color(0xFF395628),
      ),
      correct: const AuroraSemanticTone(
        foreground: Color(0xFF74E9A4),
        accent: AuroraPalette.emeraldBright,
        surface: Color(0xFF123122),
        border: Color(0xFF21543B),
      ),
      mistake: const AuroraSemanticTone(
        foreground: Color(0xFFFDA29B),
        accent: Color(0xFFF87171),
        surface: Color(0xFF381C1B),
        border: Color(0xFF5F2F2D),
      ),
      warning: const AuroraSemanticTone(
        foreground: Color(0xFFF8CB77),
        accent: AuroraPalette.amber,
        surface: Color(0xFF332713),
        border: Color(0xFF584421),
      ),
      aiContent: const AuroraSemanticTone(
        foreground: Color(0xFFC0B7FD),
        accent: AuroraPalette.violet,
        surface: Color(0xFF241F42),
        border: Color(0xFF3F3670),
      ),
      verifiedEvidence: const AuroraSemanticTone(
        foreground: Color(0xFF6EE7DA),
        accent: Color(0xFF2DD4BF),
        surface: Color(0xFF12302E),
        border: Color(0xFF21514E),
      ),
      simulation: const AuroraSemanticTone(
        foreground: Color(0xFF7DD3FC),
        accent: Color(0xFF38BDF8),
        surface: Color(0xFF132B3A),
        border: Color(0xFF214A63),
      ),
      chartSeries: const [
        Color(0xFF34D399),
        Color(0xFFA79BF9),
        Color(0xFFF5BE62),
        Color(0xFF7DD3FC),
        Color(0xFFBDEB75),
        Color(0xFFF4A3B5),
      ],
      elevation: lightweight
          ? AuroraElevation.none
          : const AuroraElevation(
              subtle: [
                BoxShadow(
                  color: Color(0x28000000),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
              raised: [
                BoxShadow(
                  color: Color(0x38000000),
                  blurRadius: 18,
                  offset: Offset(0, 6),
                ),
              ],
              floating: [
                BoxShadow(
                  color: Color(0x4C000000),
                  blurRadius: 26,
                  offset: Offset(0, 10),
                ),
              ],
            ),
      typography: AuroraTypography.forColors(
        primary: textPrimary,
        secondary: textSecondary,
        tertiary: textTertiary,
      ),
      cardRadius: AuroraRadius.lg,
      controlRadius: AuroraRadius.md,
    );
  }

  @override
  AuroraV3Theme copyWith({bool? lightweight}) => (isDark
      ? AuroraV3Theme.dark
      : AuroraV3Theme.light)(lightweight: lightweight ?? this.lightweight);

  @override
  AuroraV3Theme lerp(AuroraV3Theme? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    final near = t < 0.5 ? this : other;
    return AuroraV3Theme(
      brightness: near.brightness,
      lightweight: near.lightweight,
      canvas: c(canvas, other.canvas),
      surface: c(surface, other.surface),
      surfaceElevated: c(surfaceElevated, other.surfaceElevated),
      surfaceSubtle: c(surfaceSubtle, other.surfaceSubtle),
      surfaceTinted: c(surfaceTinted, other.surfaceTinted),
      heroSurface: c(heroSurface, other.heroSurface),
      heroSurfaceEnd: c(heroSurfaceEnd, other.heroSurfaceEnd),
      heroText: c(heroText, other.heroText),
      heroMuted: c(heroMuted, other.heroMuted),
      heroAccent: c(heroAccent, other.heroAccent),
      heroBorder: c(heroBorder, other.heroBorder),
      borderSubtle: c(borderSubtle, other.borderSubtle),
      borderStrong: c(borderStrong, other.borderStrong),
      divider: c(divider, other.divider),
      scrim: c(scrim, other.scrim),
      focusRing: c(focusRing, other.focusRing),
      textPrimary: c(textPrimary, other.textPrimary),
      textSecondary: c(textSecondary, other.textSecondary),
      textTertiary: c(textTertiary, other.textTertiary),
      actionPrimary: c(actionPrimary, other.actionPrimary),
      onActionPrimary: c(onActionPrimary, other.onActionPrimary),
      actionSoft: c(actionSoft, other.actionSoft),
      actionText: c(actionText, other.actionText),
      learningProgress: AuroraSemanticTone.lerp(
        learningProgress,
        other.learningProgress,
        t,
      ),
      mastery: AuroraSemanticTone.lerp(mastery, other.mastery, t),
      correct: AuroraSemanticTone.lerp(correct, other.correct, t),
      mistake: AuroraSemanticTone.lerp(mistake, other.mistake, t),
      warning: AuroraSemanticTone.lerp(warning, other.warning, t),
      aiContent: AuroraSemanticTone.lerp(aiContent, other.aiContent, t),
      verifiedEvidence: AuroraSemanticTone.lerp(
        verifiedEvidence,
        other.verifiedEvidence,
        t,
      ),
      simulation: AuroraSemanticTone.lerp(simulation, other.simulation, t),
      chartSeries: [
        for (
          var i = 0;
          i < chartSeries.length && i < other.chartSeries.length;
          i++
        )
          c(chartSeries[i], other.chartSeries[i]),
      ],
      elevation: AuroraElevation.lerp(elevation, other.elevation, t),
      typography: AuroraTypography.lerp(typography, other.typography, t),
      cardRadius: lerpDouble(cardRadius, other.cardRadius, t)!,
      controlRadius: lerpDouble(controlRadius, other.controlRadius, t)!,
    );
  }
}

extension AuroraV3Context on BuildContext {
  AuroraV3Theme get aurora => AuroraV3Theme.of(this);
}
