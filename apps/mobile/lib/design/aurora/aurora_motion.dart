import 'package:flutter/material.dart';

import 'aurora_tokens.dart';

/// Motion is off when the platform asks for it (reduced motion / "remove animations") and
/// in the lightweight appearance. Content then appears at once and nothing loops.
bool auroraReducedMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) == true ||
    (Theme.of(context).extension<AuroraTokens>()?.lightweight ?? false);

/// The learner has asked for large text (about 130% and above): layouts that put text
/// beside a graphic stack them instead, so words are never broken mid-word.
bool auroraLargeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(10) > 13;

/// Entrance: a short fade with a small upward settle, staggered by [index] so a screen
/// assembles top to bottom. Plays once; under reduced motion the child simply appears.
class AuroraReveal extends StatelessWidget {
  const AuroraReveal({super.key, required this.child, this.index = 0});

  final Widget child;
  final int index;

  /// Delay between successive items, and the most any item waits.
  static const stagger = Duration(milliseconds: 45);
  static const maxDelay = Duration(milliseconds: 360);

  @override
  Widget build(BuildContext context) {
    if (auroraReducedMotion(context)) return child;
    final t = AuroraTokens.of(context);
    final delay = stagger * index > maxDelay ? maxDelay : stagger * index;
    final total = delay + t.motionBase;
    final start = delay.inMicroseconds / total.inMicroseconds;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: total,
      curve: Interval(start, 1, curve: t.ease),
      child: child,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(0, (1 - v) * 14),
          child: child,
        ),
      ),
    );
  }
}

/// Non-linear text scaling (as Android 14 does): text up to 16 px scales by the learner's
/// full factor, larger text progressively less, so body text reaches 200% while a 34 px
/// heading grows by about half and long words still fit a phone's line.
@immutable
class AuroraTextScaler extends TextScaler {
  const AuroraTextScaler(this.base);

  final TextScaler base;
  static const fullScaleUpTo = 16.0;

  @override
  double scale(double fontSize) {
    final scaled = base.scale(fontSize);
    if (fontSize <= fullScaleUpTo || scaled <= fontSize) return scaled;
    return fontSize + (scaled - fontSize) * (fullScaleUpTo / fontSize);
  }

  @override
  // ignore: deprecated_member_use
  double get textScaleFactor => base.textScaleFactor;

  @override
  bool operator ==(Object other) =>
      other is AuroraTextScaler && other.base == base;

  @override
  int get hashCode => base.hashCode;
}
