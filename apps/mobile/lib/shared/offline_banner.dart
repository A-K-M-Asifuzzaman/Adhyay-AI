import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/aurora/aurora_v3_components.dart';
import '../design/aurora/aurora_v3_tokens.dart';
import '../l10n/generated/app_localizations.dart';
import '../core/network/network_status.dart';

/// One quiet line while the server cannot be reached; nothing otherwise. Announced to
/// screen readers when it appears. The parent sets the side margins.
class OfflineBanner extends ConsumerWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(networkStatusProvider)) return const SizedBox.shrink();
    final v3 = AuroraV3Theme.of(context);
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: AuroraSpace.sm),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: AuroraBadge(
            label: AppLocalizations.of(context).networkOfflineBanner,
            icon: Icons.cloud_off_rounded,
            tone: v3.warning,
          ),
        ),
      ),
    );
  }
}
