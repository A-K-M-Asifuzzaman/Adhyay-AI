import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'aurora_data.dart';
import 'aurora_glass.dart';
import 'aurora_motion.dart';
import 'aurora_tokens.dart';

/// A subject with its progress. One tappable unit, read as "Science, 62% complete".
class AuroraSubjectCard extends StatelessWidget {
  const AuroraSubjectCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.progress,
    required this.color,
    this.onTap,
  });

  final String title, subtitle;
  final IconData icon;
  final double progress;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = AuroraTokens.of(context);
    final percent = (progress * 100).round();
    return AuroraPressable(
      onPressed: onTap,
      radius: BorderRadius.circular(t.radiusLg),
      semanticLabel: '$title, $subtitle, $percent% complete',
      builder: (context, states) {
        final ring = AuroraProgressRing(
          value: progress,
          label: title,
          size: 50,
          stroke: 5,
          color: color,
          center: Icon(icon, color: color, size: AuroraTokens.iconSm),
        );
        final text = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: t.title,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            SizedBox(height: t.space[1]),
            Text(subtitle, style: t.caption, maxLines: 3),
          ],
        );
        return AuroraGlassPanel(
          tint: color,
          padding: EdgeInsets.all(t.space[4]),
          // Large text: ring above the words (no mid-word breaks); the ring carries the
          // percentage, so the trailing figure is left out.
          child: auroraLargeText(context)
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ring,
                    SizedBox(height: t.space[3]),
                    text,
                  ],
                )
              : Row(
                  children: [
                    ring,
                    SizedBox(width: t.space[3]),
                    Expanded(child: text),
                    Text('$percent%', style: t.label.copyWith(color: color)),
                  ],
                ),
        );
      },
    );
  }
}

/// A book: a generated cover (no artwork), title, subtitle and reading progress. The cover
/// carries a Hero tag so a detail view can grow out of it (shared-element transition).
class AuroraBookCard extends StatelessWidget {
  const AuroraBookCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.coverSeed,
    required this.progress,
    this.badge,
    this.onTap,
    this.width = 148,
    this.heroTag,
  });

  final String title, subtitle;
  final int coverSeed;
  final double progress;
  final String? badge;
  final VoidCallback? onTap;
  final double width;
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    final t = AuroraTokens.of(context);
    Widget cover = AspectRatio(
      aspectRatio: 0.72,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(t.radiusMd),
        child: CustomPaint(
          painter: _CoverPainter(t.chart, coverSeed, t.dark),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (badge != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      badge!,
                      style: t.caption.copyWith(
                        color: Colors.white,
                        fontSize: 10.5,
                      ),
                    ),
                  ),
                const Spacer(),
                Text(
                  title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: t.title.copyWith(
                    color: Colors.white,
                    fontSize: 14.5,
                    shadows: const [
                      Shadow(blurRadius: 12, color: Colors.black54),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (heroTag != null) cover = Hero(tag: heroTag!, child: cover);
    return SizedBox(
      width: width,
      child: AuroraPressable(
        onPressed: onTap,
        radius: BorderRadius.circular(t.radiusMd),
        semanticLabel: '$title, $subtitle, ${(progress * 100).round()}% read',
        builder: (context, states) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(t.radiusMd),
                boxShadow: t.shadow,
              ),
              child: cover,
            ),
            SizedBox(height: t.space[2]),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 4,
                color: t.accent,
                backgroundColor: t.hairline,
              ),
            ),
            SizedBox(height: t.space[2]),
            Text(
              subtitle,
              style: t.caption,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _CoverPainter extends CustomPainter {
  _CoverPainter(this.palette, this.seed, this.dark);

  final List<Color> palette;
  final int seed;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(seed);
    final a = palette[seed % palette.length],
        b = palette[(seed + 2) % palette.length];
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(a, Colors.black, dark ? 0.35 : 0.2)!,
            Color.lerp(b, Colors.black, 0.55)!,
          ],
        ).createShader(rect),
    );
    // Concentric arcs: an abstract motif, different per book.
    final centre = Offset(size.width * rnd.nextDouble(), size.height * 0.3);
    for (var i = 1; i <= 6; i++) {
      canvas.drawCircle(
        centre,
        i * size.width * 0.16,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Colors.white.withValues(alpha: 0.18 - i * 0.02),
      );
    }
    canvas.drawRect(
      Rect.fromLTWH(0, size.height * 0.55, size.width, size.height * 0.45),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black.withValues(alpha: 0),
            Colors.black.withValues(alpha: 0.55),
          ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_CoverPainter old) =>
      old.seed != seed || old.palette != palette;
}

/// A search field on glass. Its label is announced; the clear button appears with text.
class AuroraSearchField extends StatefulWidget {
  const AuroraSearchField({
    super.key,
    required this.hint,
    this.onChanged,
    this.enabled = true,
  });

  final String hint;
  final ValueChanged<String>? onChanged;
  final bool enabled;

  @override
  State<AuroraSearchField> createState() => _AuroraSearchFieldState();
}

