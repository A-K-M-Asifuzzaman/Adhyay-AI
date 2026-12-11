import 'package:flutter/material.dart';

import 'aurora_tokens.dart';

/// Motion is off when the platform asks for it (reduced motion / "remove animations") and
/// in the lightweight appearance. Content then appears at once and nothing loops.
bool auroraReducedMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) == true ||
    (Theme.of(context).extension<AuroraTokens>()?.lightweight ?? false);

/// Motion visibility is separate from provider lifetime and content authorization.
bool auroraMotionActive(BuildContext context) =>
    !auroraReducedMotion(context) && TickerMode.valuesOf(context).enabled;

enum AuroraMotion {
  feedback,
  navigation,
  spatial,
  sheet,
  arrival,
  progress,
  extended;

  static const themeChange = Duration(milliseconds: 200);
  static const ambientCycle = Duration(milliseconds: 3600);
  static const mapPulse = Duration(milliseconds: 1800);

  Duration duration(BuildContext context) {
    if (!auroraMotionActive(context)) return Duration.zero;
    final tokens = Theme.of(context).extension<AuroraTokens>();
    return switch (this) {
      feedback ||
      navigation => tokens?.motionFast ?? const Duration(milliseconds: 160),
      spatial => const Duration(milliseconds: 220),
      sheet => const Duration(milliseconds: 250),
      arrival ||
      progress => tokens?.motionBase ?? const Duration(milliseconds: 320),
      extended => tokens?.motionSlow ?? const Duration(milliseconds: 560),
    };
  }

  Curve curve(BuildContext context) => switch (this) {
    spatial => Curves.easeOutCubic,
    _ =>
      Theme.of(context).extension<AuroraTokens>()?.ease ?? Curves.easeOutCubic,
  };

  AnimationStyle style(BuildContext context) {
    final time = duration(context);
    if (time == Duration.zero) return AnimationStyle.noAnimation;
    return AnimationStyle(
      duration: time,
      reverseDuration: feedback.duration(context),
      curve: curve(context),
    );
  }
}

double? auroraLoadingValue(BuildContext context) =>
    auroraMotionActive(context) ? null : .4;

/// The learner has asked for large text (about 130% and above): layouts that put text
/// beside a graphic stack them instead, so words are never broken mid-word.
bool auroraLargeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(10) > 13;

/// Entrance: a short fade with a small upward settle, staggered by [index] so a screen
/// assembles top to bottom. Plays once; under reduced motion the child simply appears.
class AuroraReveal extends StatefulWidget {
  const AuroraReveal({super.key, required this.child, this.index = 0});

  final Widget child;
  final int index;

  /// Delay between successive items, and the most any item waits.
  static const stagger = Duration(milliseconds: 45);
  static const maxDelay = Duration(milliseconds: 360);

  @override
  State<AuroraReveal> createState() => _AuroraRevealState();
}

class _AuroraRevealState extends State<AuroraReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entrance;
  Curve _curve = Curves.linear;
  bool _started = false;
  bool _animated = false;

  @override
  void initState() {
    super.initState();
    _entrance = AnimationController(vsync: this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final duration = AuroraMotion.arrival.duration(context);
    if (duration == Duration.zero) {
      _started = true;
      _entrance.value = 1;
    } else if (!_started) {
      _started = true;
      _animated = true;
      final stagger = AuroraReveal.stagger * widget.index;
      final delay = stagger > AuroraReveal.maxDelay
          ? AuroraReveal.maxDelay
          : stagger;
      final total = delay + duration;
      _curve = Interval(
        delay.inMicroseconds / total.inMicroseconds,
        1,
        curve: AuroraMotion.arrival.curve(context),
      );
      _entrance.duration = total;
      _entrance.forward();
    }
  }

  @override
  void dispose() {
    _entrance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_animated) return widget.child;
    return AnimatedBuilder(
      animation: _entrance,
      child: widget.child,
      builder: (context, child) {
        final value = _curve.transform(_entrance.value);
        return Opacity(
          opacity: value,
          alwaysIncludeSemantics: true,
          child: Transform.translate(
            offset: Offset(0, (1 - value) * 14),
            child: child,
          ),
        );
      },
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
