import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/auth/auth.dart';
import '../../../core/connect/connect_repository.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/offline_library.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/settings/settings.dart';
import '../../../core/study/learning_repository.dart';
import '../../../core/voice/voice.dart';
import '../../../design/aurora/aurora_motion.dart';
import '../../../design/aurora/aurora_v3_components.dart';
import '../../../design/aurora/aurora_v3_motion.dart';
import '../../../design/aurora/aurora_v3_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/tab_page.dart';

/// Aurora 3.0 personalized Student Profile & Settings hub organized into six
/// truthful operational sections: Learning, Appearance, Accessibility, Data &
/// Privacy, Connectivity, and Account & About.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final bn = Localizations.localeOf(context).languageCode == 'bn';
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final voice = ref.watch(voiceProvider);
    final voiceController = ref.read(voiceProvider.notifier);
    final usesApi = ref.watch(usesApiProvider);
    final user = usesApi ? ref.watch(authUserProvider).value : null;
    final selection = ref.watch(catalogueSelectionProvider);
    final outline = ref.watch(currentOutlineProvider).asData?.value;
    final analytics = ref.watch(analyticsProvider).asData?.value;
    final offlineEntries =
        ref.watch(offlineEntriesProvider).asData?.value ??
        const <OfflineEntry>[];
    final downloadedCount = offlineEntries
        .where((e) => e.offline != null)
        .length;
    final connectStatus = ref.watch(connectStatusProvider).asData?.value;

    final classLabel = selection == null
        ? null
        : '${l10n.chooseClassValue(localDigits(context, selection.grade))} · ${selection.medium == 'bangla' ? l10n.mediumBangla : l10n.mediumEnglish}';
    final initialLetter = (user?.email?.trim().isNotEmpty ?? false)
        ? user!.email!.trim().substring(0, 1).toUpperCase()
        : null;

    final heroCard = AuroraLearningCard(
      variant: AuroraCardVariant.hero,
      padding: const EdgeInsets.all(AuroraSpace.lg),
      radius: AuroraRadius.xl,
      child: Semantics(
        container: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: v3.heroAccent.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(AuroraRadius.md),
                    border: Border.all(
                      color: v3.heroAccent.withValues(alpha: 0.42),
                    ),
                  ),
                  child: initialLetter != null
                      ? Text(
                          initialLetter,
                          style: v3.typography.headline.copyWith(
                            color: v3.heroAccent,
                          ),
                        )
                      : Icon(
                          Icons.person_outline_rounded,
                          color: v3.heroAccent,
                          size: 26,
                        ),
                ),
                const SizedBox(width: AuroraSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user == null
                            ? l10n.profileSignedOutTitle
                            : l10n.profileSignedInTitle,
                        style: v3.typography.titleLarge.copyWith(
                          color: v3.heroText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        user == null
                            ? l10n.profileSignedOutBody
                            : (user.email ?? ''),
                        style: v3.typography.bodySmall.copyWith(
                          color: v3.heroMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (classLabel != null || outline != null) ...[
              const SizedBox(height: AuroraSpace.md),
              Wrap(
                spacing: AuroraSpace.xs,
                runSpacing: AuroraSpace.xs,
                children: [
                  if (classLabel != null)
                    AuroraBadge(
                      label: classLabel,
                      icon: Icons.school_outlined,
                      onHero: true,
                    ),
                  if (outline != null)
                    AuroraBadge(
                      label: outline.book.title,
                      icon: Icons.menu_book_rounded,
                      onHero: true,
                    ),
                ],
              ),
            ],
            if (analytics != null &&
                (analytics.answered > 0 ||
                    analytics.chaptersCompleted > 0)) ...[
              const SizedBox(height: AuroraSpace.md),
              Wrap(
                spacing: AuroraSpace.xs,
                runSpacing: AuroraSpace.xs,
                children: [
                  AuroraBreakdownPill(
                    icon: Icons.check_circle_outline_rounded,
                    label: l10n.insightsAnswered(
                      localDigits(context, analytics.correct),
                      localDigits(context, analytics.answered),
                    ),
                    tone: v3.correct,
                    onHero: true,
                  ),
                  AuroraBreakdownPill(
                    icon: Icons.auto_stories_outlined,
                    label:
                        '${localDigits(context, analytics.chaptersCompleted)} ${l10n.insightsChapters}',
                    tone: v3.learningProgress,
                    onHero: true,
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );

    final learningSection = _SettingsSection(
      title: bn ? 'শেখা ও পাঠ্যক্রম' : 'Learning',
      icon: Icons.school_outlined,
      tone: v3.learningProgress,
      children: [
        _ActionRow(
          icon: Icons.library_books_outlined,
          title: l10n.chooseTitle,
          subtitle: classLabel ?? outline?.book.title ?? l10n.chooseBody,
          onTap: () => context.push(Routes.choose),
        ),
        Divider(color: v3.divider, height: 1),
        _ActionRow(
          icon: Icons.auto_fix_high_rounded,
          title: bn ? 'পড়ার পছন্দ সেটআপ' : 'Guided study setup',
          subtitle: bn
              ? 'ভাষা, শ্রেণি, মাধ্যম ও পাঠ্যবই ধাপে ধাপে বেছে নাও'
              : 'Set language, class, medium, and textbook step by step',
          onTap: () => context.push(Routes.onboarding),
        ),
        Divider(color: v3.divider, height: 1),
        _ActionRow(
          icon: Icons.public_rounded,
          title: bn ? 'সরকারি এনসিটিবি পাঠ্যবই' : 'Official NCTB textbooks',
          subtitle: bn
              ? 'শ্রেণি ৬–১০ অনুমোদিত বইয়ের তালিকা'
              : 'Browse official Classes 6–10 catalogue',
          onTap: () => context.push(Routes.official),
        ),
      ],
    );

    final appearanceSection = _SettingsSection(
      title: l10n.appearanceTitle,
      icon: Icons.palette_outlined,
      tone: v3.aiContent,
      children: [
        AuroraSegmentedControl<ThemeMode>(
          selected: settings.themeMode,
          onChanged: controller.setThemeMode,
          options: [
            (ThemeMode.system, l10n.themeSystem),
            (ThemeMode.light, l10n.themeLight),
            (ThemeMode.dark, l10n.themeDark),
          ],
        ),
        const SizedBox(height: AuroraSpace.md),
        Text(l10n.languageTitle, style: v3.typography.labelLarge),
        const SizedBox(height: AuroraSpace.xs),
        AuroraSegmentedControl<String>(
          selected: settings.locale?.languageCode ?? 'system',
          onChanged: (code) =>
              controller.setLocale(code == 'system' ? null : Locale(code)),
          options: [
            ('system', l10n.languageSystem),
            ('en', l10n.languageEnglish),
            ('bn', l10n.languageBangla),
          ],
        ),
        const SizedBox(height: AuroraSpace.xs),
        Material(
          type: MaterialType.transparency,
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              l10n.appearanceLightweight,
              style: v3.typography.titleSmall,
            ),
            subtitle: Text(
              l10n.appearanceLightweightDetails,
              style: v3.typography.caption,
            ),
            value: settings.lightweight,
            onChanged: (v) {
              AuroraHaptics.trigger(AuroraHapticKind.selection);
              controller.setLightweight(v);
            },
          ),
        ),
        Divider(color: v3.divider, height: 1),
        Material(
          type: MaterialType.transparency,
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              l10n.appearanceReduceMotion,
              style: v3.typography.titleSmall,
            ),
            subtitle: Text(
              bn
                  ? 'অ্যানিমেশন ও কার্ড ফ্লিপ কমিয়ে তাৎক্ষণিক রূপান্তর ব্যবহার করো'
                  : 'Use immediate transitions instead of flips and motion',
              style: v3.typography.caption,
            ),
            value: settings.reduceMotion,
            onChanged: (v) {
              AuroraHaptics.trigger(AuroraHapticKind.selection);
              controller.setReduceMotion(v);
            },
          ),
        ),
      ],
    );

    final accessibilitySection = _SettingsSection(
      title: bn ? 'প্রবেশযোগ্যতা ও পাঠ-স্বাচ্ছন্দ্য' : 'Accessibility',
      icon: Icons.accessibility_new_rounded,
      tone: v3.verifiedEvidence,
      children: [
        Material(
          type: MaterialType.transparency,
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.readerLargerText, style: v3.typography.titleSmall),
            subtitle: Text(
              bn
                  ? 'পাঠ্যবই রিডারে বড় অক্ষরে পড়ো'
                  : 'Increase textbook body text size in the reader',
              style: v3.typography.caption,
            ),
            value: settings.readerLargerText,
            onChanged: (v) {
              AuroraHaptics.trigger(AuroraHapticKind.selection);
              controller.setReaderLargerText(v);
            },
          ),
        ),
        Divider(color: v3.divider, height: 1),
        Material(
          type: MaterialType.transparency,
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              l10n.readerOpenSpacing,
              style: v3.typography.titleSmall,
            ),
            subtitle: Text(
              bn
                  ? 'বাংলা ও ইংরেজি লাইনের মাঝে বাড়তি ফাঁকা জায়গা রাখো'
                  : 'Add wider line spacing for Bengali and English reading',
              style: v3.typography.caption,
            ),
            value: settings.readerOpenSpacing,
            onChanged: (v) {
              AuroraHaptics.trigger(AuroraHapticKind.selection);
              controller.setReaderOpenSpacing(v);
            },
          ),
        ),
        Divider(color: v3.divider, height: 1),
        Material(
          type: MaterialType.transparency,
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              bn ? 'ধীরে পড়ে শোনানো (ভয়েস)' : 'Slower read-aloud voice',
              style: v3.typography.titleSmall,
            ),
            subtitle: Text(
              bn
                  ? 'এআই শিক্ষকের উত্তর ধীরে স্পষ্টভাবে শোনো'
                  : 'Read AI Teacher answers aloud at a slower pace',
              style: v3.typography.caption,
            ),
            value: voice.slow,
            onChanged: (_) {
              AuroraHaptics.trigger(AuroraHapticKind.selection);
              voiceController.toggleSlow();
            },
          ),
        ),
      ],
    );

    final privacySection = _SettingsSection(
      title: bn ? 'তথ্য ও গোপনীয়তা' : 'Data & privacy',
      icon: Icons.shield_outlined,
      tone: v3.warning,
      children: [
        _ActionRow(
          icon: Icons.download_done_rounded,
          title: bn ? 'অফলাইন পাঠ্যবই ও সঞ্চয়' : 'Offline downloads & storage',
          subtitle: bn
              ? 'এই ডিভাইসে সংরক্ষিত বই: ${localDigits(context, downloadedCount)}টি'
              : '${localDigits(context, downloadedCount)} downloaded textbook copies on this device',
          onTap: () => context.push(Routes.choose),
        ),
        Divider(color: v3.divider, height: 1),
        _ActionRow(
          icon: Icons.picture_as_pdf_outlined,
          title: bn ? 'ব্যক্তিগত পিডিএফ নথি' : 'Personal PDFs',
          subtitle: bn
              ? 'শুধু তোমার ডিভাইসেই থাকে; কখনো সার্ভারে আপলোড হয় না'
              : 'Kept private on this device and never uploaded to a server',
          onTap: () => context.push(Routes.choose),
        ),
        Divider(color: v3.divider, height: 1),
        Material(
          type: MaterialType.transparency,
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              bn
                  ? 'অনলাইন ভয়েস শনাক্তকরণ অনুমতি'
                  : 'Online speech recognition',
              style: v3.typography.titleSmall,
            ),
            subtitle: Text(
              bn
                  ? 'বন্ধ থাকলে শুধু ডিভাইসের নিজস্ব ভয়েস রিকগনাইজার ব্যবহৃত হয়'
                  : 'Off keeps speech recognition on-device; enable only if needed',
              style: v3.typography.caption,
            ),
            value: voice.allowOnline,
            onChanged: (v) {
              AuroraHaptics.trigger(AuroraHapticKind.selection);
              voiceController.setAllowOnline(v);
            },
          ),
        ),
      ],
    );

    final appLinkStateLabel = connectStatus == null
        ? (bn ? 'অবস্থা দেখতে খুলুন' : 'Open to check status')
        : (!connectStatus.receiving && !connectStatus.sending)
        ? l10n.connectNotProvisioned
        : connectStatus.lastAcceptance != null
        ? l10n.connectConfirmed(
            MaterialLocalizations.of(
              context,
            ).formatMediumDate(connectStatus.lastAcceptance!.toLocal()),
          )
        : l10n.connectNotYetConfirmed;

    final connectivitySection = _SettingsSection(
      title: bn ? 'সংযোগ ও সেবা' : 'Connectivity',
      icon: Icons.wifi_tethering_rounded,
      tone: v3.learningProgress,
      children: [
        const _ServiceStatusTile(),
        Divider(color: v3.divider, height: 1),
        _ActionRow(
          icon: Icons.sms_outlined,
          title: l10n.connectTitle,
          subtitle: appLinkStateLabel,
          onTap: () => context.push(Routes.connect),
        ),
      ],
    );

    final accountSection = _SettingsSection(
      title: bn ? 'অ্যাকাউন্ট ও পরিচিতি' : 'Account & about',
      icon: Icons.manage_accounts_outlined,
      tone: v3.textSecondary == v3.textPrimary
          ? v3.learningProgress
          : AuroraSemanticTone(
              foreground: v3.textPrimary,
              accent: v3.borderStrong,
              surface: v3.surfaceSubtle,
              border: v3.borderSubtle,
            ),
      children: [
        if (user != null) ...[
          Text(l10n.profileSignOutNote, style: v3.typography.bodySmall),
          const SizedBox(height: AuroraSpace.sm),
          OutlinedButton.icon(
            onPressed: () => signOutAndForget(ref),
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: Text(l10n.profileSignOut),
          ),
          const SizedBox(height: AuroraSpace.md),
          Divider(color: v3.divider, height: 1),
        ],
        _ActionRow(
          icon: Icons.gavel_outlined,
          title: l10n.licensesTitle,
          subtitle: l10n.aboutTitle,
          onTap: () =>
              showLicensePage(context: context, applicationName: l10n.appName),
        ),
      ],
    );

    final wide =
        MediaQuery.sizeOf(context).width >= Breakpoints.wide &&
        !auroraLargeText(context);

    final router = GoRouter.maybeOf(context);
    return TabPage(
      title: l10n.profileTitle,
      showProfile: false,
      leading: (router?.canPop() ?? false)
          ? BackButton(onPressed: () => router!.pop())
          : null,
      children: [
        const SizedBox(height: AuroraSpace.md),
        heroCard,
        const SizedBox(height: AuroraSpace.lg),
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    appearanceSection,
                    const SizedBox(height: AuroraSpace.lg),
                    learningSection,
                    const SizedBox(height: AuroraSpace.lg),
                    accessibilitySection,
                  ],
                ),
              ),
              const SizedBox(width: AuroraSpace.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    privacySection,
                    const SizedBox(height: AuroraSpace.lg),
                    connectivitySection,
                    const SizedBox(height: AuroraSpace.lg),
                    accountSection,
                  ],
                ),
              ),
            ],
          )
        else ...[
          appearanceSection,
          const SizedBox(height: AuroraSpace.lg),
          learningSection,
          const SizedBox(height: AuroraSpace.lg),
          accessibilitySection,
          const SizedBox(height: AuroraSpace.lg),
          privacySection,
          const SizedBox(height: AuroraSpace.lg),
          connectivitySection,
          const SizedBox(height: AuroraSpace.lg),
          accountSection,
        ],
      ],
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({
    required this.title,
    required this.icon,
    required this.tone,
    required this.children,
  });

  final String title;
  final IconData icon;
  final AuroraSemanticTone tone;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: tone.surface,
                borderRadius: BorderRadius.circular(AuroraRadius.xs),
                border: Border.all(color: tone.border),
              ),
              child: Icon(icon, size: 16, color: tone.foreground),
            ),
            const SizedBox(width: AuroraSpace.xs),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(title, style: v3.typography.titleLarge),
              ),
            ),
          ],
        ),
        const SizedBox(height: AuroraSpace.sm),
        AuroraLearningCard(
          variant: AuroraCardVariant.elevated,
          padding: const EdgeInsets.all(AuroraSpace.md),
          radius: AuroraRadius.lg,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ],
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final v3 = AuroraV3Theme.of(context);
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(vertical: 2),
        minTileHeight: AuroraV3Theme.minTouchTarget,
        leading: Icon(icon, color: v3.textSecondary),
        title: Text(title, style: v3.typography.titleSmall),
        subtitle: Text(subtitle, style: v3.typography.caption),
        trailing: Icon(Icons.chevron_right_rounded, color: v3.textTertiary),
        onTap: onTap,
      ),
    );
  }
}

class _ServiceStatusTile extends ConsumerWidget {
  const _ServiceStatusTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final health = ref.watch(serviceHealthProvider);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AuroraSpace.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.serviceTitle, style: v3.typography.titleSmall),
          const SizedBox(height: AuroraSpace.xs),
          AsyncValueView(
            value: health,
            compact: true,
            loadingLabel: l10n.serviceChecking,
            onRetry: () => ref.invalidate(serviceHealthProvider),
            data: (status) => Row(
              children: [
                Icon(
                  Icons.check_circle_rounded,
                  color: v3.correct.foreground,
                  size: 18,
                ),
                const SizedBox(width: AuroraSpace.xs),
                Expanded(
                  child: Text(
                    l10n.serviceOk(status.contractVersion),
                    style: v3.typography.bodySmall.copyWith(
                      color: v3.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