class _AuroraSearchFieldState extends State<AuroraSearchField> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AuroraTokens.of(context);
    final radius = t.concept == AuroraConcept.obsidian ? t.radiusMd : 999.0;
    return AuroraGlassPanel(
      radius: radius,
      padding: EdgeInsets.symmetric(horizontal: t.space[4]),
      child: Row(
        children: [
          Icon(
            Icons.search_rounded,
            color: t.inkMuted,
            size: AuroraTokens.iconMd,
          ),
          SizedBox(width: t.space[2]),
          Expanded(
            child: TextField(
              controller: _controller,
              enabled: widget.enabled,
              onChanged: (v) {
                setState(() {});
                widget.onChanged?.call(v);
              },
              style: t.body,
              cursorColor: t.accent,
              decoration: InputDecoration(
                hintText: widget.hint,
                hintStyle: t.body.copyWith(color: t.inkMuted),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 15),
              ),
            ),
          ),
          if (_controller.text.isNotEmpty)
            IconButton(
              tooltip: 'Clear search',
              icon: Icon(Icons.close_rounded, color: t.inkMuted),
              onPressed: () {
                _controller.clear();
                setState(() {});
                widget.onChanged?.call('');
              },
            ),
        ],
      ),
    );
  }
}

enum AuroraOrbState { idle, thinking }

/// The AI Teacher's presence: a luminous sphere. Idle, it breathes for [idleBreaths] slow
/// cycles and then rests, so a settled screen stops drawing frames (each frame would
/// re-composite every blurred panel); thinking, a ring of light turns around it until the
/// state changes. It never moves under reduced motion or in the lightweight appearance, and
/// it is a button when [onPressed] is given.
class AuroraAssistantOrb extends StatefulWidget {
  const AuroraAssistantOrb({
    super.key,
    this.size = 64,
    this.state = AuroraOrbState.idle,
    this.onPressed,
    this.semanticLabel = 'Ask the AI Teacher',
    this.idleBreaths = 2,
  });

  /// Idle cycles before resting; null breathes for as long as the orb is shown.
  final int? idleBreaths;
  final double size;
  final AuroraOrbState state;
  final VoidCallback? onPressed;
  final String semanticLabel;

  @override
  State<AuroraAssistantOrb> createState() => _AuroraAssistantOrbState();
}

class _AuroraAssistantOrbState extends State<AuroraAssistantOrb>
    with SingleTickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(AuroraAssistantOrb old) {
    super.didUpdateWidget(old);
    _sync();
  }

  AuroraOrbState? _playing;

  void _sync() {
    if (auroraReducedMotion(context)) {
      _playing = null;
      _loop
        ..stop()
        ..value = 0.5;
      return;
    }
    // Start (again) only when the state changes, so rebuilds never restart a rested orb.
    if (_playing == widget.state) return;
    _playing = widget.state;
    _loop
      ..value = 0
      ..repeat(
        count: widget.state == AuroraOrbState.thinking
            ? null
            : widget.idleBreaths,
      );
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AuroraTokens.of(context);
    final orb = RepaintBoundary(
      child: SizedBox.square(
        dimension: widget.size,
        child: AnimatedBuilder(
          animation: _loop,
          builder: (context, _) => CustomPaint(
            painter: _OrbPainter(
              _loop.value,
              // Light appearances keep the orb luminous rather than dark.
              t.dark ? t.accent : Color.lerp(t.accent, Colors.white, 0.35)!,
              t.dark
                  ? t.highlight
                  : Color.lerp(t.highlight, Colors.white, 0.45)!,
              t.chart[2],
              widget.state == AuroraOrbState.thinking,
            ),
          ),
        ),
      ),
    );
    if (widget.onPressed == null) {
      return Semantics(label: widget.semanticLabel, image: true, child: orb);
    }
    return AuroraPressable(
      onPressed: widget.onPressed,
      radius: BorderRadius.circular(widget.size),
      semanticLabel: widget.semanticLabel,
      builder: (context, states) => orb,
    );
  }
}

class _OrbPainter extends CustomPainter {
  _OrbPainter(this.phase, this.a, this.b, this.c, this.thinking);

