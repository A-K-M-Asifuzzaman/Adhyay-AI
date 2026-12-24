import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import 'aurora_motion.dart';
import 'aurora_v3_motion.dart';
import 'aurora_v3_tokens.dart';

// ============================================================================
// 1. Premium Learning Card & Semantic Pill
// ============================================================================

enum AuroraCardVariant { hero, elevated, outlined, subtle, tinted }

/// Reusable Aurora 3.0 card surface. Hairline borders carry primary hierarchy;
/// shadows remain restrained and disappear in lightweight appearance.
class AuroraLearningCard extends StatelessWidget {
  const AuroraLearningCard({
    super.key,
    required this.child,
    this.variant = AuroraCardVariant.elevated,
    this.tone,
    this.padding = const EdgeInsets.all(AuroraSpace.lg),
    this.radius = AuroraRadius.lg,
    this.onTap,
    this.semanticLabel,
    this.heroTag,
  });

  final Widget child;
  final AuroraCardVariant variant;
  final AuroraSemanticTone? tone;
  final EdgeInsetsGeometry padding;
  final double radius;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final borderRadius = BorderRadius.circular(radius);
    final Decoration decoration = switch (variant) {
      AuroraCardVariant.hero => BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [v3.heroSurface, v3.heroSurfaceEnd],
        ),
        borderRadius: borderRadius,
        border: Border.all(color: v3.heroBorder, width: 1),
        boxShadow: v3.elevation.raised,
      ),
      AuroraCardVariant.elevated => BoxDecoration(
        color: v3.surfaceElevated,
        borderRadius: borderRadius,
        border: Border.all(color: v3.borderSubtle, width: 1),
        boxShadow: v3.elevation.subtle,
      ),
      AuroraCardVariant.outlined => BoxDecoration(
        color: v3.surface,
        borderRadius: borderRadius,
        border: Border.all(color: v3.borderSubtle, width: 1),
      ),
      AuroraCardVariant.subtle => BoxDecoration(
        color: v3.surfaceSubtle,
        borderRadius: borderRadius,
        border: Border.all(
          color: v3.borderSubtle.withValues(alpha: 0.7),
          width: 1,
        ),
      ),
      AuroraCardVariant.tinted => BoxDecoration(
        color: tone?.surface ?? v3.surfaceTinted,
        borderRadius: borderRadius,
        border: Border.all(color: tone?.border ?? v3.borderSubtle, width: 1),
      ),
    };

    Widget card = DecoratedBox(
      decoration: decoration,
      child: ClipRRect(
        borderRadius: borderRadius,
        child: Padding(padding: padding, child: child),
      ),
    );
    if (heroTag != null) {
      card = AuroraHeroTransition(tag: heroTag!, radius: radius, child: card);
    }
    if (onTap == null) {
      return Semantics(container: true, label: semanticLabel, child: card);
    }
    return AuroraInteractiveCard(
      onTap: onTap,
      borderRadius: borderRadius,
      semanticLabel: semanticLabel,
      child: card,
    );
  }
}

/// Compact semantic badge/pill used across cards, citations, mastery states, and headers.
class AuroraBadge extends StatelessWidget {
  const AuroraBadge({
    super.key,
    required this.label,
    this.icon,
    this.tone,
    this.onHero = false,
  });

