import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import 'aurora_motion.dart';
import 'aurora_v3_tokens.dart';

/// Aurora 3.0 motion tokens and spring physics presets.
/// Every primitive collapses immediately to its settled state under reduced motion
/// or lightweight appearance, and never blocks or delays user input.
abstract final class AuroraV3Motion {
  static const instant = Duration(milliseconds: 90);
  static const fast = Duration(milliseconds: 150);
  static const standard = Duration(milliseconds: 240);
  static const emphasize = Duration(milliseconds: 340);
  static const progress = Duration(milliseconds: 520);
  static const shimmer = Duration(milliseconds: 1400);

  /// Standard deceleration curve (Linear/Apple-inspired crisp settle).
  static const Curve easeOut = Cubic(0.22, 1, 0.36, 1);

  /// Emphasized spatial curve for sheets, cards, and expandable educational blocks.
  static const Curve easeSpatial = Cubic(0.2, 0, 0, 1);

  /// Spring descriptions for true physics-based motion.
  static const springSnappy = SpringDescription(
    mass: 1,
    stiffness: 420,
    damping: 32,
  );

  static const springGentle = SpringDescription(
    mass: 1,
    stiffness: 240,
    damping: 26,
  );

  static const springCelebration = SpringDescription(
    mass: 1,
    stiffness: 320,
    damping: 18,
  );

  /// Resolves [base] to [Duration.zero] when motion is disabled or the branch is hidden.
  static Duration resolve(BuildContext context, Duration base) =>
      auroraMotionActive(context) ? base : Duration.zero;
}

/// Centralized, platform-safe haptic feedback cues.
enum AuroraHapticKind { selection, light, medium, success, warning }

abstract final class AuroraHaptics {
  static void trigger(AuroraHapticKind kind) {
    switch (kind) {
      case AuroraHapticKind.selection:
        HapticFeedback.selectionClick();
      case AuroraHapticKind.light:
        HapticFeedback.lightImpact();
      case AuroraHapticKind.medium:
        HapticFeedback.mediumImpact();
      case AuroraHapticKind.success:
        HapticFeedback.lightImpact();
      case AuroraHapticKind.warning:
        HapticFeedback.heavyImpact();
    }
  }
}

/// 1. Staggered entrance: crisp fade + short upward settle that plays once per mount.
/// Interactive children remain immediately tappable; reduced motion settles instantaneously.
class AuroraStaggeredEntrance extends StatefulWidget {
  const AuroraStaggeredEntrance({
    super.key,
    required this.child,
    this.index = 0,
    this.offsetY = 12,
    this.stepDelay = const Duration(milliseconds: 40),
    this.maxDelay = const Duration(milliseconds: 280),
  });

  final Widget child;
  final int index;
  final double offsetY;
  final Duration stepDelay;
  final Duration maxDelay;

  @override
  State<AuroraStaggeredEntrance> createState() =>
      _AuroraStaggeredEntranceState();
}

class _AuroraStaggeredEntranceState extends State<AuroraStaggeredEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Curve _curve = Curves.linear;
  bool _initialized = false;
  bool _animating = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final duration = AuroraV3Motion.resolve(context, AuroraV3Motion.standard);
    if (duration == Duration.zero) {
      _initialized = true;
      _controller.value = 1;
      return;
    }
    if (!_initialized) {
      _initialized = true;
      _animating = true;
      final rawDelay = widget.stepDelay * widget.index;
      final delay = rawDelay > widget.maxDelay ? widget.maxDelay : rawDelay;
      final total = delay + duration;
      _curve = Interval(
        delay.inMicroseconds / total.inMicroseconds,
        1,
        curve: AuroraV3Motion.easeOut,
      );
      _controller.duration = total;
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_animating) return widget.child;
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = _curve.transform(_controller.value);
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          alwaysIncludeSemantics: true,
          child: Transform.translate(
            offset: Offset(0, (1 - t) * widget.offsetY),
            child: child,
          ),
        );
      },
    );
  }
}

/// 2. True physics-based spring transition for tactile reveals, selection states, and
/// micro-celebrations. Collapses immediately under reduced motion.
class AuroraSpringTransition extends StatefulWidget {
  const AuroraSpringTransition({
    super.key,
    required this.child,
    this.active = true,
    this.beginScale = 0.94,
    this.endScale = 1.0,
    this.spring = AuroraV3Motion.springSnappy,
  });

