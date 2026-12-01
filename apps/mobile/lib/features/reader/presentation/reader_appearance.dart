import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/theme.dart';
import '../../../core/settings/settings.dart';
import '../../../design/aurora/aurora_motion.dart';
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
  static const _size = 'settings.reader.larger';
  static const _spacing = 'settings.reader.spacing';

  @override
  ReaderAppearance build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return (
      paper:
          ReadingPaper.values.asNameMap()[prefs.getString(_paper)] ??
          ReadingPaper.followApp,
      largerText: prefs.getBool(_size) ?? false,
      openSpacing: prefs.getBool(_spacing) ?? false,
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
    if (largerText != null) await prefs.setBool(_size, largerText);
    if (openSpacing != null) await prefs.setBool(_spacing, openSpacing);
  }
}

Future<void> showReadingAppearance(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      sheetAnimationStyle: auroraReducedMotion(context)
          ? AnimationStyle.noAnimation
          : null,
      builder: (_) => const _ReaderAppearanceSheet(),
    );

class _ReaderAppearanceSheet extends ConsumerWidget {
  const _ReaderAppearanceSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final prefs = ref.watch(readerAppearanceProvider);
    final controller = ref.read(readerAppearanceProvider.notifier);
    final labels = {
      ReadingPaper.followApp: l10n.readerFollowApp,
      ReadingPaper.light: l10n.themeLight,
      ReadingPaper.dark: l10n.themeDark,
      ReadingPaper.warm: l10n.readerWarmPaper,
    };
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          Space.gutter,
          0,
          Space.gutter,
          Space.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(
                l10n.readerAppearance,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            const SizedBox(height: Space.md),
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: [
                for (final entry in labels.entries)
                  ChoiceChip(
                    label: Text(entry.value),
                    selected: prefs.paper == entry.key,
                    labelStyle: chipLabel(context, prefs.paper == entry.key),
                    onSelected: (_) => controller.change(paper: entry.key),
                  ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.readerLargerText),
              value: prefs.largerText,
              onChanged: (value) => controller.change(largerText: value),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.readerOpenSpacing),
              value: prefs.openSpacing,
              onChanged: (value) => controller.change(openSpacing: value),
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(MaterialLocalizations.of(context).closeButtonLabel),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
