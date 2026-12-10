import 'package:flutter/material.dart';

import '../../app/theme/theme.dart';
import '../../design/aurora/aurora_backdrop.dart';
import 'notices.dart';

/// Scrollable page body for a primary tab: large title, safe areas, and a centred
/// reading-width column on tablets. Primary tabs carry the profile action in the same place.
class TabPage extends StatelessWidget {
  const TabPage({
    super.key,
    required this.title,
    required this.children,
    this.eyebrow,
    this.showProfile = false,
    this.leading,
    this.bottom,
    this.aside = const [],
    this.atmospheric = false,
    this.maxContentWidth = Space.maxContentWidth,
  });

  /// Secondary content: beside the main column when the page is wide, after it otherwise.
  final List<Widget> aside;

  final String title;

  /// Optional small line above the title (e.g. the wordmark on Home).
  final Widget? eyebrow;
  final List<Widget> children;
  final bool showProfile;
  final bool atmospheric;
  final double maxContentWidth;

  /// Shown before the title, e.g. a back button on pushed pages.
  final Widget? leading;

  /// Pinned below the scrolling body (e.g. a composer). Moves with the keyboard.
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    final body = SafeArea(
      bottom: false,
      child: Column(
        children: [
          Expanded(child: _scroll(context)),
          ?bottom,
        ],
      ),
    );
    return Scaffold(body: atmospheric ? AuroraBackdrop(child: body) : body);
  }

  Widget _scroll(BuildContext context) {
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            Space.gutter,
            Space.lg,
            Space.gutter,
            Space.xxl,
          ),
          sliver: SliverToBoxAdapter(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final wide =
                    width >= Breakpoints.wide ||
                    (atmospheric &&
                        width >= 600 &&
                        MediaQuery.textScalerOf(context).scale(16) <= 21);
                return _body(context, width, wide && aside.isNotEmpty);
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _body(BuildContext context, double width, bool wide) {
    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!atmospheric || !wide) _header(context),
        ...children,
        if (!wide) ...aside,
      ],
    );
    if (!wide) {
      return Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxContentWidth),
          child: main,
        ),
      );
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth:
              Breakpoints.mainColumn + Space.xxl + Breakpoints.asideColumn,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (atmospheric) _header(context),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: main),
                const SizedBox(width: Space.xxl),
                SizedBox(
                  width: atmospheric && width < Breakpoints.wide
                      ? 240
                      : Breakpoints.asideColumn,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: aside,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (leading != null) ...[leading!, const SizedBox(width: Space.sm)],
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: Space.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (eyebrow != null) ...[
                  eyebrow!,
                  const SizedBox(height: Space.md),
                ],
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.displaySmall,
                    textScaler: headingScaler(context),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (showProfile) ...[
          const SizedBox(width: Space.sm),
          const ProfileButton(),
        ],
      ],
    );
  }
}