  final Widget child;
  final bool active;
  final double beginScale;
  final double endScale;
  final SpringDescription spring;

  @override
  State<AuroraSpringTransition> createState() => _AuroraSpringTransitionState();
}

class _AuroraSpringTransitionState extends State<AuroraSpringTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController.unbounded(
      vsync: this,
      value: widget.active ? widget.endScale : widget.beginScale,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!auroraMotionActive(context)) {
      _controller.value = widget.active ? widget.endScale : widget.beginScale;
    }
  }

  @override
  void didUpdateWidget(AuroraSpringTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active == widget.active &&
        oldWidget.endScale == widget.endScale &&
        oldWidget.beginScale == widget.beginScale) {
      return;
    }
    final target = widget.active ? widget.endScale : widget.beginScale;
    if (!auroraMotionActive(context)) {
      _controller.value = target;
      return;
    }
    final sim = SpringSimulation(widget.spring, _controller.value, target, 0);
    _controller.animateWith(sim);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) => Transform.scale(
        scale: _controller.value.clamp(0.85, 1.15),
        child: child,
      ),
    );
  }
}

/// 3. Shared-element transition wrapper with clean rounded-rect flight shuttle.
/// Disables hero flight animations when reduced motion is active.
class AuroraHeroTransition extends StatelessWidget {
  const AuroraHeroTransition({
    super.key,
    required this.tag,
    required this.child,
    this.radius = AuroraRadius.lg,
  });

  final Object tag;
  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    if (auroraReducedMotion(context)) return child;
    return Hero(
      tag: tag,
      flightShuttleBuilder:
          (context, animation, direction, fromContext, toContext) {
            return Material(
              type: MaterialType.transparency,
              borderRadius: BorderRadius.circular(radius),
              clipBehavior: Clip.antiAlias,
              child: toContext.widget,
            );
          },
      child: child,
    );
  }
}

/// 4. Smoothly animated scalar progress interpolator (0.0–1.0).
class AuroraAnimatedProgress extends StatelessWidget {
  const AuroraAnimatedProgress({
    super.key,
    required this.value,
    required this.builder,
    this.duration = AuroraV3Motion.progress,
    this.curve = AuroraV3Motion.easeOut,
  });

  final double value;
  final Widget Function(BuildContext context, double animatedValue) builder;
  final Duration duration;
  final Curve curve;

  @override
  Widget build(BuildContext context) {
    final target = value.clamp(0.0, 1.0);
    final resolved = AuroraV3Motion.resolve(context, duration);
    if (resolved == Duration.zero) {
      return builder(context, target);
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: target),
      duration: resolved,
      curve: curve,
      builder: (context, v, _) => builder(context, v),
    );
  }
}

/// 5. Interactive card feedback wrapper: crisp press-scale, subtle hover highlight,
/// visible keyboard focus ring, and optional haptic feedback. Never delays taps.
class AuroraInteractiveCard extends StatefulWidget {
  const AuroraInteractiveCard({
    super.key,
    required this.child,
    this.onTap,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(AuroraRadius.lg),
    ),
    this.semanticLabel,
    this.selected,
    this.haptic = AuroraHapticKind.selection,
    this.pressedScale = 0.985,
  });

  final Widget child;
  final VoidCallback? onTap;
  final BorderRadius borderRadius;
  final String? semanticLabel;
  final bool? selected;
  final AuroraHapticKind? haptic;
  final double pressedScale;

  @override
  State<AuroraInteractiveCard> createState() => _AuroraInteractiveCardState();
}

class _AuroraInteractiveCardState extends State<AuroraInteractiveCard> {
  bool _pressed = false;
  bool _hovered = false;
  bool _focused = false;

  bool get _enabled => widget.onTap != null;