  final double phase;
  final Color a, b, c;
  final bool thinking;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final breathe = 0.5 + 0.5 * math.sin(phase * math.pi * 2);
    final r = size.width * (0.36 + 0.02 * breathe);
    canvas.drawCircle(
      centre,
      r * 1.45,
      Paint()
        ..shader = RadialGradient(
          colors: [
            a.withValues(alpha: 0.22 + 0.12 * breathe),
            a.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: centre, radius: r * 1.45)),
    );
    final sphere = Rect.fromCircle(center: centre, radius: r);
    canvas.drawCircle(
      centre,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.4),
          colors: [
            Colors.white,
            Color.lerp(a, Colors.white, 0.25)!,
            a,
            Color.lerp(c, Colors.black, 0.35)!,
          ],
          stops: const [0, 0.25, 0.65, 1],
        ).createShader(sphere),
    );
    canvas.save();
    canvas.translate(centre.dx, centre.dy);
    canvas.rotate(phase * math.pi * 2);
    canvas.drawCircle(
      Offset(r * 0.35, r * 0.25),
      r * 0.5,
      Paint()
        ..shader =
            RadialGradient(
              colors: [b.withValues(alpha: 0.55), b.withValues(alpha: 0)],
            ).createShader(
              Rect.fromCircle(
                center: Offset(r * 0.35, r * 0.25),
                radius: r * 0.5,
              ),
            ),
    );
    canvas.restore();
    if (thinking) {
      final ring = Rect.fromCircle(center: centre, radius: r * 1.22);
      canvas.drawArc(
        ring,
        phase * math.pi * 4,
        math.pi * 1.2,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round
          ..shader = SweepGradient(
            colors: [b.withValues(alpha: 0), b],
            transform: GradientRotation(phase * math.pi * 4),
          ).createShader(ring),
      );
    }
  }

  @override
  bool shouldRepaint(_OrbPainter old) =>
      old.phase != phase || old.thinking != thinking;
}

class _StateFrame extends StatelessWidget {
  const _StateFrame({
    required this.icon,
    required this.title,
    required this.message,
    required this.color,
    this.action,
    this.live = false,
    this.leading,
  });

  final IconData icon;
  final String title, message;
  final Color color;
  final Widget? action, leading;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final t = AuroraTokens.of(context);
    return Semantics(
      liveRegion: live,
      container: true,
      child: AuroraGlassPanel(
        strong: true,
        padding: EdgeInsets.all(t.space[6]),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            leading ??
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: color, size: AuroraTokens.iconLg),
                ),
            SizedBox(height: t.space[4]),
            Text(title, style: t.title, textAlign: TextAlign.center),
            SizedBox(height: t.space[2]),
            Text(
              message,
              style: t.body.copyWith(color: t.inkMuted),
              textAlign: TextAlign.center,
            ),
            if (action != null) ...[SizedBox(height: t.space[5]), action!],
          ],
        ),
      ),
    );
  }
}

class AuroraEmptyState extends StatelessWidget {
  const AuroraEmptyState({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.auto_stories_outlined,
    this.action,
  });

  final String title, message;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) => _StateFrame(
    icon: icon,
    title: title,
    message: message,
    color: AuroraTokens.of(context).accent,
    action: action,
  );
}

/// Waiting: announced to screen readers (live region) with [label].
class AuroraLoadingState extends StatelessWidget {
  const AuroraLoadingState({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final t = AuroraTokens.of(context);
    return _StateFrame(
      icon: Icons.hourglass_empty,
      title: label,
      message: 'This can take a few seconds.',
      color: t.accent,
      live: true,
      leading: const AuroraAssistantOrb(
        size: 56,
        state: AuroraOrbState.thinking,
        semanticLabel: 'Working',
      ),
    );
  }
}

class AuroraErrorState extends StatelessWidget {
  const AuroraErrorState({
    super.key,
    required this.title,
    required this.message,
    this.onRetry,
  });

  final String title, message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final t = AuroraTokens.of(context);
    return _StateFrame(
      icon: Icons.cloud_off_rounded,
      title: title,
      message: message,
      color: t.danger,
      live: true,
      action: onRetry == null
          ? null
          : AuroraGlassButton(
              label: 'Try again',
              icon: Icons.refresh_rounded,
              onPressed: onRetry,
              kind: AuroraButtonKind.glass,
            ),
    );
  }
}

/// A rights-restricted state: the content exists but may not be shown here. Purely
/// presentational: the decision always comes from the server.
class AuroraPermissionState extends StatelessWidget {
  const AuroraPermissionState({
    super.key,
    required this.title,
    required this.message,
    this.action,
  });

  final String title, message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => _StateFrame(
    icon: Icons.lock_outline_rounded,
    title: title,
    message: message,
    color: AuroraTokens.of(context).highlight,
    action: action,
  );
}

/// A modal sheet of glass over a scrim, with a drag handle and the concept's motion.
Future<T?> showAuroraModalSheet<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
}) {
  final t = AuroraTokens.of(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: t.scrim,
    elevation: 0,
    sheetAnimationStyle: AnimationStyle(
      duration: auroraReducedMotion(context) ? Duration.zero : t.motionSlow,
      curve: t.ease,
    ),
    builder: (context) =>
        AuroraModalSheet(title: title, child: builder(context)),
  );
}

class AuroraModalSheet extends StatelessWidget {
  const AuroraModalSheet({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = AuroraTokens.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        8,
        0,
        8,
        8 +
            MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.paddingOf(context).bottom,
      ),
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        label: title,
        child: AuroraGlassPanel(
          strong: true,
          raised: true,
          radius: t.radiusXl,
          padding: EdgeInsets.fromLTRB(
            t.space[5],
            t.space[3],
            t.space[5],
            t.space[6],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: t.inkMuted.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              SizedBox(height: t.space[4]),
              Text(title, style: t.headline),
              SizedBox(height: t.space[3]),
              child,
            ],
          ),
        ),
      ),
    );
  }
}
