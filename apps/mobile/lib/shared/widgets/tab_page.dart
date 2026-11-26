import 'package:flutter/material.dart';

import '../../app/theme/theme.dart';
import 'jamdani.dart';
import 'notices.dart';

/// Scrollable page body for a primary tab: large title, safe areas, and a centred
/// reading-width column on tablets. Primary tabs carry the profile action in the same place.
class TabPage extends StatelessWidget {
  const TabPage({
    super.key,
    required this.title,
    required this.children,
    this.eyebrow,
    this.showProfile = true,
    this.leading,
    this.bottom,
    this.aside = const [],
  });

  /// Secondary content: beside the main column when the page is wide, after it otherwise.
  final List<Widget> aside;

  final String title;

  /// Optional small line above the title (e.g. the wordmark on Home).
  final Widget? eyebrow;
  final List<Widget> children;
  final bool showProfile;

  /// Shown before the title, e.g. a back button on pushed pages.
  final Widget? leading;

  /// Pinned below the scrolling body (e.g. a composer). Moves with the keyboard.
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(child: _scroll(context)),
            ?bottom,
          ],
        ),
      ),
    );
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
              builder: (context, constraints) => _body(
                context,
                constraints.maxWidth >= Breakpoints.wide && aside.isNotEmpty,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _body(BuildContext context, bool wide) {
    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [_header(context), ...children, if (!wide) ...aside],
    );
    if (!wide) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: Space.maxContentWidth),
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
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: main),
            const SizedBox(width: Space.xxl),
            SizedBox(
              width: Breakpoints.asideColumn,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: aside,
              ),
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
                const SizedBox(height: Space.sm),
                const JamdaniBand(),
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
