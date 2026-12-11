import 'package:flutter/material.dart';

import '../../app/theme/palette.dart';
import '../../app/theme/theme.dart';
import '../../l10n/generated/app_localizations.dart';
import 'states.dart';

/// The rights holder's credit for the text beside it, as a quiet colophon line under a hair
/// rule, read as one phrase by screen readers. The wording is shown exactly as the server
/// sent it; nothing is added to it or inferred.
class SourceCredit extends StatelessWidget {
  const SourceCredit(this.attribution, {super.key});

  final String attribution;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      label: l10n.sourceCreditSemantics(attribution),
      child: ExcludeSemantics(
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.only(top: Space.sm),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: p.border)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.local_library_outlined,
                  size: 16,
                  color: p.textSecondary,
                ),
              ),
              const SizedBox(width: Space.xs),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${l10n.sourceCreditLabel}  ',
                        style: text.labelSmall!.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                      TextSpan(
                        text: attribution,
                        style: text.bodySmall!.copyWith(color: p.textPrimary),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shown instead of source text that may not be shown: no excerpt, quote or page image.
class SourceUnavailable extends StatelessWidget {
  const SourceUnavailable({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return EmptyState(
      icon: Icons.lock_outline,
      title: l10n.sourceUnavailableTitle,
      body: l10n.sourceUnavailableBody,
    );
  }
}