  void _trigger() {
    if (!_enabled) return;
    if (widget.haptic != null) AuroraHaptics.trigger(widget.haptic!);
    widget.onTap!();
  }

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final duration = AuroraV3Motion.resolve(context, AuroraV3Motion.fast);
    final child = AnimatedScale(
      scale: _pressed && duration != Duration.zero ? widget.pressedScale : 1.0,
      duration: duration,
      curve: AuroraV3Motion.easeOut,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: widget.borderRadius,
          border: _focused
              ? Border.all(color: v3.focusRing, width: 2)
              : (_hovered && _enabled
                    ? Border.all(
                        color: v3.borderStrong.withValues(alpha: 0.45),
                        width: 1,
                      )
                    : null),
        ),
        child: widget.child,
      ),
    );
    if (!_enabled) {
      return Semantics(
        container: true,
        label: widget.semanticLabel,
        child: child,
      );
    }
    return Semantics(
      container: true,
      button: true,
      enabled: true,
      selected: widget.selected,
      label: widget.semanticLabel,
      onTap: _trigger,
      excludeSemantics: widget.semanticLabel != null,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _trigger();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: _trigger,
          child: child,
        ),
      ),
    );
  }
}

/// 6. Tactile button feedback wrapper with spring scale and haptics.
class AuroraHapticButton extends StatelessWidget {
  const AuroraHapticButton({
    super.key,
    required this.child,
    required this.onPressed,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(AuroraRadius.pill),
    ),
    this.semanticLabel,
    this.haptic = AuroraHapticKind.light,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final BorderRadius borderRadius;
  final String? semanticLabel;
  final AuroraHapticKind haptic;

  @override
  Widget build(BuildContext context) {
    return AuroraInteractiveCard(
      onTap: onPressed,
      borderRadius: borderRadius,
      semanticLabel: semanticLabel,
      haptic: haptic,
      pressedScale: 0.97,
      child: Opacity(opacity: onPressed == null ? 0.5 : 1.0, child: child),
    );
  }
}

/// 7. Clean shared-axis vertical fade page transition respecting reduced motion.
PageRouteBuilder<T> auroraPageRoute<T>({
  required WidgetBuilder builder,
  RouteSettings? settings,
}) {
  return PageRouteBuilder<T>(
    settings: settings,
    transitionDuration: AuroraV3Motion.standard,
    reverseTransitionDuration: AuroraV3Motion.fast,
    pageBuilder: (context, animation, secondaryAnimation) => builder(context),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (!auroraMotionActive(context)) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: AuroraV3Motion.easeOut,
        reverseCurve: Curves.easeIn,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.03),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// 8. Smooth loading skeleton shimmer that renders a calm, static placeholder under
/// reduced motion or lightweight appearance (zero running tickers).
class AuroraShimmerSkeleton extends StatefulWidget {
  const AuroraShimmerSkeleton({
    super.key,
    this.width = double.infinity,
    this.height = 16,
    this.radius = AuroraRadius.sm,
  });

  final double width;
  final double height;
  final double radius;

  @override
  State<AuroraShimmerSkeleton> createState() => _AuroraShimmerSkeletonState();
}

class _AuroraShimmerSkeletonState extends State<AuroraShimmerSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _active = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AuroraV3Motion.shimmer,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active = auroraMotionActive(context);
    if (active == _active) return;
    _active = active;
    if (active) {
      _controller.repeat(reverse: true);
    } else {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final base = v3.surfaceSubtle;
    final highlight = Color.lerp(
      v3.surfaceSubtle,
      v3.isDark ? v3.borderSubtle : v3.surface,
      0.65,
    )!;
    if (!_active) {
      return ExcludeSemantics(
        child: Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: base,
            borderRadius: BorderRadius.circular(widget.radius),
          ),
        ),
      );
    }
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = Curves.easeInOut.transform(_controller.value);
            return Container(
              width: widget.width,
              height: widget.height,
              decoration: BoxDecoration(
                color: Color.lerp(base, highlight, t),
                borderRadius: BorderRadius.circular(widget.radius),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// 9. Expandable educational block for hints, step-by-step derivations, and source excerpts.
class AuroraExpandable extends StatelessWidget {
  const AuroraExpandable({
    super.key,
    required this.expanded,
    required this.header,
    required this.body,
    required this.onToggle,
    this.semanticLabel,
  });

  final bool expanded;
  final Widget header;
  final Widget body;
  final VoidCallback onToggle;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final duration = AuroraV3Motion.resolve(context, AuroraV3Motion.standard);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          expanded: expanded,
          label: semanticLabel,
          child: InkWell(
            borderRadius: BorderRadius.circular(AuroraRadius.md),
            onTap: () {
              AuroraHaptics.trigger(AuroraHapticKind.selection);
              onToggle();
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AuroraV3Theme.minTouchTarget,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AuroraSpace.xs,
                  vertical: AuroraSpace.xs,
                ),
                child: Row(
                  children: [
                    Expanded(child: header),
                    const SizedBox(width: AuroraSpace.xs),
                    AnimatedRotation(
                      turns: expanded ? 0.5 : 0,
                      duration: duration,
                      curve: AuroraV3Motion.easeSpatial,
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: v3.textSecondary,
                        size: AuroraIconSize.md,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (duration == Duration.zero)
          if (expanded)
            Padding(
              padding: const EdgeInsets.only(top: AuroraSpace.xs),
              child: body,
            )
          else
            const SizedBox.shrink()
        else
          AnimatedSize(
            duration: duration,
            curve: AuroraV3Motion.easeSpatial,
            alignment: Alignment.topCenter,
            child: expanded
                ? Padding(
                    padding: const EdgeInsets.only(top: AuroraSpace.xs),
                    child: body,
                  )
                : const SizedBox.shrink(),
          ),
      ],
    );
  }
}

/// 10. Subtle celebratory success pulse for quiz milestones and mastery achievements.
/// Plays once when [celebrate] transitions to true; static clean badge under reduced motion.
class AuroraSuccessPulse extends StatefulWidget {
  const AuroraSuccessPulse({
    super.key,
    required this.child,
    this.celebrate = false,
    this.color,
  });

  final Widget child;
  final bool celebrate;
  final Color? color;

  @override
  State<AuroraSuccessPulse> createState() => _AuroraSuccessPulseState();
}

class _AuroraSuccessPulseState extends State<AuroraSuccessPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AuroraV3Motion.emphasize,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.celebrate && auroraMotionActive(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(AuroraSuccessPulse oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.celebrate && !oldWidget.celebrate) {
      AuroraHaptics.trigger(AuroraHapticKind.success);
      if (auroraMotionActive(context)) {
        _controller.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final ringColor = widget.color ?? v3.correct.accent;
    if (!auroraMotionActive(context)) return widget.child;
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = _controller.value;
        final scale = 1.0 + math.sin(t * math.pi) * 0.06;
        final ringAlpha = t > 0 && t < 1 ? (1 - t) * 0.35 : 0.0;
        return Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            if (ringAlpha > 0)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AuroraRadius.xl),
                      border: Border.all(
                        color: ringColor.withValues(alpha: ringAlpha),
                        width: 2 + t * 3,
                      ),
                    ),
                  ),
                ),
              ),
            Transform.scale(scale: scale, child: child),
          ],
        );
      },
    );
  }
}

