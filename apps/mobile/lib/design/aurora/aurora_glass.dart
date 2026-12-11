import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'aurora_motion.dart';
import 'aurora_tokens.dart';

/// A frosted panel: backdrop blur with added saturation, a translucent fill, a rim of light
/// along the top edge, a hairline border and a soft diagonal sheen. Only [raised] panels
/// cast a shadow. In the lightweight appearance there is no BackdropFilter: a near-opaque
/// surface keeps the same contrast without the blur's cost.
///
/// Three treatments give a screen its hierarchy ([level]): **primary** is dense, raised
/// glass for the one surface that leads a screen; **secondary** is ordinary glass for
/// grouped content; **tertiary** has no blur at all, only a faint wash and a hairline, for
/// the many quiet rows that would otherwise turn a screen into a wall of glass. [frosted]
/// false keeps the look but skips the blur (for glass over a plain ground, where blurring
/// changes nothing but costs a pass).
class AuroraGlassPanel extends StatelessWidget {
  const AuroraGlassPanel({
    super.key,
    required this.child,
    this.padding,
    this.radius,
    this.strong = false,
    this.raised = false,
    this.tint,
    this.level,
    this.frosted = true,
  });

  /// Overrides [strong] and [raised] when given.
  final AuroraSurface? level;
  final bool frosted;

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double? radius;

  /// Denser glass, for content that carries reading text.
  final bool strong;
  final bool raised;

  /// An optional colour wash over the fill (e.g. a subject's colour).
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final t = AuroraTokens.of(context);
    final r = BorderRadius.circular(radius ?? t.radiusLg);
    final strong = switch (level) {
      AuroraSurface.primary => true,
      AuroraSurface.secondary || AuroraSurface.tertiary => false,
      null => this.strong,
    };
    final raised = switch (level) {
      AuroraSurface.primary => true,
      AuroraSurface.secondary || AuroraSurface.tertiary => false,
      null => this.raised,
    };
    final tertiary = level == AuroraSurface.tertiary;
    final blur = t.blurs && frosted && !tertiary;
    var fill = tertiary
        ? t.ink.withValues(alpha: t.dark ? 0.04 : 0.03)
        : t.blurs
        ? (strong ? t.glassFillStrong : t.glassFill)
        : t.glassSolid;
    if (tint != null) {
      fill = Color.alphaBlend(tint!.withValues(alpha: 0.10), fill);
    }
    Widget surface = CustomPaint(
      foregroundPainter: _RimPainter(
        r,
        tertiary ? t.rim.withValues(alpha: 0) : t.rim,
        t.hairline,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(color: fill, borderRadius: r),
        position: DecorationPosition.background,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: tertiary ? null : t.sheen,
            borderRadius: r,
          ),
          child: Padding(
            padding: padding ?? EdgeInsets.all(t.space[4]),
            child: child,
          ),
        ),
      ),
    );
    if (blur) {
      surface = BackdropFilter(
        filter: ui.ImageFilter.compose(
          outer: ui.ImageFilter.blur(
            sigmaX: t.blurSigma,
            sigmaY: t.blurSigma,
            tileMode: TileMode.mirror,
          ),
          inner: ColorFilter.matrix(_saturation(t.blurSaturation)),
        ),
        child: surface,
      );
    }
    // Only raised glass casts a shadow: resting panels are defined by their rim and
    // hairline, which keeps translucent glass clean (a shadow shows through it).
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: raised ? t.shadowRaised : null,
      ),
      child: ClipRRect(borderRadius: r, child: surface),
    );
  }
}

List<double> _saturation(double s) {
  const lr = 0.2126, lg = 0.7152, lb = 0.0722;
  final i = 1 - s;
  return [
    lr * i + s, lg * i, lb * i, 0, 0, //
    lr * i, lg * i + s, lb * i, 0, 0,
    lr * i, lg * i, lb * i + s, 0, 0,
    0, 0, 0, 1, 0,
  ];
}

/// The hairline all round, and a brighter rim along the top edge that fades by mid-height.
class _RimPainter extends CustomPainter {
  _RimPainter(this.radius, this.rim, this.hairline);

  final BorderRadius radius;
  final Color rim, hairline;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = radius.toRRect(Offset.zero & size).deflate(0.5);
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = hairline,
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.center,
          colors: [rim, rim.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_RimPainter old) =>
      old.rim != rim || old.hairline != hairline || old.radius != radius;
}

/// Focus, hover, press and keyboard activation for every Aurora control: Enter and Space
/// activate, focus shows a ring, a press scales the control down slightly (not under
/// reduced motion), and a disabled control is skipped by focus traversal.
class AuroraPressable extends StatefulWidget {
  const AuroraPressable({
    super.key,
    required this.onPressed,
    required this.builder,
    required this.radius,
    this.semanticLabel,
    this.selected,
    this.button = true,
  });

  final VoidCallback? onPressed;
  final Widget Function(BuildContext context, Set<WidgetState> states) builder;
  final BorderRadius radius;
  final String? semanticLabel;
  final bool? selected;
  final bool button;

  @override
  State<AuroraPressable> createState() => _AuroraPressableState();
}

class _AuroraPressableState extends State<AuroraPressable> {
  bool _pressed = false, _hovered = false, _focused = false;