  final String label;
  final IconData? icon;
  final AuroraSemanticTone? tone;
  final bool onHero;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final Color bg;
    final Color fg;
    final Color border;
    if (onHero) {
      bg = v3.heroAccent.withValues(alpha: 0.16);
      fg = v3.heroAccent;
      border = v3.heroAccent.withValues(alpha: 0.35);
    } else {
      bg = tone?.surface ?? v3.surfaceSubtle;
      fg = tone?.foreground ?? v3.textPrimary;
      border = tone?.border ?? v3.borderSubtle;
    }
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AuroraSpace.sm,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AuroraRadius.pill),
        border: Border.all(color: border, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: fg),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              style: v3.typography.caption.copyWith(
                color: fg,
                fontWeight: FontWeight.w600,
                height: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// 2. Progress Ring
// ============================================================================

/// Crisp vector progress ring with animated arc, tabular readout, and screen-reader semantics.
class AuroraV3ProgressRing extends StatelessWidget {
  const AuroraV3ProgressRing({
    super.key,
    required this.value,
    required this.label,
    this.centerLabel,
    this.size = 64,
    this.strokeWidth = 6,
    this.tone,
    this.onHero = false,
    this.center,
  });

  final double value;
  final String label;
  final String? centerLabel;
  final double size;
  final double strokeWidth;
  final AuroraSemanticTone? tone;
  final bool onHero;
  final Widget? center;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final clamped = value.clamp(0.0, 1.0);
    final activeColor = onHero
        ? v3.heroAccent
        : (tone?.accent ?? v3.learningProgress.accent);
    final trackColor = onHero
        ? v3.heroText.withValues(alpha: 0.16)
        : activeColor.withValues(alpha: v3.isDark ? 0.18 : 0.14);
    final textColor = onHero ? v3.heroText : v3.textPrimary;
    final pct = '${(clamped * 100).round()}%';

    final hasBangla = RegExp(r'[\u0980-\u09FF]').hasMatch(centerLabel ?? pct);

    return Semantics(
      label: label,
      value: centerLabel ?? pct,
      child: SizedBox.square(
        dimension: size,
        child: AuroraAnimatedProgress(
          value: clamped,
          builder: (context, animated) => CustomPaint(
            painter: _V3RingPainter(
              value: animated,
              strokeWidth: strokeWidth,
              activeColor: activeColor,
              trackColor: trackColor,
            ),
            child: ExcludeSemantics(
              child: Padding(
                padding: EdgeInsets.all(strokeWidth + 4),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child:
                        center ??
                        Text(
                          centerLabel ?? pct,
                          style: v3.typography.label.copyWith(
                            fontFamily: hasBangla ? 'HindSiliguri' : 'Inter',
                            color: textColor,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            fontFeatures: hasBangla
                                ? null
                                : const [FontFeature.tabularFigures()],
                          ),
                        ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _V3RingPainter extends CustomPainter {
  const _V3RingPainter({
    required this.value,
    required this.strokeWidth,
    required this.activeColor,
    required this.trackColor,
  });

  final double value;
  final double strokeWidth;
  final Color activeColor;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(strokeWidth / 2);
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..color = trackColor,
    );
    if (value <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * value,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..color = activeColor,
    );
  }

  @override
  bool shouldRepaint(_V3RingPainter old) =>
      old.value != value ||
      old.strokeWidth != strokeWidth ||
      old.activeColor != activeColor ||
      old.trackColor != trackColor;
}

// ============================================================================
// 3. Mastery Indicator
// ============================================================================

enum AuroraMasteryLevel { secure, developing, needsPractice, insufficient }

/// Displays a learner's evidence-backed mastery level for a concept or topic.
class AuroraMasteryIndicator extends StatelessWidget {
  const AuroraMasteryIndicator({
    super.key,
    required this.title,
    required this.statusLabel,
    required this.level,
    this.progress,
    this.detail,
  });

  final String title;
  final String statusLabel;
  final AuroraMasteryLevel level;
  final double? progress;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final (tone, icon) = switch (level) {
      AuroraMasteryLevel.secure => (v3.mastery, Icons.verified_rounded),
      AuroraMasteryLevel.developing => (
        v3.learningProgress,
        Icons.trending_up_rounded,
      ),
      AuroraMasteryLevel.needsPractice => (v3.warning, Icons.refresh_rounded),
      AuroraMasteryLevel.insufficient => (
        AuroraSemanticTone(
          foreground: v3.textSecondary,
          accent: v3.borderStrong,
          surface: v3.surfaceSubtle,
          border: v3.borderSubtle,
        ),
        Icons.hourglass_bottom_rounded,
      ),
    };
    return Semantics(
      container: true,
      label: '$title, $statusLabel${detail == null ? '' : ', $detail'}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AuroraSpace.xs,
            runSpacing: AuroraSpace.xxs,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(title, style: v3.typography.titleSmall),
              AuroraBadge(label: statusLabel, icon: icon, tone: tone),
            ],
          ),
          if (detail != null) ...[
            const SizedBox(height: AuroraSpace.xxs),
            Text(detail!, style: v3.typography.bodySmall),
          ],
          if (progress != null) ...[
            const SizedBox(height: AuroraSpace.xs),
            AuroraAnimatedProgress(
              value: progress!,
              builder: (context, v) => ClipRRect(
                borderRadius: BorderRadius.circular(AuroraRadius.pill),
                child: SizedBox(
                  height: 7,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: v3.surfaceSubtle),
                      FractionallySizedBox(
                        alignment: AlignmentDirectional.centerStart,
                        widthFactor: v,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: tone.accent,
                            borderRadius: BorderRadius.circular(
                              AuroraRadius.pill,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ============================================================================
// 4. Subject Card
// ============================================================================

/// Subject showcase card with tonal icon badge, Bangla-safe title wrapping,
/// and optional real progress ring.
class AuroraV3SubjectCard extends StatelessWidget {
  const AuroraV3SubjectCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.progress,
    this.progressLabel,
    this.badge,
    this.tone,
    this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final double? progress;
  final String? progressLabel;
  final String? badge;
  final AuroraSemanticTone? tone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final role = tone ?? v3.learningProgress;
    final largeText = auroraLargeText(context);
    final iconBadge = Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: role.surface,
        borderRadius: BorderRadius.circular(AuroraRadius.sm),
        border: Border.all(color: role.border),
      ),
      child: Icon(icon, color: role.foreground, size: AuroraIconSize.md),
    );
    final textBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (badge != null) ...[
          AuroraBadge(label: badge!, tone: role),
          const SizedBox(height: AuroraSpace.xs),
        ],
        Text(title, style: v3.typography.title),
        const SizedBox(height: 2),
        Text(subtitle, style: v3.typography.bodySmall),
      ],
    );
    final trailing = progress != null
        ? AuroraV3ProgressRing(
            value: progress!,
            label: title,
            centerLabel: progressLabel,
            size: 48,
            strokeWidth: 5,
            tone: role,
          )
        : Icon(
            Icons.chevron_right_rounded,
            color: v3.textSecondary,
            size: AuroraIconSize.md,
          );

    return AuroraLearningCard(
      variant: AuroraCardVariant.outlined,
      padding: const EdgeInsets.all(AuroraSpace.md),
      onTap: onTap,
      semanticLabel: '$title, $subtitle',
      child: largeText
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [iconBadge, trailing],
                ),
                const SizedBox(height: AuroraSpace.sm),
                textBlock,
              ],
            )
          : Row(
              children: [
                iconBadge,
                const SizedBox(width: AuroraSpace.sm),
                Expanded(child: textBlock),
                const SizedBox(width: AuroraSpace.xs),
                trailing,
              ],
            ),
    );
  }
}

// ============================================================================
// 5. Chapter Card
// ============================================================================

/// Chapter / lesson stop card with numbered index pill, active state accent,
/// and >= 56dp touch height.
class AuroraChapterCard extends StatelessWidget {
  const AuroraChapterCard({
    super.key,
    required this.indexLabel,
    required this.title,
    this.subtitle,
    this.isCurrent = false,
    this.isCompleted = false,
    this.badge,
    this.onTap,
  });

  final String indexLabel;
  final String title;
  final String? subtitle;
  final bool isCurrent;
  final bool isCompleted;
  final String? badge;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final markerBg = isCurrent
        ? v3.actionPrimary
        : isCompleted
        ? v3.correct.surface
        : v3.surfaceSubtle;
    final markerFg = isCurrent
        ? v3.onActionPrimary
        : isCompleted
        ? v3.correct.foreground
        : v3.textSecondary;
    final borderColor = isCurrent ? v3.actionText : v3.borderSubtle;

    return AuroraInteractiveCard(
      onTap: onTap,
      selected: isCurrent,
      borderRadius: BorderRadius.circular(AuroraRadius.md),
      semanticLabel: subtitle == null ? title : '$title, $subtitle',
      child: Container(
        constraints: const BoxConstraints(minHeight: 58),
        padding: const EdgeInsets.symmetric(
          horizontal: AuroraSpace.md,
          vertical: AuroraSpace.sm,
        ),
        decoration: BoxDecoration(
          color: isCurrent ? v3.surfaceTinted : v3.surface,
          borderRadius: BorderRadius.circular(AuroraRadius.md),
          border: Border.all(color: borderColor, width: isCurrent ? 1.5 : 1),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: markerBg,
                borderRadius: BorderRadius.circular(AuroraRadius.xs),
              ),
              child: isCompleted && !isCurrent
                  ? Icon(Icons.check_rounded, size: 18, color: markerFg)
                  : Text(
                      indexLabel,
                      style: v3.typography.label.copyWith(
                        color: markerFg,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
            ),
            const SizedBox(width: AuroraSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: v3.typography.titleSmall.copyWith(
                      color: v3.textPrimary,
                    ),
                  ),
                  if (subtitle != null || badge != null) ...[
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: AuroraSpace.xs,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (subtitle != null)
                          Text(subtitle!, style: v3.typography.caption),
                        if (badge != null)
                          AuroraBadge(
                            label: badge!,
                            tone: isCurrent
                                ? v3.learningProgress
                                : v3.verifiedEvidence,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: AuroraSpace.xs),
            Icon(
              Icons.chevron_right_rounded,
              color: isCurrent ? v3.actionText : v3.textTertiary,
              size: AuroraIconSize.md,
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// 6. AI Response Card
// ============================================================================

/// Source-grounded AI Teacher answer card with semantic tone accent stripe,
/// flexible header slot (badge or [AnswerKindNote]), rich educational body slot,
/// and verified textbook provenance slot.
class AuroraAiResponseCard extends StatelessWidget {
  const AuroraAiResponseCard({
    super.key,
    this.headerLabel,
    this.body,
    this.headerWidget,
    this.content,
    this.tone,
    this.evidenceBadge,
    this.citations = const [],
    this.footer,
  }) : assert(
         body != null || content != null,
         'Provide either body text or a rich content widget.',
       );

  final String? headerLabel;
  final String? body;
  final Widget? headerWidget;
  final Widget? content;
  final AuroraSemanticTone? tone;
  final String? evidenceBadge;
  final List<Widget> citations;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final role = tone ?? v3.aiContent;
    return AuroraLearningCard(
      variant: AuroraCardVariant.elevated,
      padding: EdgeInsets.zero,
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: role.accent.withValues(alpha: 0.7),
              width: 3,
            ),
          ),
        ),
        padding: const EdgeInsets.all(AuroraSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (headerWidget != null)
              headerWidget!
            else if (headerLabel != null || evidenceBadge != null)
              Wrap(
                spacing: AuroraSpace.xs,
                runSpacing: AuroraSpace.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (headerLabel != null)
                    AuroraBadge(
                      label: headerLabel!,
                      icon: Icons.auto_awesome_rounded,
                      tone: role,
                    ),
                  if (evidenceBadge != null)
                    AuroraBadge(
                      label: evidenceBadge!,
                      icon: Icons.verified_outlined,
                      tone: v3.verifiedEvidence,
                    ),
                ],
              ),
            if (headerWidget != null ||
                headerLabel != null ||
                evidenceBadge != null)
              const SizedBox(height: AuroraSpace.md),
            if (content != null)
              content!
            else
              Text(body!, style: v3.typography.bodyLarge),
            if (citations.isNotEmpty) ...[
              const SizedBox(height: AuroraSpace.md),
              Divider(color: v3.divider, height: 1),
              const SizedBox(height: AuroraSpace.sm),
              for (var i = 0; i < citations.length; i++) ...[
                if (i > 0) const SizedBox(height: AuroraSpace.xs),
                citations[i],
              ],
            ],
            if (footer != null) ...[
              const SizedBox(height: AuroraSpace.md),
              footer!,
            ],
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// 7. Source Citation Card
// ============================================================================

/// Verified textbook evidence card: displays book, chapter, page badge, and exact
/// source excerpt with tap-to-inspect action.
class AuroraSourceCitationCard extends StatelessWidget {
  const AuroraSourceCitationCard({
    super.key,
    required this.bookTitle,
    required this.pageLabel,
    required this.excerpt,
    this.chapterTitle,
    this.verifiedLabel,
    this.onTap,
  });

  final String bookTitle;
  final String pageLabel;
  final String excerpt;
  final String? chapterTitle;
  final String? verifiedLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    return AuroraLearningCard(
      variant: AuroraCardVariant.tinted,
      tone: v3.verifiedEvidence,
      padding: const EdgeInsets.all(AuroraSpace.md),
      radius: AuroraRadius.md,
      onTap: onTap,
      semanticLabel: '$bookTitle, $pageLabel. $excerpt',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AuroraSpace.xs,
            runSpacing: AuroraSpace.xxs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(
                Icons.menu_book_rounded,
                size: AuroraIconSize.xs,
                color: v3.verifiedEvidence.foreground,
              ),
              Text(
                pageLabel,
                style: v3.typography.label.copyWith(
                  color: v3.verifiedEvidence.foreground,
                ),
              ),
              if (verifiedLabel != null)
                AuroraBadge(label: verifiedLabel!, tone: v3.verifiedEvidence),
            ],
          ),
          const SizedBox(height: AuroraSpace.xs),
          Text(
            chapterTitle == null ? bookTitle : '$bookTitle · $chapterTitle',
            style: v3.typography.caption.copyWith(
              color: v3.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AuroraSpace.xs),
          Container(
            padding: const EdgeInsets.only(left: AuroraSpace.sm),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(color: v3.warning.accent, width: 3),
              ),
            ),
            child: Text(
              excerpt,
              style: v3.typography.body.copyWith(color: v3.textPrimary),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// 8. Quick-Action Button
// ============================================================================

/// High-clarity quick-action tile for Home tools (AI Teacher, Snap & Solve,
/// Math Solver, Textbook Library, Flashcards, Study Plan, Practice).
class AuroraQuickActionButton extends StatelessWidget {
  const AuroraQuickActionButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.subtitle,
    this.badge,
    this.tone,
    this.compact = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final String? subtitle;
  final String? badge;
  final AuroraSemanticTone? tone;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final role = tone ?? v3.learningProgress;
    final borderRadius = BorderRadius.circular(AuroraRadius.md);
    return AuroraInteractiveCard(
      onTap: onTap,
      borderRadius: borderRadius,
      semanticLabel: subtitle == null ? label : '$label. $subtitle',
      child: Container(
        constraints: const BoxConstraints(
          minHeight: AuroraV3Theme.minTouchTarget,
        ),
        padding: EdgeInsets.all(compact ? AuroraSpace.sm : AuroraSpace.md),
        decoration: BoxDecoration(
          color: v3.surface,
          borderRadius: borderRadius,
          border: Border.all(color: v3.borderSubtle),
          boxShadow: v3.elevation.subtle,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: role.surface,
                    borderRadius: BorderRadius.circular(AuroraRadius.sm),
                    border: Border.all(color: role.border),
                  ),
                  child: Icon(
                    icon,
                    color: role.foreground,
                    size: AuroraIconSize.md,
                  ),
                ),
                const Spacer(),
                if (badge != null)
                  AuroraBadge(label: badge!, tone: role)
                else
                  Icon(
                    Icons.arrow_outward_rounded,
                    size: AuroraIconSize.xs,
                    color: v3.textTertiary,
                  ),
              ],
            ),
            SizedBox(height: compact ? AuroraSpace.xs : AuroraSpace.sm),
            Text(
              label,
              style: v3.typography.titleSmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(
                subtitle!,
                style: v3.typography.caption,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// 9. Animated Button
// ============================================================================

enum AuroraAnimatedButtonStyle { primary, secondary, tonal, heroLime, quiet }

/// Tactile button with spring press physics, haptic feedback, loading indicator,
/// and guaranteed >= 48dp accessible touch height.
class AuroraAnimatedButton extends StatelessWidget {
  const AuroraAnimatedButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.trailingIcon,
    this.style = AuroraAnimatedButtonStyle.primary,
    this.loading = false,
    this.expand = false,
    this.compact = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final IconData? trailingIcon;
  final AuroraAnimatedButtonStyle style;
  final bool loading;
  final bool expand;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final (bg, fg, borderColor) = switch (style) {
      AuroraAnimatedButtonStyle.primary => (
        v3.actionPrimary,
        v3.onActionPrimary,
        Colors.transparent,
      ),
      AuroraAnimatedButtonStyle.secondary => (
        v3.surface,
        v3.textPrimary,
        v3.borderStrong,
      ),
      AuroraAnimatedButtonStyle.tonal => (
        v3.actionSoft,
        v3.textPrimary,
        v3.borderSubtle,
      ),
      AuroraAnimatedButtonStyle.heroLime => (
        v3.heroAccent,
        AuroraPalette.deepForest,
        Colors.transparent,
      ),
      AuroraAnimatedButtonStyle.quiet => (
        Colors.transparent,
        v3.actionText,
        Colors.transparent,
      ),
    };

    final radius = BorderRadius.circular(AuroraRadius.pill);
    final inner = Container(
      constraints: const BoxConstraints(
        minHeight: AuroraV3Theme.minTouchTarget,
        minWidth: AuroraV3Theme.minTouchTarget,
      ),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? AuroraSpace.md : AuroraSpace.lg,
        vertical: AuroraSpace.sm,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: radius,
        border: borderColor == Colors.transparent
            ? null
            : Border.all(color: borderColor, width: 1.25),
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (loading) ...[
            SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: fg,
                value: auroraLoadingValue(context),
              ),
            ),
            const SizedBox(width: AuroraSpace.xs),
          ] else if (icon != null) ...[
            Icon(icon, size: AuroraIconSize.sm, color: fg),
            const SizedBox(width: AuroraSpace.xs),
          ],
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: v3.typography.labelLarge.copyWith(color: fg),
            ),
          ),
          if (trailingIcon != null && !loading) ...[
            const SizedBox(width: AuroraSpace.xs),
            Icon(trailingIcon, size: AuroraIconSize.sm, color: fg),
          ],
        ],
      ),
    );

    return AuroraHapticButton(
      onPressed: loading ? null : onPressed,
      borderRadius: radius,
      semanticLabel: loading ? '$label, loading' : label,
      child: expand ? SizedBox(width: double.infinity, child: inner) : inner,
    );
  }
}

// ============================================================================
// 10. Segmented Control
// ============================================================================

/// Tactile segmented control with clean active pill fill and Bangla-friendly wrapping.
class AuroraSegmentedControl<T> extends StatelessWidget {
  const AuroraSegmentedControl({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final List<(T value, String label)> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final duration = AuroraV3Motion.resolve(context, AuroraV3Motion.fast);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: v3.surfaceSubtle,
        borderRadius: BorderRadius.circular(AuroraRadius.md),
        border: Border.all(color: v3.borderSubtle),
      ),
      child: Row(
        children: [
          for (final (value, label) in options)
            Expanded(
              child: Semantics(
                button: true,
                selected: value == selected,
                label: label,
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (value != selected) {
                      AuroraHaptics.trigger(AuroraHapticKind.selection);
                      onChanged(value);
                    }
                  },
                  child: AnimatedContainer(
                    duration: duration,
                    curve: AuroraV3Motion.easeOut,
                    constraints: const BoxConstraints(
                      minHeight: AuroraV3Theme.minTouchTarget - 8,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AuroraSpace.sm,
                      vertical: AuroraSpace.xs,
                    ),
                    decoration: BoxDecoration(
                      color: value == selected
                          ? v3.surfaceElevated
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(AuroraRadius.sm),
                      border: value == selected
                          ? Border.all(color: v3.borderSubtle)
                          : null,
                      boxShadow: value == selected
                          ? v3.elevation.subtle
                          : const [],
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: v3.typography.label.copyWith(
                        color: value == selected
                            ? v3.textPrimary
                            : v3.textSecondary,
                        fontWeight: value == selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ============================================================================
// 11. Navigation Bar & Rail (Supports 4 or 5 Tabs + Prominent AI Teacher)
// ============================================================================

@immutable
class AuroraV3NavItem {
  const AuroraV3NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    this.tooltip,
    this.featured = false,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;

  /// Optional accessible description / hover tooltip (defaults to [label]).
  final String? tooltip;

  /// Marks the primary central AI Teacher destination with distinct Violet prominence.
  final bool featured;
}

/// Reusable Aurora 3.0 floating bottom navigation bar. Supports 5 primary destinations
/// (Home | Learn | AI Teacher | Practice | Profile) with a sliding active indicator,
/// spring-based selection feedback, smooth icon transitions, prominent central AI Teacher
/// styling, and unclipped Bengali/200% text scaling.
class AuroraV3NavigationBar extends StatelessWidget {
  const AuroraV3NavigationBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelect,
  });

  final List<AuroraV3NavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  static const double baseHeight = 72.0;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final bottom = MediaQuery.paddingOf(context).bottom;
    final largeText = auroraLargeText(context);
    final duration = AuroraV3Motion.resolve(context, AuroraV3Motion.standard);
    final safeIndex = items.isEmpty
        ? 0
        : selectedIndex.clamp(0, items.length - 1);
    final activeItem = items.isEmpty ? null : items[safeIndex];
    final indicatorColor = activeItem?.featured == true
        ? (v3.isDark ? v3.aiContent.accent : v3.aiContent.foreground)
        : v3.actionPrimary;
    final indicatorAlignment = items.length <= 1
        ? Alignment.center
        : Alignment(-1 + 2 * safeIndex / (items.length - 1), 0);

    return SafeArea(
      top: false,
      minimum: EdgeInsets.fromLTRB(
        largeText ? AuroraSpace.xs : AuroraSpace.md,
        0,
        largeText ? AuroraSpace.xs : AuroraSpace.md,
        largeText ? 2 : (bottom > 0 ? 4 : AuroraSpace.xs),
      ),
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        child: Container(
          constraints: const BoxConstraints(minHeight: baseHeight),
          decoration: BoxDecoration(
            color: v3.surfaceElevated,
            borderRadius: BorderRadius.circular(AuroraRadius.xl),
            border: Border.all(color: v3.borderSubtle),
            boxShadow: v3.elevation.floating,
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              // Animated top active-tab indicator gliding smoothly across destinations.
              if (items.isNotEmpty)
                Positioned(
                  top: 0,
                  left: 6,
                  right: 6,
                  height: 3,
                  child: duration == Duration.zero
                      ? Align(
                          alignment: indicatorAlignment,
                          child: FractionallySizedBox(
                            widthFactor: 1 / items.length,
                            child: Center(
                              child: Container(
                                width: activeItem?.featured == true ? 32 : 24,
                                height: 3,
                                decoration: BoxDecoration(
                                  color: indicatorColor,
                                  borderRadius: const BorderRadius.vertical(
                                    bottom: Radius.circular(AuroraRadius.pill),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        )
                      : AnimatedAlign(
                          alignment: indicatorAlignment,
                          duration: duration,
                          curve: AuroraV3Motion.easeSpatial,
                          child: FractionallySizedBox(
                            widthFactor: 1 / items.length,
                            child: Center(
                              child: AnimatedContainer(
                                duration: duration,
                                curve: AuroraV3Motion.easeOut,
                                width: activeItem?.featured == true ? 32 : 24,
                                height: 3,
                                decoration: BoxDecoration(
                                  color: indicatorColor,
                                  borderRadius: const BorderRadius.vertical(
                                    bottom: Radius.circular(AuroraRadius.pill),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: largeText ? 2 : 6,
                  vertical: 5,
                ),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final labelScaler = _wholeWordScaler(
                      context,
                      [for (final item in items) item.label],
                      box.maxWidth / math.max(1, items.length) -
                          2 * _AuroraV3NavTile.sideInset(largeText),
                    );
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        for (var i = 0; i < items.length; i++)
                          Expanded(
                            child: _AuroraV3NavTile(
                              item: items[i],
                              selected: i == safeIndex,
                              largeText: largeText,
                              labelScaler: labelScaler,
                              onTap: () {
                                AuroraHaptics.trigger(
                                  items[i].featured
                                      ? AuroraHapticKind.light
                                      : AuroraHapticKind.selection,
                                );
                                onSelect(i);
                              },
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

TextStyle _navLabelStyle(AuroraV3Theme v3, {bool strong = true}) =>
    v3.typography.caption.copyWith(
      fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
      fontSize: 11.5,
      height: 1.15,
    );

/// The system text scale, or the largest smaller one at which every word of [labels] fits
/// [width]. Five tabs on a narrow phone cannot hold "Practice" at 200%, and a word broken in
/// the middle is harder to read than a smaller one. One scale for all tabs, so they match;
/// a long press shows the label at the full system scale.
TextScaler _wholeWordScaler(
  BuildContext context,
  List<String> labels,
  double width,
) {
  final system = MediaQuery.textScalerOf(context);
  // The style Text will use: its inherited part also decides how the line sits in its height.
  final style = DefaultTextStyle.of(
    context,
  ).style.merge(_navLabelStyle(AuroraV3Theme.of(context)));
  var widest = 0.0;
  for (final word in labels.expand((label) => label.split(' '))) {
    final painter = TextPainter(
      text: TextSpan(text: word, style: style),
      textDirection: Directionality.of(context),
      textScaler: system,
      locale: Localizations.maybeLocaleOf(context),
    )..layout();
    widest = math.max(widest, painter.width);
    painter.dispose();
  }
  if (widest <= width || width <= 0) return system;
  final size = style.fontSize!;
  // One percent less, for rounding between this measure and the laid-out line.
  return TextScaler.linear(system.scale(size) / size * width / widest * 0.99);
}

class _AuroraV3NavTile extends StatefulWidget {
  const _AuroraV3NavTile({
    required this.item,
    required this.selected,
    required this.largeText,
    required this.onTap,
    this.labelScaler,
  });

  static double sideInset(bool largeText) => largeText ? 1 : 2;

  final AuroraV3NavItem item;
  final bool selected;
  final bool largeText;
  final VoidCallback onTap;

  /// The label's text scale; the system's when null.
  final TextScaler? labelScaler;

  @override
  State<_AuroraV3NavTile> createState() => _AuroraV3NavTileState();
}

class _AuroraV3NavTileState extends State<_AuroraV3NavTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spring;
  bool _focused = false;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _spring = AnimationController.unbounded(vsync: this, value: 1);
  }

  @override
  void didUpdateWidget(_AuroraV3NavTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.selected && widget.selected) {
      _pulseSpring();
    }
  }

  void _pulseSpring() {
    if (!auroraMotionActive(context)) {
      _spring.value = 1;
      return;
    }
    _spring.animateWith(
      SpringSimulation(AuroraV3Motion.springSnappy, 0.90, 1.0, 2.2),
    );
  }

  void _activate() {
    _pulseSpring();
    widget.onTap();
  }

  @override
  void dispose() {
    _spring.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final item = widget.item;
    final selected = widget.selected;
    final duration = AuroraV3Motion.resolve(context, AuroraV3Motion.fast);

    final featuredBgSelected = v3.isDark
        ? v3.aiContent.accent
        : v3.aiContent.foreground;
    final featuredFgSelected = v3.isDark
        ? const Color(0xFF0E0A24)
        : Colors.white;

    final pillColor = selected
        ? (item.featured ? featuredBgSelected : v3.actionPrimary)
        : (item.featured
              ? v3.aiContent.surface
              : (_hovered ? v3.surfaceSubtle : Colors.transparent));
    final pillBorder = item.featured && !selected
        ? Border.all(color: v3.aiContent.border, width: 1)
        : null;
    final iconColor = selected
        ? (item.featured ? featuredFgSelected : v3.onActionPrimary)
        : (item.featured ? v3.aiContent.foreground : v3.textSecondary);
    final labelColor = selected
        ? (item.featured ? v3.aiContent.foreground : v3.textPrimary)
        : (item.featured ? v3.aiContent.foreground : v3.textSecondary);
    final accessibleName = item.tooltip ?? item.label;

    final iconWidget = Icon(
      selected ? item.selectedIcon : item.icon,
      key: ValueKey(selected),
      size: item.featured ? AuroraIconSize.md + 1 : AuroraIconSize.md,
      color: iconColor,
    );

    final animatedIcon = duration == Duration.zero
        ? iconWidget
        : AnimatedSwitcher(
            duration: duration,
            switchInCurve: AuroraV3Motion.easeOut,
            switchOutCurve: Curves.easeIn,
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.86, end: 1.0).animate(anim),
                child: child,
              ),
            ),
            child: iconWidget,
          );

    return Tooltip(
      message: accessibleName,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        selected: selected,
        label: accessibleName,
        onTap: _activate,
        excludeSemantics: true,
        child: FocusableActionDetector(
          mouseCursor: SystemMouseCursors.click,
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
            onTap: _activate,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: AuroraV3Theme.minTouchTarget,
                minHeight: AuroraV3Theme.minTouchTarget,
              ),
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AuroraRadius.md),
                  border: _focused
                      ? Border.all(color: v3.focusRing, width: 2)
                      : null,
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    vertical: 3,
                    horizontal: _AuroraV3NavTile.sideInset(widget.largeText),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AnimatedBuilder(
                        animation: _spring,
                        child: duration == Duration.zero
                            ? Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: item.featured
                                      ? (widget.largeText ? 10 : 16)
                                      : (widget.largeText ? 8 : 13),
                                  vertical: item.featured ? 6 : 5,
                                ),
                                decoration: BoxDecoration(
                                  color: pillColor,
                                  border: pillBorder,
                                  borderRadius: BorderRadius.circular(
                                    AuroraRadius.pill,
                                  ),
                                  boxShadow: selected && item.featured
                                      ? v3.elevation.subtle
                                      : const [],
                                ),
                                child: animatedIcon,
                              )
                            : AnimatedContainer(
                                duration: duration,
                                curve: AuroraV3Motion.easeOut,
                                padding: EdgeInsets.symmetric(
                                  horizontal: item.featured
                                      ? (widget.largeText ? 10 : 16)
                                      : (widget.largeText ? 8 : 13),
                                  vertical: item.featured ? 6 : 5,
                                ),
                                decoration: BoxDecoration(
                                  color: pillColor,
                                  border: pillBorder,
                                  borderRadius: BorderRadius.circular(
                                    AuroraRadius.pill,
                                  ),
                                  boxShadow: selected && item.featured
                                      ? v3.elevation.subtle
                                      : const [],
                                ),
                                child: animatedIcon,
                              ),
                        builder: (context, child) => Transform.scale(
                          scale: _spring.value.clamp(0.86, 1.1),
                          child: child,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.label,
                        textAlign: TextAlign.center,
                        softWrap: true,
                        textScaler: widget.labelScaler,
                        style: _navLabelStyle(
                          v3,
                          strong: selected || item.featured,
                        ).copyWith(color: labelColor),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Reusable Aurora 3.0 adaptive navigation rail for tablets and wide screens.
class AuroraV3NavigationRail extends StatelessWidget {
  const AuroraV3NavigationRail({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelect,
    this.header,
    this.extended = false,
  });

  final List<AuroraV3NavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final Widget? header;
  final bool extended;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final largeText = auroraLargeText(context);
    final safeIndex = items.isEmpty
        ? 0
        : selectedIndex.clamp(0, items.length - 1);
    final railWidth = extended
        ? (largeText ? 256.0 : 216.0)
        : (largeText ? 132.0 : 94.0);

    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Container(
        width: railWidth,
        padding: const EdgeInsets.symmetric(
          horizontal: AuroraSpace.xs,
          vertical: AuroraSpace.md,
        ),
        decoration: BoxDecoration(
          color: v3.surfaceElevated,
          borderRadius: BorderRadius.circular(AuroraRadius.xl),
          border: Border.all(color: v3.borderSubtle),
          boxShadow: v3.elevation.subtle,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: extended
                ? CrossAxisAlignment.stretch
                : CrossAxisAlignment.center,
            children: [
              if (header != null) ...[
                header!,
                const SizedBox(height: AuroraSpace.md),
                Divider(color: v3.divider, height: 1),
                const SizedBox(height: AuroraSpace.md),
              ],
              for (var i = 0; i < items.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: AuroraSpace.xs),
                  child: extended
                      ? _AuroraV3ExtendedRailItem(
                          item: items[i],
                          selected: i == safeIndex,
                          onTap: () {
                            AuroraHaptics.trigger(
                              items[i].featured
                                  ? AuroraHapticKind.light
                                  : AuroraHapticKind.selection,
                            );
                            onSelect(i);
                          },
                        )
                      : _AuroraV3NavTile(
                          item: items[i],
                          selected: i == safeIndex,
                          largeText: largeText,
                          onTap: () {
                            AuroraHaptics.trigger(
                              items[i].featured
                                  ? AuroraHapticKind.light
                                  : AuroraHapticKind.selection,
                            );
                            onSelect(i);
                          },
                        ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AuroraV3ExtendedRailItem extends StatefulWidget {
  const _AuroraV3ExtendedRailItem({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final AuroraV3NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_AuroraV3ExtendedRailItem> createState() =>
      _AuroraV3ExtendedRailItemState();
}

class _AuroraV3ExtendedRailItemState extends State<_AuroraV3ExtendedRailItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spring;
  bool _focused = false;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _spring = AnimationController.unbounded(vsync: this, value: 1);
  }

  @override
  void didUpdateWidget(_AuroraV3ExtendedRailItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.selected && widget.selected) {
      _pulse();
    }
  }

  void _pulse() {
    if (!auroraMotionActive(context)) {
      _spring.value = 1;
      return;
    }
    _spring.animateWith(
      SpringSimulation(AuroraV3Motion.springSnappy, 0.96, 1.0, 1.4),
    );
  }

  void _activate() {
    _pulse();
    widget.onTap();
  }

  @override
  void dispose() {
    _spring.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final item = widget.item;
    final selected = widget.selected;
    final duration = AuroraV3Motion.resolve(context, AuroraV3Motion.fast);
    final bg = selected
        ? (item.featured ? v3.aiContent.surface : v3.actionSoft)
        : (item.featured
              ? v3.aiContent.surface.withValues(alpha: 0.45)
              : (_hovered ? v3.surfaceSubtle : Colors.transparent));
    final fg = selected
        ? (item.featured ? v3.aiContent.foreground : v3.textPrimary)
        : (item.featured ? v3.aiContent.foreground : v3.textSecondary);
    final border = selected
        ? Border.all(
            color: item.featured ? v3.aiContent.border : v3.borderSubtle,
          )
        : (item.featured
              ? Border.all(color: v3.aiContent.border.withValues(alpha: 0.6))
              : null);
    final accessibleName = item.tooltip ?? item.label;

    final row = Row(
      children: [
        duration == Duration.zero
            ? Container(
                width: 3,
                height: selected ? 20 : 0,
                decoration: BoxDecoration(
                  color: item.featured ? v3.aiContent.accent : v3.actionPrimary,
                  borderRadius: BorderRadius.circular(AuroraRadius.pill),
                ),
              )
            : AnimatedContainer(
                duration: duration,
                curve: AuroraV3Motion.easeSpatial,
                width: 3,
                height: selected ? 20 : 0,
                decoration: BoxDecoration(
                  color: item.featured ? v3.aiContent.accent : v3.actionPrimary,
                  borderRadius: BorderRadius.circular(AuroraRadius.pill),
                ),
              ),
        SizedBox(width: selected ? AuroraSpace.xs : 0),
        Icon(
          selected ? item.selectedIcon : item.icon,
          color: fg,
          size: AuroraIconSize.md,
        ),
        const SizedBox(width: AuroraSpace.sm),
        Expanded(
          child: Text(
            item.label,
            style: v3.typography.labelLarge.copyWith(
              color: fg,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ],
    );
    final tileDecoration = BoxDecoration(
      color: bg,
      border: _focused ? Border.all(color: v3.focusRing, width: 2) : border,
      borderRadius: BorderRadius.circular(AuroraRadius.md),
    );
    final tileConstraints = const BoxConstraints(
      minHeight: AuroraV3Theme.minTouchTarget,
    );
    const tilePadding = EdgeInsets.symmetric(
      horizontal: AuroraSpace.sm,
      vertical: AuroraSpace.xs,
    );

    return Tooltip(
      message: accessibleName,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        selected: selected,
        label: accessibleName,
        onTap: _activate,
        excludeSemantics: true,
        child: FocusableActionDetector(
          mouseCursor: SystemMouseCursors.click,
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
            onTap: _activate,
            child: AnimatedBuilder(
              animation: _spring,
              builder: (context, child) => Transform.scale(
                scale: _spring.value.clamp(0.94, 1.04),
                child: child,
              ),
              child: duration == Duration.zero
                  ? Container(
                      constraints: tileConstraints,
                      padding: tilePadding,
                      decoration: tileDecoration,
                      child: row,
                    )
                  : AnimatedContainer(
                      duration: duration,
                      curve: AuroraV3Motion.easeOut,
                      constraints: tileConstraints,
                      padding: tilePadding,
                      decoration: tileDecoration,
                      child: row,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// 12. Bottom Sheet
// ============================================================================

/// Opens an Aurora 3.0 modal bottom sheet with drag handle, keyboard safe area,
/// and reduced-motion aware transition.
Future<T?> showAuroraV3BottomSheet<T>(
  BuildContext context, {
  required String title,
  String? subtitle,
  required WidgetBuilder builder,
}) {
  final v3 = AuroraV3Theme.of(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: v3.scrim,
    elevation: 0,
    sheetAnimationStyle: AuroraMotion.sheet.style(context),
    builder: (context) => AuroraV3BottomSheet(
      title: title,
      subtitle: subtitle,
      child: builder(context),
    ),
  );
}

class AuroraV3BottomSheet extends StatelessWidget {
  const AuroraV3BottomSheet({
    super.key,
    required this.title,
    this.subtitle,
    required this.child,
  });

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final bottomInset =
        MediaQuery.viewInsetsOf(context).bottom +
        MediaQuery.paddingOf(context).bottom;
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      namesRoute: true,
      label: title,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AuroraSpace.xs,
          AuroraSpace.xl,
          AuroraSpace.xs,
          AuroraSpace.xs + bottomInset,
        ),
        child: Container(
          padding: const EdgeInsets.fromLTRB(
            AuroraSpace.lg,
            AuroraSpace.sm,
            AuroraSpace.lg,
            AuroraSpace.lg,
          ),
          decoration: BoxDecoration(
            color: v3.surfaceElevated,
            borderRadius: BorderRadius.circular(AuroraRadius.xxl),
            border: Border.all(color: v3.borderSubtle),
            boxShadow: v3.elevation.floating,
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
                    color: v3.borderStrong.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(AuroraRadius.pill),
                  ),
                ),
              ),
              const SizedBox(height: AuroraSpace.md),
              Text(title, style: v3.typography.headline),
              if (subtitle != null) ...[
                const SizedBox(height: AuroraSpace.xxs),
                Text(subtitle!, style: v3.typography.body),
              ],
              const SizedBox(height: AuroraSpace.md),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// 13. Dialog
// ============================================================================

/// Opens an Aurora 3.0 dialog with consistent surface, typography, and accessible actions.
Future<T?> showAuroraV3Dialog<T>(
  BuildContext context, {
  required String title,
  required String message,
  IconData? icon,
  AuroraSemanticTone? tone,
  required String confirmLabel,
  String? cancelLabel,
  VoidCallback? onConfirm,
}) {
  final v3 = AuroraV3Theme.of(context);
  return showDialog<T>(
    context: context,
    barrierColor: v3.scrim,
    builder: (context) => AuroraV3Dialog(
      title: title,
      message: message,
      icon: icon,
      tone: tone,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      onConfirm: onConfirm,
    ),
  );
}

class AuroraV3Dialog extends StatelessWidget {
  const AuroraV3Dialog({
    super.key,
    required this.title,
    required this.message,
    this.icon,
    this.tone,
    required this.confirmLabel,
    this.cancelLabel,
    this.onConfirm,
  });

  final String title;
  final String message;
  final IconData? icon;
  final AuroraSemanticTone? tone;
  final String confirmLabel;
  final String? cancelLabel;
  final VoidCallback? onConfirm;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final role = tone ?? v3.learningProgress;
    return Dialog(
      backgroundColor: v3.surfaceElevated,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AuroraRadius.xl),
        side: BorderSide(color: v3.borderSubtle),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AuroraSpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (icon != null) ...[
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: role.surface,
                  borderRadius: BorderRadius.circular(AuroraRadius.sm),
                  border: Border.all(color: role.border),
                ),
                child: Icon(icon, color: role.foreground, size: 22),
              ),
              const SizedBox(height: AuroraSpace.md),
            ],
            Text(title, style: v3.typography.titleLarge),
            const SizedBox(height: AuroraSpace.xs),
            Text(message, style: v3.typography.body),
            const SizedBox(height: AuroraSpace.lg),
            Wrap(
              spacing: AuroraSpace.xs,
              runSpacing: AuroraSpace.xs,
              alignment: WrapAlignment.end,
              children: [
                if (cancelLabel != null)
                  AuroraAnimatedButton(
                    label: cancelLabel!,
                    style: AuroraAnimatedButtonStyle.secondary,
                    onPressed: () => Navigator.of(context).pop(false),
                  ),
                AuroraAnimatedButton(
                  label: confirmLabel,
                  style: AuroraAnimatedButtonStyle.primary,
                  onPressed: () {
                    onConfirm?.call();
                    Navigator.of(context).pop(true);
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// 14. Empty State & 15. Error State
// ============================================================================

/// Calm, constructive empty state card explaining what will appear once real data exists.
class AuroraV3EmptyState extends StatelessWidget {
  const AuroraV3EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
    this.tone,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;
  final AuroraSemanticTone? tone;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final role = tone ?? v3.learningProgress;
    return AuroraLearningCard(
      variant: AuroraCardVariant.subtle,
      padding: const EdgeInsets.all(AuroraSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: role.surface,
              borderRadius: BorderRadius.circular(AuroraRadius.sm),
              border: Border.all(color: role.border),
            ),
            child: Icon(icon, color: role.foreground, size: AuroraIconSize.md),
          ),
          const SizedBox(height: AuroraSpace.sm),
          Semantics(
            header: true,
            child: Text(title, style: v3.typography.title),
          ),
          const SizedBox(height: AuroraSpace.xxs),
          Text(message, style: v3.typography.body),
          if (action != null) ...[
            const SizedBox(height: AuroraSpace.md),
            action!,
          ],
        ],
      ),
    );
  }
}

/// Actionable, live-region error state with semantic crimson framing.
class AuroraV3ErrorState extends StatelessWidget {
  const AuroraV3ErrorState({
    super.key,
    required this.title,
    required this.message,
    this.retryLabel,
    this.onRetry,
  });

  final String title;
  final String message;
  final String? retryLabel;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    return Semantics(
      liveRegion: true,
      container: true,
      child: AuroraLearningCard(
        variant: AuroraCardVariant.tinted,
        tone: v3.mistake,
        padding: const EdgeInsets.all(AuroraSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(
                  Icons.cloud_off_rounded,
                  color: v3.mistake.foreground,
                  size: AuroraIconSize.md,
                ),
                const SizedBox(width: AuroraSpace.xs),
                Expanded(
                  child: Text(
                    title,
                    style: v3.typography.title.copyWith(
                      color: v3.mistake.foreground,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AuroraSpace.xs),
            Text(
              message,
              style: v3.typography.body.copyWith(color: v3.textPrimary),
            ),
            if (onRetry != null && retryLabel != null) ...[
              const SizedBox(height: AuroraSpace.md),
              AuroraAnimatedButton(
                label: retryLabel!,
                icon: Icons.refresh_rounded,
                style: AuroraAnimatedButtonStyle.secondary,
                onPressed: onRetry,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// 16. Loading Skeletons
// ============================================================================

/// Structured card loading skeleton preserving layout rhythm without visual jumps.
class AuroraCardSkeleton extends StatelessWidget {
  const AuroraCardSkeleton({super.key, this.lines = 3, this.label = 'Loading'});

  final int lines;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      label: label,
      child: AuroraLearningCard(
        variant: AuroraCardVariant.outlined,
        padding: const EdgeInsets.all(AuroraSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AuroraShimmerSkeleton(width: 110, height: 14),
            const SizedBox(height: AuroraSpace.sm),
            const AuroraShimmerSkeleton(width: 220, height: 22),
            for (var i = 0; i < lines; i++) ...[
              const SizedBox(height: AuroraSpace.xs),
              AuroraShimmerSkeleton(
                width: i == lines - 1 ? 160 : double.infinity,
                height: 14,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// 17. Achievement Card
// ============================================================================

/// Honest milestone / achievement card backed strictly by real learner activity.
class AuroraAchievementCard extends StatelessWidget {
  const AuroraAchievementCard({
    super.key,
    required this.title,
    required this.metric,
    required this.subtitle,
    required this.icon,
    this.celebrate = false,
    this.tone,
    this.onTap,
  });

  final String title;
  final String metric;
  final String subtitle;
  final IconData icon;
  final bool celebrate;
  final AuroraSemanticTone? tone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final role = tone ?? v3.mastery;
    return AuroraSuccessPulse(
      celebrate: celebrate,
      color: role.accent,
      child: AuroraLearningCard(
        variant: AuroraCardVariant.tinted,
        tone: role,
        padding: const EdgeInsets.all(AuroraSpace.md),
        onTap: onTap,
        semanticLabel: '$title: $metric. $subtitle',
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: v3.surface,
                borderRadius: BorderRadius.circular(AuroraRadius.sm),
                border: Border.all(color: role.border),
              ),
              child: Icon(
                icon,
                color: role.foreground,
                size: AuroraIconSize.md,
              ),
            ),
            const SizedBox(width: AuroraSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: v3.typography.caption.copyWith(
                      color: role.foreground,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    metric,
                    style: v3.typography.numeric.copyWith(
                      color: v3.textPrimary,
                    ),
                  ),
                  Text(subtitle, style: v3.typography.caption),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// 18. Chart Container
// ============================================================================

/// Clean analytical container for bars or sparklines with accessible summary text.
class AuroraChartContainer extends StatelessWidget {
  const AuroraChartContainer({
    super.key,
    required this.title,
    required this.summary,
    required this.values,
    required this.labels,
    this.accentColor,
    this.trailing,
  });

  final String title;
  final String summary;
  final List<double> values;
  final List<String> labels;
  final Color? accentColor;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final barColor = accentColor ?? v3.learningProgress.accent;
    return Semantics(
      container: true,
      label: '$title. $summary',
      excludeSemantics: true,
      child: AuroraLearningCard(
        variant: AuroraCardVariant.outlined,
        padding: const EdgeInsets.all(AuroraSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: v3.typography.title),
                      const SizedBox(height: 2),
                      Text(summary, style: v3.typography.caption),
                    ],
                  ),
                ),
                ?trailing,
              ],
            ),
            const SizedBox(height: AuroraSpace.md),
            SizedBox(
              height: 112,
              width: double.infinity,
              child: CustomPaint(
                painter: _V3BarChartPainter(
                  values: values,
                  barColor: barColor,
                  peakColor: v3.mastery.accent,
                  gridColor: v3.divider,
                ),
              ),
            ),
            if (labels.isNotEmpty) ...[
              const SizedBox(height: AuroraSpace.xs),
              Row(
                children: [
                  for (final label in labels)
                    Expanded(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: v3.typography.caption.copyWith(fontSize: 11),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _V3BarChartPainter extends CustomPainter {
  const _V3BarChartPainter({
    required this.values,
    required this.barColor,
    required this.peakColor,
    required this.gridColor,
  });

  final List<double> values;
  final Color barColor;
  final Color peakColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final maxVal = values.reduce(math.max).clamp(1e-6, double.infinity);
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i <= 2; i++) {
      final y = size.height * i / 2;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    final slot = size.width / values.length;
    final barWidth = (slot * 0.44).clamp(6.0, 28.0);
    for (var i = 0; i < values.length; i++) {
      final ratio = (values[i] / maxVal).clamp(0.0, 1.0);
      final h = math.max(4.0, size.height * ratio);
      final x = slot * i + (slot - barWidth) / 2;
      final isLatest = i == values.length - 1;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, size.height - h, barWidth, h),
          const Radius.circular(6),
        ),
        Paint()..color = isLatest ? peakColor : barColor,
      );
    }
  }

  @override
  bool shouldRepaint(_V3BarChartPainter old) =>
      old.values != values ||
      old.barColor != barColor ||
      old.peakColor != peakColor ||
      old.gridColor != gridColor;
}

// ============================================================================
// 19. Reusable Future Interactive Learning Pattern (Labs, Playgrounds, Graphs)
// ============================================================================

enum AuroraLabKind { scienceLab, mathPlayground, knowledgeGraph }

/// Reusable visual pattern reserved for future interactive learning modules
/// (Science Laboratories, Mathematical Playgrounds, and Knowledge Graphs).
/// Kept purely as a design-system primitive until backed by real modules.
class AuroraLabPatternCard extends StatelessWidget {
  const AuroraLabPatternCard({
    super.key,
    required this.kind,
    required this.title,
    required this.description,
    required this.badgeLabel,
    this.onTap,
  });

  final AuroraLabKind kind;
  final String title;
  final String description;
  final String badgeLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final (icon, tone) = switch (kind) {
      AuroraLabKind.scienceLab => (Icons.science_outlined, v3.simulation),
      AuroraLabKind.mathPlayground => (Icons.functions_rounded, v3.aiContent),
      AuroraLabKind.knowledgeGraph => (Icons.hub_outlined, v3.verifiedEvidence),
    };
    return AuroraLearningCard(
      variant: AuroraCardVariant.tinted,
      tone: tone,
      padding: const EdgeInsets.all(AuroraSpace.md),
      onTap: onTap,
      semanticLabel: '$title. $description',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: v3.surface,
              borderRadius: BorderRadius.circular(AuroraRadius.sm),
              border: Border.all(color: tone.border),
            ),
            child: Icon(icon, color: tone.foreground, size: AuroraIconSize.md),
          ),
          const SizedBox(width: AuroraSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AuroraBadge(label: badgeLabel, tone: tone),
                const SizedBox(height: AuroraSpace.xs),
                Text(title, style: v3.typography.title),
                const SizedBox(height: 2),
                Text(description, style: v3.typography.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Section Header for Aurora 3.0 Screens
// ============================================================================

/// Clean editorial section heading with optional overline and trailing action.
class AuroraV3SectionHeader extends StatelessWidget {
  const AuroraV3SectionHeader({
    super.key,
    required this.title,
    this.overline,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? overline;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (overline != null) ...[
          Text(overline!, style: v3.typography.overline),
          const SizedBox(height: 2),
        ],
        Text(title, style: v3.typography.titleLarge),
      ],
    );
    final action = actionLabel != null && onAction != null
        ? TextButton(
            onPressed: () {
              AuroraHaptics.trigger(AuroraHapticKind.selection);
              onAction!();
            },
            style: TextButton.styleFrom(
              foregroundColor: v3.actionText,
              padding: const EdgeInsets.symmetric(
                horizontal: AuroraSpace.xs,
                vertical: AuroraSpace.xs,
              ),
              minimumSize: const Size(48, 40),
            ),
            child: Text(
              actionLabel!,
              style: v3.typography.label.copyWith(color: v3.actionText),
            ),
          )
        : null;
    if (action == null) {
      return Semantics(header: true, child: heading);
    }
    if (auroraLargeText(context)) {
      return Semantics(
        header: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [heading, action],
        ),
      );
    }
    return Semantics(
      header: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(child: heading),
          const SizedBox(width: AuroraSpace.xs),
          Flexible(flex: 0, child: action),
        ],
      ),
    );
  }
}

// ============================================================================
// 19. AI Teacher Identity Emblem (U-02B)
// ============================================================================

/// Distinctive Aurora 3.0 AI Teacher emblem with layered Violet + Emerald core and
/// calm one-shot bloom entrance. Settles instantaneously under reduced motion or
/// lightweight appearance with zero looping tickers.
class AuroraTeacherIdentity extends StatefulWidget {
  const AuroraTeacherIdentity({super.key, this.size = 64, this.active = false});

  final double size;
  final bool active;

  @override
  State<AuroraTeacherIdentity> createState() => _AuroraTeacherIdentityState();
}

class _AuroraTeacherIdentityState extends State<AuroraTeacherIdentity>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, value: 1);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final duration = AuroraV3Motion.resolve(context, AuroraV3Motion.progress);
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
    final v3 = AuroraV3Theme.of(context);
    final size = widget.size;
    final core = RepaintBoundary(
      child: ExcludeSemantics(
        child: Container(
          width: size,
          height: size,
          padding: EdgeInsets.all(size * 0.09),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: v3.aiContent.surface,
            border: Border.all(
              color: widget.active ? v3.aiContent.accent : v3.aiContent.border,
              width: widget.active ? 1.75 : 1.25,
            ),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: v3.isDark
                    ? [
                        v3.aiContent.accent,
                        const Color(0xFF4C39B8),
                        const Color(0xFF0E3E35),
                      ]
                    : [
                        v3.aiContent.foreground,
                        const Color(0xFF342E8F),
                        const Color(0xFF092E28),
                      ],
              ),
            ),
            child: Icon(
              Icons.auto_awesome_rounded,
              color: Colors.white,
              size: size * 0.42,
            ),
          ),
        ),
      ),
    );
    if (!auroraMotionActive(context)) return core;
    return AnimatedBuilder(
      animation: _controller,
      child: core,
      builder: (context, child) {
        final t = AuroraV3Motion.easeOut.transform(_controller.value);
        return Opacity(
          opacity: (0.4 + 0.6 * t).clamp(0.0, 1.0),
          child: Transform.scale(scale: 0.88 + 0.12 * t, child: child),
        );
      },
    );
  }
}

// ============================================================================
// 20. Reusable Learning-Mode Selector (R-02 Contract-Ready)
// ============================================================================

/// Descriptor for an AI Teacher learning mode. Only modes backed by real server
/// intelligence should be marked [available] = true.
@immutable
class AuroraLearningModeOption {
  const AuroraLearningModeOption({
    required this.id,
    required this.label,
    required this.icon,
    this.description,
    this.available = true,
  });

  final String id;
  final String label;
  final IconData icon;
  final String? description;
  final bool available;
}

/// Reusable tactile selector for supported AI Teacher learning modes.
/// Guarantees >= 48dp accessible touch targets and respects reduced motion.
class AuroraLearningModeSelector extends StatelessWidget {
  const AuroraLearningModeSelector({
    super.key,
    required this.modes,
    required this.selectedId,
    required this.onSelected,
  });

  final List<AuroraLearningModeOption> modes;
  final String selectedId;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final duration = AuroraV3Motion.resolve(context, AuroraV3Motion.fast);
    return Wrap(
      spacing: AuroraSpace.xs,
      runSpacing: AuroraSpace.xs,
      children: [
        for (final mode in modes)
          Semantics(
            button: true,
            selected: mode.id == selectedId,
            enabled: mode.available,
            label: mode.description == null
                ? mode.label
                : '${mode.label}. ${mode.description}',
            excludeSemantics: true,
            onTap: mode.available
                ? () {
                    AuroraHaptics.trigger(AuroraHapticKind.selection);
                    onSelected(mode.id);
                  }
                : null,
            child: InkWell(
              borderRadius: BorderRadius.circular(AuroraRadius.pill),
              onTap: mode.available
                  ? () {
                      AuroraHaptics.trigger(AuroraHapticKind.selection);
                      onSelected(mode.id);
                    }
                  : null,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: AuroraV3Theme.minTouchTarget,
                ),
                child: AnimatedContainer(
                  duration: duration,
                  curve: AuroraV3Motion.easeOut,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AuroraSpace.md,
                    vertical: AuroraSpace.xs,
                  ),
                  decoration: BoxDecoration(
                    color: mode.id == selectedId
                        ? v3.aiContent.surface
                        : v3.surface,
                    borderRadius: BorderRadius.circular(AuroraRadius.pill),
                    border: Border.all(
                      color: mode.id == selectedId
                          ? v3.aiContent.accent
                          : v3.borderSubtle,
                      width: mode.id == selectedId ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        mode.icon,
                        size: AuroraIconSize.sm,
                        color: !mode.available
                            ? v3.textTertiary
                            : mode.id == selectedId
                            ? v3.aiContent.foreground
                            : v3.textSecondary,
                      ),
                      const SizedBox(width: AuroraSpace.xs),
                      Text(
                        mode.label,
                        style: v3.typography.label.copyWith(
                          color: !mode.available
                              ? v3.textTertiary
                              : mode.id == selectedId
                              ? v3.aiContent.foreground
                              : v3.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// ============================================================================
// 21. Reusable Mathematical Display Components (U-02B)
// ============================================================================

/// High-clarity mathematical / chemical equation display with tabular figures,
/// Bangla + English numeral legibility, and selectable text.
class AuroraMathExpressionView extends StatelessWidget {
  const AuroraMathExpressionView({
    super.key,
    required this.expression,
    this.label,
    this.tone,
    this.prominent = false,
  });

  final String expression;
  final String? label;
  final AuroraSemanticTone? tone;
  final bool prominent;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final role = tone ?? v3.simulation;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: AuroraSpace.md,
        vertical: prominent ? AuroraSpace.md : AuroraSpace.sm,
      ),
      decoration: BoxDecoration(
        color: prominent ? role.surface : v3.surfaceSubtle,
        borderRadius: BorderRadius.circular(AuroraRadius.md),
        border: Border.all(
          color: prominent ? role.border : v3.borderSubtle,
          width: prominent ? 1.25 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (label != null) ...[
            Text(
              label!,
              style: v3.typography.caption.copyWith(
                color: prominent ? role.foreground : v3.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AuroraSpace.xxs),
          ],
          SelectionArea(
            child: Text(
              expression,
              style:
                  (prominent ? v3.typography.titleLarge : v3.typography.title)
                      .copyWith(
                        color: prominent ? role.foreground : v3.textPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        height: 1.4,
                      ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Numbered mathematical derivation step card with clear tabular step badge and
/// selectable step text for English and Bangla equations.
class AuroraMathStepCard extends StatelessWidget {
  const AuroraMathStepCard({
    super.key,
    required this.stepNumber,
    required this.text,
  });

  final String stepNumber;
  final String text;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AuroraSpace.md,
        vertical: AuroraSpace.sm,
      ),
      decoration: BoxDecoration(
        color: v3.surfaceSubtle,
        borderRadius: BorderRadius.circular(AuroraRadius.md),
        border: Border.all(color: v3.borderSubtle),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: v3.learningProgress.surface,
              borderRadius: BorderRadius.circular(AuroraRadius.xs),
              border: Border.all(color: v3.learningProgress.border),
            ),
            child: Text(
              stepNumber,
              style: v3.typography.label.copyWith(
                color: v3.learningProgress.foreground,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: AuroraSpace.sm),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: SelectionArea(
                child: Text(
                  text,
                  style: v3.typography.bodyLarge.copyWith(
                    color: v3.textPrimary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tactile math-symbol insertion strip for effortless equation typing on phones.
/// Every button guarantees >= 48dp accessible hit area.
class AuroraMathSymbolBar extends StatelessWidget {
  const AuroraMathSymbolBar({
    super.key,
    required this.controller,
    this.enabled = true,
  });

  final TextEditingController controller;
  final bool enabled;

  static const _symbols = ['+', '−', '×', '÷', '=', '^', '(', ')', '%', 'x'];

  void _insert(String symbol) {
    final value = controller.value;
    final text = value.text;
    final start = value.selection.start < 0
        ? text.length
        : value.selection.start;
    final end = value.selection.end < 0 ? text.length : value.selection.end;
    final next = text.replaceRange(start, end, symbol);
    controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + symbol.length),
    );
    AuroraHaptics.trigger(AuroraHapticKind.selection);
  }

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < _symbols.length; i++) ...[
            if (i > 0) const SizedBox(width: AuroraSpace.xxs),
            Semantics(
              button: true,
              enabled: enabled,
              label: _symbols[i],
              excludeSemantics: true,
              onTap: enabled ? () => _insert(_symbols[i]) : null,
              child: InkWell(
                borderRadius: BorderRadius.circular(AuroraRadius.sm),
                onTap: enabled ? () => _insert(_symbols[i]) : null,
                child: Container(
                  constraints: const BoxConstraints(
                    minWidth: AuroraV3Theme.minTouchTarget,
                    minHeight: AuroraV3Theme.minTouchTarget,
                  ),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: enabled ? v3.surface : v3.surfaceSubtle,
                    borderRadius: BorderRadius.circular(AuroraRadius.sm),
                    border: Border.all(color: v3.borderSubtle),
                  ),
                  child: Text(
                    _symbols[i],
                    style: v3.typography.title.copyWith(
                      color: enabled ? v3.textPrimary : v3.textTertiary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Truthful capability state of a textbook or document in Adhyay AI.
/// Distinctly separates AI-enabled textbooks, downloadable official editions,
/// private local PDFs, external NCTB links, and unavailable resources.
enum AuroraBookAccessStatus {
  aiEnabled,
  readyToAdd,
  localOnly,
  officialExternal,
  unavailable,
}

/// Concise, semantic badge showing what the learner can do with a textbook or PDF now.
class AuroraAvailabilityPill extends StatelessWidget {
  const AuroraAvailabilityPill({
    super.key,
    required this.status,
    required this.label,
  });

  final AuroraBookAccessStatus status;
  final String label;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final (tone, icon) = switch (status) {
      AuroraBookAccessStatus.aiEnabled => (
        v3.verifiedEvidence,
        Icons.verified_outlined,
      ),
      AuroraBookAccessStatus.readyToAdd => (
        v3.aiContent,
        Icons.download_for_offline_outlined,
      ),
      AuroraBookAccessStatus.localOnly => (
        v3.learningProgress,
        Icons.phonelink_lock_outlined,
      ),
      AuroraBookAccessStatus.officialExternal => (
        v3.warning,
        Icons.open_in_new_rounded,
      ),
      AuroraBookAccessStatus.unavailable => (v3.mistake, Icons.block_outlined),
    };
    return AuroraBadge(label: label, tone: tone, icon: icon);
  }
}

/// Tasteful, unmistakably generic subject-based book jacket illustration.
/// Never mimics or fabricates an official NCTB cover image.
class AuroraBookJacket extends StatelessWidget {
  const AuroraBookJacket({
    super.key,
    required this.subjectKey,
    this.gradeLabel,
    this.compact = false,
    this.height,
    this.width,
  });

  /// Subject family or book identifier used to pick a deterministic subject tint & glyph.
  final String subjectKey;

  /// Optional concise grade pill shown on the jacket spine area (e.g. "Class 7").
  final String? gradeLabel;

  /// Compact spine/thumbnail layout for shelves and catalogues vs wide hero banner.
  final bool compact;
  final double? height;
  final double? width;

  static (Color, Color, IconData) _themeFor(String raw, AuroraV3Theme v3) {
    final key = raw.toLowerCase();
    if (key.contains('math') || key.contains('গণিত')) {
      return (
        const Color(0xFF0B3B49),
        v3.simulation.accent,
        Icons.functions_rounded,
      );
    }
    if (key.contains('science') ||
        key.contains('bio') ||
        key.contains('chem') ||
        key.contains('phy') ||
        key.contains('বিজ্ঞান')) {
      return (
        const Color(0xFF092E28),
        v3.verifiedEvidence.accent,
        Icons.science_outlined,
      );
    }
    if (key.contains('ict') ||
        key.contains('digital') ||
        key.contains('তথ্য')) {
      return (
        const Color(0xFF1F1B4D),
        v3.aiContent.accent,
        Icons.memory_rounded,
      );
    }
    if (key.contains('bangla') ||
        key.contains('english') ||
        key.contains('lit') ||
        key.contains('বাংলা') ||
        key.contains('ইংরেজি')) {
      return (
        const Color(0xFF3E2412),
        v3.warning.accent,
        Icons.menu_book_rounded,
      );
    }
    if (key.contains('hist') ||
        key.contains('geo') ||
        key.contains('social') ||
        key.contains('bgs') ||
        key.contains('ইতিহাস') ||
        key.contains('ভূগোল')) {
      return (const Color(0xFF1D352B), v3.mastery.accent, Icons.public_rounded);
    }
    final hash = key.codeUnits.fold<int>(0, (s, c) => s + c);
    return switch (hash % 4) {
      0 => (
        const Color(0xFF092E28),
        v3.verifiedEvidence.accent,
        Icons.auto_stories_outlined,
      ),
      1 => (
        const Color(0xFF0B3B49),
        v3.simulation.accent,
        Icons.menu_book_outlined,
      ),
      2 => (
        const Color(0xFF1F1B4D),
        v3.aiContent.accent,
        Icons.school_outlined,
      ),
      _ => (
        const Color(0xFF2F2816),
        v3.warning.accent,
        Icons.import_contacts_outlined,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final (base, accent, icon) = _themeFor(subjectKey, v3);
    final resolvedHeight = height ?? (compact ? 64.0 : 124.0);
    final resolvedWidth = width ?? (compact ? 50.0 : double.infinity);
    final radius = compact ? AuroraRadius.sm : AuroraRadius.lg;

    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox(
          width: resolvedWidth,
          height: resolvedHeight,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: Stack(
              fit: StackFit.expand,
              children: [
                CustomPaint(
                  painter: _AuroraBookJacketPainter(
                    base: base,
                    accent: accent,
                    compact: compact,
                  ),
                ),
                if (compact)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Icon(
                        icon,
                        size: 22,
                        color: Colors.white.withValues(alpha: 0.92),
                      ),
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AuroraSpace.xl,
                      AuroraSpace.md,
                      AuroraSpace.md,
                      AuroraSpace.md,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(
                              AuroraRadius.md,
                            ),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.24),
                            ),
                          ),
                          child: Icon(
                            icon,
                            size: 24,
                            color: Colors.white.withValues(alpha: 0.95),
                          ),
                        ),
                        const SizedBox(width: AuroraSpace.sm),
                        if (gradeLabel != null)
                          Flexible(
                            child: Align(
                              alignment: AlignmentDirectional.bottomEnd,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AuroraSpace.sm,
                                  vertical: AuroraSpace.xxs,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.24),
                                  borderRadius: BorderRadius.circular(
                                    AuroraRadius.pill,
                                  ),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.24),
                                  ),
                                ),
                                child: Text(
                                  gradeLabel!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: v3.typography.caption.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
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

class _AuroraBookJacketPainter extends CustomPainter {
  const _AuroraBookJacketPainter({
    required this.base,
    required this.accent,
    required this.compact,
  });

  final Color base;
  final Color accent;
  final bool compact;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final blended = Color.alphaBlend(accent.withValues(alpha: 0.32), base);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [base, blended],
        ).createShader(rect),
    );

    // Subtle tactile spine band on the left edge.
    final spineWidth = compact ? 7.0 : 16.0;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, spineWidth, size.height),
      Paint()..color = Colors.black.withValues(alpha: 0.18),
    );
    final rulePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(spineWidth, 0),
      Offset(spineWidth, size.height),
      rulePaint,
    );

    // Subtle geometric contour rings inspired by Aurora botanical lines.
    final ringPaint = Paint()
      ..color = accent.withValues(alpha: 0.26)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final center = Offset(size.width * 0.84, size.height * 0.22);
    final ringCount = compact ? 3 : 6;
    for (var i = 1; i <= ringCount; i++) {
      canvas.drawCircle(center, i * (compact ? 11.0 : 22.0), ringPaint);
    }
  }

  @override
  bool shouldRepaint(_AuroraBookJacketPainter oldDelegate) =>
      base != oldDelegate.base ||
      accent != oldDelegate.accent ||
      compact != oldDelegate.compact;
}

/// Calm, truthful linear reading progress indicator for a book or section.
/// Respects reduced motion and never fabricates mastery or percentages.
class AuroraReadingProgressBar extends StatelessWidget {
  const AuroraReadingProgressBar({
    super.key,
    required this.progress,
    this.label,
    this.trailingLabel,
    this.tone,
    this.height = 6,
  });

  /// Clamped 0.0..1.0 real progress ratio (e.g. current stop / total stops, or scroll ratio).
  final double progress;
  final String? label;
  final String? trailingLabel;
  final AuroraSemanticTone? tone;
  final double height;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final activeTone = tone ?? v3.learningProgress;
    final clamped = progress.clamp(0.0, 1.0);
    final duration = AuroraV3Motion.resolve(context, AuroraV3Motion.standard);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (label != null || trailingLabel != null) ...[
          Row(
            children: [
              if (label != null)
                Expanded(
                  child: Text(
                    label!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: v3.typography.caption.copyWith(
                      color: v3.textSecondary,
                    ),
                  ),
                ),
              if (trailingLabel != null) ...[
                const SizedBox(width: AuroraSpace.xs),
                Text(
                  trailingLabel!,
                  style: v3.typography.caption.copyWith(
                    color: activeTone.foreground,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: AuroraSpace.xxs),
        ],
        ClipRRect(
          borderRadius: BorderRadius.circular(AuroraRadius.pill),
          child: SizedBox(
            height: height,
            child: ColoredBox(
              color: activeTone.surface,
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: duration == Duration.zero
                    ? FractionallySizedBox(
                        widthFactor: clamped,
                        heightFactor: 1,
                        child: ColoredBox(color: activeTone.accent),
                      )
                    : TweenAnimationBuilder<double>(
                        tween: Tween<double>(end: clamped),
                        duration: duration,
                        curve: AuroraV3Motion.easeSpatial,
                        builder: (_, value, _) => FractionallySizedBox(
                          widthFactor: value,
                          heightFactor: 1,
                          child: ColoredBox(color: activeTone.accent),
                        ),
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// 22. U-02D Practice, Examination, Analytics & Flashcard Primitives
// ============================================================================

/// Compact semantic pill showing an icon, label, and tabular count so outcomes
/// never depend on red/green color alone.
class AuroraBreakdownPill extends StatelessWidget {
  const AuroraBreakdownPill({
    super.key,
    required this.icon,
    required this.label,
    required this.tone,
    this.onHero = false,
  });

  final IconData icon;
  final String label;
  final AuroraSemanticTone tone;
  final bool onHero;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final bg = onHero ? tone.accent.withValues(alpha: 0.18) : tone.surface;
    final border = onHero ? tone.accent.withValues(alpha: 0.36) : tone.border;
    final fg = onHero ? v3.heroText : tone.foreground;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AuroraSpace.sm,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AuroraRadius.pill),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: onHero ? tone.accent : fg),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: v3.typography.label.copyWith(
                color: fg,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Server-authoritative timed exam countdown badge with tabular numerals and
/// urgent semantic shift when under one minute.
class AuroraExamTimerBadge extends StatelessWidget {
  const AuroraExamTimerBadge({
    super.key,
    required this.label,
    required this.urgent,
    this.warning = false,
  });

  final String label;
  final bool urgent;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final tone = urgent
        ? v3.mistake
        : warning
        ? v3.warning
        : v3.learningProgress;
    return Semantics(
      liveRegion: urgent,
      label: label,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AuroraSpace.sm,
          vertical: 6,
        ),
        decoration: BoxDecoration(
          color: tone.surface,
          borderRadius: BorderRadius.circular(AuroraRadius.pill),
          border: Border.all(color: tone.border, width: urgent ? 1.5 : 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              urgent ? Icons.timer_rounded : Icons.hourglass_bottom_rounded,
              size: 16,
              color: tone.foreground,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: v3.typography.label.copyWith(
                color: tone.foreground,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Structured metric tile for Learning Analytics and Practice summaries.
class AuroraMetricTile extends StatelessWidget {
  const AuroraMetricTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.tone,
    this.subtitle,
  });

  final String label;
  final String value;
  final IconData icon;
  final AuroraSemanticTone? tone;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final role = tone ?? v3.learningProgress;
    return Semantics(
      container: true,
      label: '$label: $value${subtitle == null ? '' : '. $subtitle'}',
      excludeSemantics: true,
      child: AuroraLearningCard(
        variant: AuroraCardVariant.outlined,
        padding: const EdgeInsets.all(AuroraSpace.md),
        radius: AuroraRadius.md,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: role.surface,
                borderRadius: BorderRadius.circular(AuroraRadius.xs),
                border: Border.all(color: role.border),
              ),
              child: Icon(icon, size: 18, color: role.foreground),
            ),
            const SizedBox(height: AuroraSpace.sm),
            Text(
              value,
              style: v3.typography.numeric.copyWith(
                color: v3.textPrimary,
                fontSize: 24,
              ),
            ),
            const SizedBox(height: 2),
            Text(label, style: v3.typography.label),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(subtitle!, style: v3.typography.caption),
            ],
          ],
        ),
      ),
    );
  }
}

/// Horizontal accuracy / performance bar with tabular label and accessible summary.
class AuroraHorizontalBarMetric extends StatelessWidget {
  const AuroraHorizontalBarMetric({
    super.key,
    required this.label,
    required this.valueLabel,
    required this.fraction,
    this.tone,
    this.detail,
  });

  final String label;
  final String valueLabel;
  final double fraction;
  final AuroraSemanticTone? tone;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    final role = tone ?? v3.learningProgress;
    final clamped = fraction.clamp(0.0, 1.0);
    return Semantics(
      container: true,
      label: '$label: $valueLabel${detail == null ? '' : ', $detail'}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: v3.typography.titleSmall)),
              const SizedBox(width: AuroraSpace.xs),
              Text(
                valueLabel,
                style: v3.typography.label.copyWith(
                  color: role.foreground,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          if (detail != null) ...[
            const SizedBox(height: 2),
            Text(detail!, style: v3.typography.caption),
          ],
          const SizedBox(height: AuroraSpace.xs),
          AuroraAnimatedProgress(
            value: clamped,
            builder: (context, animated) => ClipRRect(
              borderRadius: BorderRadius.circular(AuroraRadius.pill),
              child: SizedBox(
                height: 8,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: role.surface),
                    FractionallySizedBox(
                      alignment: AlignmentDirectional.centerStart,
                      widthFactor: animated,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: role.accent,
                          borderRadius: BorderRadius.circular(
                            AuroraRadius.pill,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tactile flashcard surface with subtle perspective flip transition on reveal
/// that automatically collapses to an immediate content swap under reduced motion.
class AuroraFlashcardSurface extends StatelessWidget {
  const AuroraFlashcardSurface({
    super.key,
    required this.front,
    required this.back,
    required this.revealed,
    this.frontBadge,
    this.backBadge,
    this.weakBadge,
    this.onTapReveal,
  });

  final Widget front;
  final Widget back;
  final bool revealed;
  final String? frontBadge;
  final String? backBadge;
  final String? weakBadge;
  final VoidCallback? onTapReveal;

  Widget _face(
    BuildContext context, {
    required Key key,
    required bool isBack,
    required Widget body,
  }) {
    final v3 = AuroraV3Theme.of(context);
    final badgeLabel = isBack ? backBadge : frontBadge;
    return AuroraLearningCard(
      key: key,
      variant: isBack ? AuroraCardVariant.tinted : AuroraCardVariant.elevated,
      tone: isBack ? v3.verifiedEvidence : null,
      padding: const EdgeInsets.all(AuroraSpace.xl),
      radius: AuroraRadius.xl,
      onTap: isBack ? null : onTapReveal,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 220),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Wrap(
              spacing: AuroraSpace.xs,
              runSpacing: AuroraSpace.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (badgeLabel != null)
                  AuroraBadge(
                    label: badgeLabel,
                    icon: isBack
                        ? Icons.check_circle_outline_rounded
                        : Icons.style_outlined,
                    tone: isBack ? v3.verifiedEvidence : v3.aiContent,
                  ),
                if (weakBadge != null)
                  AuroraBadge(
                    label: weakBadge!,
                    icon: Icons.refresh_rounded,
                    tone: v3.warning,
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AuroraSpace.lg),
              child: body,
            ),
            const SizedBox(height: AuroraSpace.xs),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final face = revealed
        ? _face(
            context,
            key: const ValueKey('flashcard-back'),
            isBack: true,
            body: back,
          )
        : _face(
            context,
            key: const ValueKey('flashcard-front'),
            isBack: false,
            body: front,
          );
    if (auroraReducedMotion(context)) {
      return face;
    }
    return AnimatedSwitcher(
      duration: AuroraV3Motion.standard,
      switchInCurve: AuroraV3Motion.easeSpatial,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) {
        final rotate = Tween<double>(begin: math.pi / 2, end: 0).animate(
          CurvedAnimation(parent: animation, curve: AuroraV3Motion.easeSpatial),
        );
        return AnimatedBuilder(
          animation: rotate,
          child: child,
          builder: (context, child) {
            final angle = animation.status == AnimationStatus.reverse
                ? -rotate.value
                : rotate.value;
            final transform = Matrix4.identity()
              ..setEntry(3, 2, 0.0012)
              ..rotateY(angle);
            return Transform(
              alignment: Alignment.center,
              transform: transform,
              child: FadeTransition(opacity: animation, child: child),
            );
          },
        );
      },
      child: face,
    );
  }
}
