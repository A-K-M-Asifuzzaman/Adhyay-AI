import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/palette.dart';
import '../../app/theme/theme.dart';
import '../../core/content/models.dart';
import '../../l10n/generated/app_localizations.dart';

/// Opens Profile. A real IconButton: tap target, tooltip and screen-reader action come from
/// Material, so nothing has to be re-wired by hand.
class ProfileButton extends StatelessWidget {
  const ProfileButton({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return IconButton(
      tooltip: AppLocalizations.of(context).profileOpen,
      onPressed: () => context.push('/profile'),
      style: IconButton.styleFrom(
        backgroundColor: p.actionSoft,
        foregroundColor: p.actionInk,
        minimumSize: const Size(48, 48),
      ),
      icon: const Icon(Icons.person_outline),
    );
  }
}

/// Persistent label for demonstration (mock) content. It sits above the content it
/// describes, never below the fold. With [details], only the one-line [message] is shown
/// until the learner opens the rest, so at large text sizes the disclosure stays visible
/// without pushing the lesson off the first screen.
class DemoNotice extends StatefulWidget {
  const DemoNotice(this.message, {super.key, this.details});

  final String message;

  /// The full disclosure (and source details), behind an accessible toggle.
  final String? details;

  @override
  State<DemoNotice> createState() => _DemoNoticeState();
}

class _DemoNoticeState extends State<DemoNotice> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final style = text.bodyMedium!.copyWith(color: p.textPrimary);
    final details = widget.details;
    final radius = BorderRadius.circular(Radii.control);
    final panel = Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        Space.md + 6,
        Space.md,
        details == null ? Space.md : Space.xs,
        Space.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.science_outlined,
                  size: 20,
                  color: p.textPrimary,
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(child: Text(widget.message, style: style)),
              if (details != null)
                // Merged so the button itself announces collapsed/expanded.
                MergeSemantics(
                  child: Semantics(
                    expanded: _open,
                    child: IconButton(
                      tooltip: _open
                          ? l10n.noticeHideDetails
                          : l10n.noticeShowDetails,
                      onPressed: () => setState(() => _open = !_open),
                      icon: Icon(_open ? Icons.expand_less : Icons.expand_more),
                    ),
                  ),
                ),
            ],
          ),
          if (details != null && _open)
            Padding(
              padding: const EdgeInsets.only(
                left: 20 + Space.sm,
                right: Space.sm,
              ),
              child: Text(details, style: style),
            ),
        ],
      ),
    );
    // A marigold thread down the leading edge, inside a uniformly bordered panel.
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.surfaceMuted,
        borderRadius: radius,
        border: Border.all(color: p.outlineStrong),
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          children: [
            panel,
            PositionedDirectional(
              start: 0,
              top: 0,
              bottom: 0,
              width: 5,
              child: ColoredBox(color: p.accent),
            ),
          ],
        ),
      ),
    );
  }
}

/// The full demonstration disclosure for a book, with its edition and revision.
String demoBookDetails(AppLocalizations l10n, Book book) => [
  l10n.demoBookNotice,
  if (book.revisionId case final revision?)
    l10n.readerRevision(book.editionId, revision),
].join('\n');

/// Small pill marking a book or answer as demonstration content.
class DemoBadge extends StatelessWidget {
  const DemoBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 3),
      decoration: ShapeDecoration(
        color: p.accent,
        shape: StadiumBorder(side: BorderSide(color: p.ink, width: 1.2)),
      ),
      child: Text(
        AppLocalizations.of(context).demoBadge,
        style: Theme.of(context).textTheme.labelMedium!.copyWith(
          color: p.onAccent,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
