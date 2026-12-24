import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import '../../design/aurora/aurora_concepts.dart';
import '../../design/aurora/aurora_motion.dart';
import '../../design/aurora/aurora_tokens.dart';
import '../../design/aurora/aurora_v3_tokens.dart';
import 'palette.dart';

/// Spacing scale on a 4px base.
abstract final class Space {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;

  /// Horizontal inset for phone layouts.
  static const gutter = 20.0;

  /// Reading measure: content never stretches wider than this on tablets.
  static const maxContentWidth = 720.0;
}

/// Layout breakpoints, measured on the width a screen actually has (after the nav rail).
abstract final class Breakpoints {
  /// Narrower than this is a phone: toolbars keep the main actions and put the rest in a menu.
  static const phone = 600.0;

  /// Two columns: a main column and an aside, or reading beside the original page.
  static const wide = 840.0;

  /// Main and aside column widths in a wide layout.
  static const mainColumn = 640.0;
  static const asideColumn = 360.0;
}

abstract final class Radii {
  static const card = 22.0;
  static const control = 16.0;
}

List<BoxShadow> surfaceShadow(BuildContext context) {
  final tokens = Theme.of(context).extension<AuroraTokens>();
  return tokens == null || tokens.lightweight ? const [] : tokens.shadow;
}

/// Gentle motion that collapses to zero when the OS asks for reduced motion.
Duration motion(
  BuildContext context, [
  Duration base = const Duration(milliseconds: 200),
]) => auroraReducedMotion(context) ? Duration.zero : base;

/// Inter for Latin script with Noto Sans Bengali as fallback, so mixed
/// Bangla/English text renders each script in its own designed face.
/// Both are variable fonts: weight is set on the `wght` axis explicitly.
TextStyle _style(double size, double height, FontWeight weight, Color color) =>
    TextStyle(
      fontFamily: 'Inter',
      fontFamilyFallback: const ['NotoSansBengali'],
      fontSize: size,
      height: height,
      fontWeight: weight,
      fontVariations: [FontVariation.weight(weight.value.toDouble())],
      color: color,
      letterSpacing: 0,
    );

/// Display face: Anek Bangla, a variable Bangla + Latin family (weight and width axes),
/// Weight is applied on the `wght` axis explicitly.
TextStyle _display(
  double size,
  double height,
  Color color, {
  FontWeight weight = FontWeight.w600,
}) => TextStyle(
  fontFamily: 'AnekBangla',
  fontFamilyFallback: const ['Inter', 'NotoSansBengali'],
  fontSize: size,
  height: height,
  fontWeight: weight,
  fontVariations: [FontVariation.weight(weight.value.toDouble())],
  color: color,
  letterSpacing: 0,
);

/// Textbook passages keep a book face: Tiro Bangla ships one regular weight.
TextStyle _book(double size, double height, Color color) => TextStyle(
  fontFamily: 'TiroBangla',
  fontFamilyFallback: const ['Inter', 'NotoSansBengali'],
  fontSize: size,
  height: height,
  fontWeight: FontWeight.w400,
  color: color,
  letterSpacing: 0,
);

/// A choice chip's label: on-action text when it is the selected (filled) chip.
TextStyle chipLabel(BuildContext context, bool selected) {
  final p = Theme.of(context).extension<AdhyayPalette>()!;
  return Theme.of(context).textTheme.labelLarge!.copyWith(
    color: selected ? p.onAction : p.textPrimary,
  );
}

/// Display and headline text keep the operating system's scaler (and its curve) up to 1.5×;
/// beyond that they stop growing so a 30px heading does not fill a phone at 200%.
/// Body, reading text, labels and controls always take the full system factor.
TextScaler headingScaler(BuildContext context) =>
    MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5);

/// Long-form textbook reading: Tiro Bangla at 19/1.75 keeps conjuncts and matras clear.
/// It scales with the operating-system text size like every other style.
TextStyle readingStyle(AdhyayPalette p) => _book(19, 1.75, p.textPrimary);

TextTheme _textTheme(AdhyayPalette p) {
  final primary = p.textPrimary;
  final secondary = p.textSecondary;
  return TextTheme(
    displaySmall: _display(34, 1.15, primary),
    headlineMedium: _display(30, 1.2, primary),
    headlineSmall: _display(24, 1.25, primary),
    titleLarge: _display(21, 1.3, primary, weight: FontWeight.w700),
    titleMedium: _style(16, 1.5, FontWeight.w600, primary),
    titleSmall: _style(14, 1.43, FontWeight.w600, primary),
    // Reading text: 17px at 1.6 line-height suits Bangla conjuncts and long passages.
    bodyLarge: _style(17, 1.6, FontWeight.w400, primary),
    bodyMedium: _style(15, 1.55, FontWeight.w400, secondary),
    bodySmall: _style(13, 1.5, FontWeight.w400, secondary),
    labelLarge: _style(15, 1.33, FontWeight.w700, primary),
    labelMedium: _style(13, 1.38, FontWeight.w500, secondary),
    labelSmall: _style(12, 1.33, FontWeight.w500, secondary),
  );
}

