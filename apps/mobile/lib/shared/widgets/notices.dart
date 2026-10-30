import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/palette.dart';
import '../../app/theme/theme.dart';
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
/// describes, never below the fold.
class DemoNotice extends StatelessWidget {
  const DemoNotice(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: p.surfaceMuted,
        borderRadius: BorderRadius.circular(Radii.control),
        border: Border.all(color: p.outlineStrong),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.science_outlined, size: 20, color: p.textPrimary),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Text(
              message,
              style: text.bodyMedium!.copyWith(color: p.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

/// Small pill marking a book or answer as demonstration content.
class DemoBadge extends StatelessWidget {
  const DemoBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.control),
        border: Border.all(color: p.outlineStrong),
      ),
      child: Text(
        AppLocalizations.of(context).demoBadge,
        style: Theme.of(
          context,
        ).textTheme.labelMedium!.copyWith(color: p.textPrimary),
      ),
    );
  }
}
