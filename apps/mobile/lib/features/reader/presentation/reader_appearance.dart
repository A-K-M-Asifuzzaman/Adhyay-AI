import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/theme.dart';
import '../../../core/settings/settings.dart';
import '../../../design/aurora/aurora_motion.dart';
import '../../../design/aurora/aurora_v3_motion.dart';
import '../../../design/aurora/aurora_v3_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';

enum ReadingPaper { followApp, light, dark, warm }

typedef ReaderAppearance = ({
  ReadingPaper paper,
  bool largerText,
  bool openSpacing,
});

final readerAppearanceProvider =
    NotifierProvider<ReaderAppearanceController, ReaderAppearance>(
      ReaderAppearanceController.new,
    );

class ReaderAppearanceController extends Notifier<ReaderAppearance> {
  static const _paper = 'settings.reader.paper';

  @override
  ReaderAppearance build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final textPrefs = ref.watch(
      settingsProvider.select((s) => (s.readerLargerText, s.readerOpenSpacing)),
    );
    return (
      paper:
          ReadingPaper.values.asNameMap()[prefs.getString(_paper)] ??
          ReadingPaper.followApp,
      largerText: textPrefs.$1,
      openSpacing: textPrefs.$2,
    );
  }

  Future<void> change({
    ReadingPaper? paper,
    bool? largerText,
    bool? openSpacing,
  }) async {
    state = (
      paper: paper ?? state.paper,
      largerText: largerText ?? state.largerText,
      openSpacing: openSpacing ?? state.openSpacing,
    );
    final prefs = ref.read(sharedPreferencesProvider);
    if (paper != null) await prefs.setString(_paper, paper.name);
    if (largerText != null) {
      await ref.read(settingsProvider.notifier).setReaderLargerText(largerText);
    }
    if (openSpacing != null) {
      await ref
          .read(settingsProvider.notifier)
          .setReaderOpenSpacing(openSpacing);
    }
  }
}

Future<void> showReadingAppearance(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      sheetAnimationStyle: AuroraMotion.sheet.style(context),
      builder: (_) => const _ReaderAppearanceSheet(),
    );

class _ReaderAppearanceSheet extends ConsumerWidget {
  const _ReaderAppearanceSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final prefs = ref.watch(readerAppearanceProvider);
    final controller = ref.read(readerAppearanceProvider.notifier);
    final papers = [
      (ReadingPaper.followApp, l10n.readerFollowApp, v3.canvas),
      (ReadingPaper.light, l10n.themeLight, const Color(0xFFF6F8F3)),
      (ReadingPaper.warm, l10n.readerWarmPaper, const Color(0xFFF7EEDB)),
      (ReadingPaper.dark, l10n.themeDark, const Color(0xFF101815)),
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AuroraSpace.md,
          AuroraSpace.xs,
          AuroraSpace.md,
          AuroraSpace.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(
                l10n.readerAppearance,
                style: v3.typography.headline.copyWith(color: v3.textPrimary),
              ),
            ),
            const SizedBox(height: AuroraSpace.md),
            Wrap(
              spacing: AuroraSpace.xs,
              runSpacing: AuroraSpace.xs,
              children: [
                for (final (paper, label, swatch) in papers)
                  ChoiceChip(
                    avatar: ExcludeSemantics(
                      child: Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          color: swatch,
                          shape: BoxShape.circle,
                          border: Border.all(color: v3.borderStrong),
                        ),
                      ),
                    ),
                    label: Text(label),
                    selected: prefs.paper == paper,
                    labelStyle: chipLabel(context, prefs.paper == paper),
                    onSelected: (_) {
                      AuroraHaptics.trigger(AuroraHapticKind.selection);
                      controller.change(paper: paper);
                    },
                  ),
              ],
            ),
            const SizedBox(height: AuroraSpace.sm),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.readerLargerText),
              value: prefs.largerText,
              onChanged: (value) {
                AuroraHaptics.trigger(AuroraHapticKind.selection);
                controller.change(largerText: value);
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.readerOpenSpacing),
              value: prefs.openSpacing,
              onChanged: (value) {
                AuroraHaptics.trigger(AuroraHapticKind.selection);
                controller.change(openSpacing: value);
              },
            ),
            const SizedBox(height: AuroraSpace.xs),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                style: TextButton.styleFrom(
                  minimumSize: const Size(AuroraV3Theme.minTouchTarget, 48),
                ),
                child: Text(MaterialLocalizations.of(context).closeButtonLabel),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