  bool get _enabled => widget.onPressed != null;

  void _activate() {
    if (!_enabled) return;
    HapticFeedback.selectionClick();
    widget.onPressed!();
  }

  @override
  Widget build(BuildContext context) {
    final t = AuroraTokens.of(context);
    final states = <WidgetState>{
      if (!_enabled) WidgetState.disabled,
      if (_pressed) WidgetState.pressed,
      if (_hovered) WidgetState.hovered,
      if (_focused) WidgetState.focused,
      if (widget.selected ?? false) WidgetState.selected,
    };
    final duration = AuroraMotion.feedback.duration(context);
    return Semantics(
      button: widget.button,
      enabled: _enabled,
      selected: widget.selected,
      label: widget.semanticLabel,
      excludeSemantics: widget.semanticLabel != null,
      child: FocusableActionDetector(
        enabled: _enabled,
        mouseCursor: _enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _activate();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: _enabled ? (_) => setState(() => _pressed = true) : null,
          onTapCancel: () => setState(() => _pressed = false),
          onTapUp: (_) => setState(() => _pressed = false),
          onTap: _enabled ? _activate : null,
          child: AnimatedScale(
            scale: _pressed && duration != Duration.zero ? 0.97 : 1,
            duration: duration,
            curve: AuroraMotion.feedback.curve(context),
            child: AnimatedOpacity(
              opacity: _enabled ? 1 : 0.45,
              duration: duration,
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: widget.radius,
                  border: _focused
                      ? Border.all(color: t.focusRing, width: 2)
                      : null,
                ),
                child: widget.builder(context, states),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Card hierarchy: see [AuroraGlassPanel.level].
enum AuroraSurface { primary, secondary, tertiary }

enum AuroraButtonKind { primary, glass, quiet }

/// The main action control. Primary is a solid accent; glass sits on the backdrop; quiet is
/// text only. While [loading] it shows progress and ignores presses, and says so.
class AuroraGlassButton extends StatelessWidget {
  const AuroraGlassButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.kind = AuroraButtonKind.primary,
    this.loading = false,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final AuroraButtonKind kind;
  final bool loading, expand;

  @override
  Widget build(BuildContext context) {
    final t = AuroraTokens.of(context);
    final radius = BorderRadius.circular(
      t.concept == AuroraConcept.obsidian ? t.radiusSm : 999,
    );
    final fg = switch (kind) {
      AuroraButtonKind.primary => t.onAccent,
      _ => t.ink,
    };
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (loading)
          SizedBox.square(
            dimension: 16,
            // A still arc under reduced motion; the label says "in progress".
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: fg,
              value: auroraReducedMotion(context) ? 0.7 : null,
            ),
          )
        else if (icon != null)
          Icon(icon, size: AuroraTokens.iconSm, color: fg),
        if (loading || icon != null) SizedBox(width: t.space[2]),
        Flexible(
          child: Text(
            label,
            style: t.label.copyWith(
              color: fg,
              letterSpacing: 0.2,
              fontSize: 14,
            ),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
    return AuroraPressable(
      onPressed: loading ? null : onPressed,
      radius: radius,
      semanticLabel: loading ? '$label, in progress' : label,
      builder: (context, states) {
        final padding = EdgeInsets.symmetric(
          horizontal: t.space[5],
          vertical: 12,
        );
        final body = ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AuroraTokens.minTouch),
          child: Padding(
            padding: padding,
            child: Center(widthFactor: 1, child: content),
          ),
        );
        return switch (kind) {
          AuroraButtonKind.primary => DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              color: states.contains(WidgetState.hovered)
                  ? Color.lerp(t.accent, t.ink, 0.08)
                  : t.accent,
              boxShadow: [
                BoxShadow(
                  color: t.accent.withValues(alpha: 0.35),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                  spreadRadius: -6,
                ),
              ],
            ),
            child: body,
          ),
          AuroraButtonKind.glass => AuroraGlassPanel(
            radius: radius.topLeft.x,
            padding: EdgeInsets.zero,
            child: body,
          ),
          AuroraButtonKind.quiet => body,
        };
      },
    );
  }
}

/// A round (or, in Obsidian, rounded-square) icon control. [tooltip] is required: it is the
/// control's accessible name.
class AuroraIconButton extends StatelessWidget {
  const AuroraIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.selected = false,
    this.badge = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool selected, badge;

  @override
  Widget build(BuildContext context) {
    final t = AuroraTokens.of(context);
    final radius = BorderRadius.circular(
      t.concept == AuroraConcept.obsidian ? t.radiusMd : 999,
    );
    return Tooltip(
      message: tooltip,
      child: AuroraPressable(
        onPressed: onPressed,
        radius: radius,
        semanticLabel: tooltip,
        selected: selected,
        builder: (context, states) => SizedBox.square(
          dimension: AuroraTokens.minTouch,
          child: AuroraGlassPanel(
            radius: radius.topLeft.x,
            padding: EdgeInsets.zero,
            tint: selected ? t.accent : null,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  icon,
                  size: AuroraTokens.iconMd,
                  color: selected ? t.accent : t.ink,
                ),
                if (badge)
                  Positioned(
                    top: 12,
                    right: 12,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: t.highlight,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