/// 11. Stateful branch deck for tabbed shell navigation: keeps every branch subtree
/// mounted (preserving scroll offsets, reader positions, and drafts) while playing a
/// calm fade + subtle settle when switching tabs. Collapses to an instant IndexedStack
/// under reduced motion or lightweight appearance.
class AuroraBranchDeck extends StatefulWidget {
  const AuroraBranchDeck({
    super.key,
    required this.currentIndex,
    required this.children,
  });

  final int currentIndex;
  final List<Widget> children;

  @override
  State<AuroraBranchDeck> createState() => _AuroraBranchDeckState();
}

class _AuroraBranchDeckState extends State<AuroraBranchDeck>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, value: 1);
  }

  @override
  void didUpdateWidget(AuroraBranchDeck oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex == widget.currentIndex) return;
    final duration = AuroraV3Motion.resolve(context, AuroraV3Motion.fast);
    if (duration == Duration.zero) {
      _controller.value = 1;
    } else {
      _controller
        ..duration = duration
        ..forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final stack = IndexedStack(
      index: widget.currentIndex,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          TickerMode(
            enabled: i == widget.currentIndex,
            child: widget.children[i],
          ),
      ],
    );
    if (!auroraMotionActive(context)) return stack;
    return AnimatedBuilder(
      animation: _controller,
      child: stack,
      builder: (context, child) {
        final t = AuroraV3Motion.easeOut.transform(_controller.value);
        return Opacity(
          opacity: (0.72 + 0.28 * t).clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, (1 - t) * 5),
            child: child,
          ),
        );
      },
    );
  }
}
