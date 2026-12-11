import 'package:flutter/material.dart';

import 'aurora_glass.dart';
import 'aurora_motion.dart';
import 'aurora_tokens.dart';

@immutable
class AuroraDestination {
  const AuroraDestination(this.icon, this.selectedIcon, this.label);

  final IconData icon, selectedIcon;
  final String label;
}

/// Bottom navigation for phones. Its form follows the concept: a floating pill (Forest), a
/// docked architectural bar (Obsidian) or a quiet floating strip with a light dot
/// (Celestial). Every destination is a 48-point button announcing its label and selection.
class AuroraNavigationBar extends StatelessWidget {
  const AuroraNavigationBar({
    super.key,
    required this.destinations,
    required this.index,
    required this.onSelect,
  });

  final List<AuroraDestination> destinations;
  final int index;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = AuroraTokens.of(context);
    final docked = t.concept == AuroraConcept.obsidian;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final items = Row(
      children: [
        for (var i = 0; i < destinations.length; i++)
          Expanded(
            child: _Item(destinations[i], i == index, () => onSelect(i)),
          ),
      ],
    );
    final bar = AuroraGlassPanel(
      strong: true,
      raised: !docked,
      radius: docked
          ? 0
          : (t.concept == AuroraConcept.forest ? 999 : t.radiusXl),
      padding: EdgeInsets.fromLTRB(6, 6, 6, docked ? 6 + bottom : 6),
      // Tab labels scale up to 130% (as platform tab bars do); beyond that the full label
      // is still announced to screen readers.
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: items,
      ),
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: docked
          ? bar
          : Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 12 + bottom),
              child: bar,
            ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item(this.d, this.selected, this.onTap);

  final AuroraDestination d;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = AuroraTokens.of(context);
    final color = selected ? t.accent : t.inkMuted;
    final radius = BorderRadius.circular(
      t.concept == AuroraConcept.obsidian ? t.radiusSm : 999,
    );
    return AuroraPressable(
      onPressed: onTap,
      radius: radius,
      selected: selected,
      semanticLabel: d.label,
      builder: (context, states) => AnimatedContainer(
        duration: auroraReducedMotion(context) ? Duration.zero : t.motionBase,
        curve: t.ease,
        constraints: const BoxConstraints(minHeight: AuroraTokens.minTouch),
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          borderRadius: radius,
          color: selected && t.concept == AuroraConcept.forest
              ? t.accentSoft
              : Colors.transparent,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              selected ? d.selectedIcon : d.icon,
              color: color,
              size: AuroraTokens.iconMd,
            ),
            const SizedBox(height: 3),
            if (t.concept == AuroraConcept.celestial)
              AnimatedContainer(
                duration: auroraReducedMotion(context)
                    ? Duration.zero
                    : t.motionBase,
                width: selected ? 5 : 0,
                height: 5,
                decoration: BoxDecoration(
                  color: t.highlight,
                  shape: BoxShape.circle,
                ),
              )
            else
              Text(
                d.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.caption.copyWith(
                  color: color,
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Side navigation for tablets and landscape: a glass column with an optional [leading]
/// (the assistant orb) and labelled destinations.
class AuroraNavigationRail extends StatelessWidget {
  const AuroraNavigationRail({
    super.key,
    required this.destinations,
    required this.index,
    required this.onSelect,
    this.leading,
    this.extended = false,
  });

  final List<AuroraDestination> destinations;
  final int index;
  final ValueChanged<int> onSelect;
  final Widget? leading;
  final bool extended;

  @override
  Widget build(BuildContext context) {
    final t = AuroraTokens.of(context);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: AuroraGlassPanel(
        strong: true,
        radius: t.radiusXl,
        padding: EdgeInsets.symmetric(
          vertical: t.space[5],
          horizontal: t.space[2],
        ),
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: SizedBox(
            width: extended ? 200 : 72,
            child: Column(
              crossAxisAlignment: extended
                  ? CrossAxisAlignment.stretch
                  : CrossAxisAlignment.center,
              children: [
                if (leading != null) ...[
                  Center(child: leading!),
                  SizedBox(height: t.space[6]),
                ],
                for (var i = 0; i < destinations.length; i++)
                  Padding(
                    padding: EdgeInsets.only(bottom: t.space[2]),
                    child: _RailItem(
                      destinations[i],
                      i == index,
                      extended,
                      () => onSelect(i),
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

class _RailItem extends StatelessWidget {
  const _RailItem(this.d, this.selected, this.extended, this.onTap);

  final AuroraDestination d;
  final bool selected, extended;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = AuroraTokens.of(context);
    final color = selected ? t.accent : t.inkMuted;
    final radius = BorderRadius.circular(t.radiusMd);
    return AuroraPressable(
      onPressed: onTap,
      radius: radius,
      selected: selected,
      semanticLabel: d.label,
      builder: (context, states) => AnimatedContainer(
        duration: auroraReducedMotion(context) ? Duration.zero : t.motionBase,
        curve: t.ease,
        constraints: const BoxConstraints(minHeight: 56),
        padding: EdgeInsets.symmetric(
          horizontal: t.space[3],
          vertical: t.space[2],
        ),
        decoration: BoxDecoration(
          borderRadius: radius,
          color: selected ? t.accentSoft : Colors.transparent,
        ),
        child: extended
            ? Row(
                children: [
                  Icon(selected ? d.selectedIcon : d.icon, color: color),
                  SizedBox(width: t.space[3]),
                  Expanded(
                    child: Text(d.label, style: t.label.copyWith(color: color)),
                  ),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(selected ? d.selectedIcon : d.icon, color: color),
                  const SizedBox(height: 4),
                  Text(
                    d.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.caption.copyWith(color: color, fontSize: 11),
                  ),
                ],
              ),
      ),
    );
  }
}
