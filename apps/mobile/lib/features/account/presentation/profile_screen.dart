import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/auth/auth.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/settings/settings.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/widgets/adhyay_button.dart';
import '../../../shared/widgets/adhyay_card.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/tab_page.dart';
import '../../../core/navigation/routes.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final user = ref.watch(usesApiProvider)
        ? ref.watch(authUserProvider).value
        : null;
    return TabPage(
      title: l10n.profileTitle,
      showProfile: false,
      // Pushed over a tab; a direct deep link has nothing to pop to, so it goes Home.
      leading: BackButton(
        onPressed: () =>
            context.canPop() ? context.pop() : context.go(Routes.home),
      ),
      children: [
        const SizedBox(height: Space.lg),
        AdhyayCard(
          child: MergeSemantics(
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: context.palette.actionSoft,
                  child: Icon(
                    Icons.person_outline,
                    color: context.palette.action,
                  ),
                ),
                const SizedBox(width: Space.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user == null
                            ? l10n.profileSignedOutTitle
                            : l10n.profileSignedInTitle,
                        style: text.titleMedium,
                      ),
                      const SizedBox(height: Space.xs),
                      Text(
                        user == null
                            ? l10n.profileSignedOutBody
                            : (user.email ?? ''),
                        style: text.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (user != null) ...[
          const SizedBox(height: Space.md),
          Text(l10n.profileSignOutNote, style: text.bodyMedium),
          const SizedBox(height: Space.sm),
          AdhyayButton(
            label: l10n.profileSignOut,
            icon: Icons.logout,
            variant: AdhyayButtonVariant.secondary,
            onPressed: () => signOutAndForget(ref),
          ),
        ],
        SectionHeader(l10n.appearanceTitle),
        _Choice<ThemeMode>(
          selected: settings.themeMode,
          onChanged: controller.setThemeMode,
          options: [
            (ThemeMode.system, l10n.themeSystem),
            (ThemeMode.light, l10n.themeLight),
            (ThemeMode.dark, l10n.themeDark),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.appearanceLightweight),
          subtitle: Text(l10n.appearanceLightweightDetails),
          value: settings.lightweight,
          onChanged: controller.setLightweight,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.appearanceReduceMotion),
          value: settings.reduceMotion,
          onChanged: controller.setReduceMotion,
        ),
        SectionHeader(l10n.languageTitle),
        _Choice<String>(
          selected: settings.locale?.languageCode ?? 'system',
          onChanged: (code) =>
              controller.setLocale(code == 'system' ? null : Locale(code)),
          options: [
            ('system', l10n.languageSystem),
            ('en', l10n.languageEnglish),
            ('bn', l10n.languageBangla),
          ],
        ),
        SectionHeader(l10n.aboutTitle),
        AdhyayCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              const _ServiceStatusTile(),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.gavel_outlined),
                title: Text(l10n.licensesTitle),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: l10n.appName,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Full-width, label-only segmented choice; labels wrap at large text sizes.
class _Choice<T> extends StatelessWidget {
  const _Choice({
    required this.selected,
    required this.onChanged,
    required this.options,
  });

  final T selected;
  final ValueChanged<T> onChanged;
  final List<(T, String)> options;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<T>(
        showSelectedIcon: false,
        selected: {selected},
        onSelectionChanged: (values) => onChanged(values.single),
        segments: [
          for (final (value, label) in options)
            ButtonSegment(
              value: value,
              label: Text(label, textAlign: TextAlign.center),
            ),
        ],
      ),
    );
  }
}

class _ServiceStatusTile extends ConsumerWidget {
  const _ServiceStatusTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final health = ref.watch(serviceHealthProvider);
    return Padding(
      padding: const EdgeInsets.all(Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.serviceTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: Space.sm),
          AsyncValueView(
            value: health,
            compact: true,
            loadingLabel: l10n.serviceChecking,
            onRetry: () => ref.invalidate(serviceHealthProvider),
            data: (status) => Row(
              children: [
                Icon(
                  Icons.check_circle_outline,
                  color: context.palette.success,
                  size: 20,
                ),
                const SizedBox(width: Space.sm),
                Expanded(child: Text(l10n.serviceOk(status.contractVersion))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