ThemeData buildTheme(Brightness brightness, {bool lightweight = false}) {
  final tokens = auroraTokens(
    AuroraConcept.forest,
    brightness,
    lightweight: lightweight,
  );
  final auroraV3 = brightness == Brightness.dark
      ? AuroraV3Theme.dark(lightweight: lightweight)
      : AuroraV3Theme.light(lightweight: lightweight);
  final p = AdhyayPalette.fromForest(tokens);
  final text = _textTheme(p);
  final scheme = ColorScheme(
    brightness: brightness,
    primary: p.action,
    onPrimary: p.onAction,
    primaryContainer: p.actionSoft,
    onPrimaryContainer: p.textPrimary,
    secondary: p.accent,
    onSecondary: p.onAccent,
    error: p.danger,
    onError: p.surface,
    surface: p.surface,
    onSurface: p.textPrimary,
    onSurfaceVariant: p.textSecondary,
    surfaceContainerLowest: p.surface,
    surfaceContainerLow: p.surface,
    surfaceContainer: p.surfaceMuted,
    surfaceContainerHigh: p.surfaceMuted,
    surfaceContainerHighest: p.surfaceMuted,
    outline: p.outlineStrong,
    outlineVariant: p.border,
  );
  const pill = StadiumBorder();
  OutlineInputBorder outline(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.control),
        borderSide: BorderSide(color: color, width: width),
      );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.canvas,
    canvasColor: p.canvas,
    textTheme: text,
    fontFamily: 'Inter',
    extensions: [p, tokens, auroraV3],
    materialTapTargetSize: MaterialTapTargetSize.padded,
    visualDensity: VisualDensity.standard,
    dividerTheme: DividerThemeData(color: p.border, thickness: 1, space: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: p.canvas,
      foregroundColor: p.textPrimary,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: p.action,
      indicatorShape: const StadiumBorder(),
      height: 72,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => text.labelMedium!.copyWith(
          color: states.contains(WidgetState.selected)
              ? p.textPrimary
              : p.textSecondary,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w600
              : FontWeight.w500,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? p.onAction
              : p.textSecondary,
          size: 24,
        ),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: p.surface,
      indicatorColor: p.action,
      indicatorShape: const StadiumBorder(),
      selectedIconTheme: IconThemeData(color: p.onAction),
      unselectedIconTheme: IconThemeData(color: p.textSecondary),
      selectedLabelTextStyle: text.labelMedium!.copyWith(
        color: p.textPrimary,
        fontWeight: FontWeight.w600,
      ),
      unselectedLabelTextStyle: text.labelMedium,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        shape: pill,
        textStyle: text.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 52),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        shape: pill,
        textStyle: text.labelLarge,
        foregroundColor: p.textPrimary,
        backgroundColor: p.surface,
        side: BorderSide(color: p.outlineStrong, width: 1.5),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: pill,
        textStyle: text.labelLarge,
        foregroundColor: p.actionInk,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        minimumSize: const Size(48, 48),
        selectedBackgroundColor: p.action,
        selectedForegroundColor: p.onAction,
        foregroundColor: p.textSecondary,
        side: BorderSide(color: p.outlineStrong, width: 1.5),
        textStyle: text.labelLarge,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: Space.lg,
        vertical: 14,
      ),
      labelStyle: text.bodyMedium,
      hintStyle: text.bodyMedium,
      helperStyle: text.bodySmall,
      errorStyle: text.bodySmall!.copyWith(color: p.danger),
      border: outline(p.outlineStrong, 1.5),
      enabledBorder: outline(p.outlineStrong, 1.5),
      focusedBorder: outline(p.action, 2.5),
      errorBorder: outline(p.danger),
      focusedErrorBorder: outline(p.danger, 2),
      disabledBorder: outline(p.border),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: p.action,
      linearTrackColor: p.surfaceMuted,
      circularTrackColor: p.surfaceMuted,
      linearMinHeight: 8,
      borderRadius: BorderRadius.circular(8),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: p.surface,
      selectedColor: p.action,
      checkmarkColor: p.onAction,
      side: BorderSide(color: p.outlineStrong, width: 1.5),
      shape: const StadiumBorder(),
      labelStyle: text.labelLarge,
      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 10),
      // Label colour follows selection: on-action text on the filled chip.
      color: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? p.action : p.surface,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.card),
        side: BorderSide(color: p.border),
      ),
      titleTextStyle: text.titleLarge,
      contentTextStyle: text.bodyLarge,
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? p.action : p.outlineStrong,
      ),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: p.textSecondary,
      textColor: p.textPrimary,
      titleTextStyle: text.titleMedium,
      subtitleTextStyle: text.bodyMedium,
      minVerticalPadding: Space.md,
      contentPadding: const EdgeInsets.symmetric(horizontal: Space.lg),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      },
    ),
  );
}
