import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/theme.dart';
import '../../../core/auth/auth.dart';
import '../../../core/settings/settings.dart';
import '../../../design/aurora/aurora_motion.dart';
import '../../../design/aurora/aurora_v3_components.dart';
import '../../../design/aurora/aurora_v3_motion.dart';
import '../../../design/aurora/aurora_v3_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/widgets/adhyay_text_field.dart';
import '../../../shared/widgets/notices.dart';

/// Aurora 3.0 email & password authentication through Firebase (sign-in, registration,
/// and password recovery). The router leaves this screen automatically once signed in.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key, this.initialCreateMode = false});

  /// Opens directly in Create Account mode when requested (e.g. visual demos or deep links).
  final bool initialCreateMode;

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  late final TextEditingController _email;
  late final TextEditingController _password;
  bool _busy = false;
  SignInError? _error;
  bool _missing = false;
  late bool _creating;

  /// Showing the password-reset form instead of sign-in / registration.
  bool _resetting = false;

  /// The email a reset link was last requested for.
  String? _resetSentTo;

  @override
  void initState() {
    super.initState();
    _creating = widget.initialCreateMode;
    _email = TextEditingController();
    _password = TextEditingController();
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit({required bool create}) async {
    final gateway = ref.read(authGatewayProvider);
    final email = _email.text.trim();
    final password = _password.text;
    if (gateway == null || _busy) return;
    if (email.isEmpty || password.isEmpty) {
      setState(() {
        _missing = true;
        _error = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _missing = false;
      _error = null;
    });
    try {
      await (create
          ? gateway.createAccount(email, password)
          : gateway.signIn(email, password));
      AuroraHaptics.trigger(AuroraHapticKind.success);
    } on SignInException catch (e) {
      if (mounted) setState(() => _error = e.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendReset() async {
    final gateway = ref.read(authGatewayProvider);
    final email = _email.text.trim();
    if (gateway == null || _busy) return;
    if (email.isEmpty) {
      setState(() {
        _missing = true;
        _error = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _missing = false;
      _error = null;
      _resetSentTo = null;
    });
    try {
      await gateway.sendPasswordReset(email);
      AuroraHaptics.trigger(AuroraHapticKind.success);
      if (mounted) setState(() => _resetSentTo = email);
    } on SignInException catch (e) {
      if (mounted) setState(() => _error = e.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showReset(bool on) => setState(() {
    _resetting = on;
    _error = null;
    _missing = false;
    _resetSentTo = null;
  });

  void _setCreating(bool create) => setState(() {
    _creating = create;
    _error = null;
    _missing = false;
  });

  String _message(AppLocalizations l10n, SignInError error) => switch (error) {
    SignInError.credentials => l10n.signInErrorCredentials,
    SignInError.emailInUse => l10n.signInErrorEmailInUse,
    SignInError.weakPassword => l10n.signInErrorWeakPassword,
    SignInError.invalidEmail => l10n.signInErrorInvalidEmail,
    SignInError.network => l10n.signInErrorNetwork,
    SignInError.tooManyAttempts => l10n.signInErrorTooMany,
    SignInError.other => l10n.errorGeneric,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final settings = ref.watch(settingsProvider);
    final settingsController = ref.read(settingsProvider.notifier);
    final gateway = ref.watch(authGatewayProvider);
    final authLoading = ref.watch(authUserProvider).isLoading;
    final currentLang =
        settings.locale?.languageCode ??
        Localizations.localeOf(context).languageCode;

    final problem = _missing
        ? (_resetting ? l10n.signInErrorInvalidEmail : l10n.signInRequired)
        : (_error == null ? null : _message(l10n, _error!));

    final problemBanner = problem == null
        ? null
        : Semantics(
            liveRegion: true,
            child: AuroraLearningCard(
              variant: AuroraCardVariant.tinted,
              tone: v3.mistake,
              padding: const EdgeInsets.all(AuroraSpace.md),
              radius: AuroraRadius.md,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    color: v3.mistake.foreground,
                    size: 20,
                  ),
                  const SizedBox(width: AuroraSpace.xs),
                  Expanded(
                    child: Text(
                      problem,
                      style: v3.typography.body.copyWith(
                        color: v3.mistake.foreground,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );

    final brandHero = AuroraLearningCard(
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
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: v3.heroAccent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(AuroraRadius.sm),
                    border: Border.all(
                      color: v3.heroAccent.withValues(alpha: 0.36),
                    ),
                  ),
                  child: Icon(
                    Icons.auto_stories_rounded,
                    color: v3.heroAccent,
                    size: 22,
                  ),
                ),
                const SizedBox(width: AuroraSpace.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'অধ্যায়',
                        style: v3.typography.headline.copyWith(
                          color: v3.heroText,
                          fontFamily: 'HindSiliguri',
                        ),
                        textScaler: headingScaler(context),
                      ),
                      Text(
                        'Adhyay · ${currentLang == 'bn' ? 'শ্রেণি ৬–১০' : 'Classes 6–10'}',
                        style: v3.typography.label.copyWith(
                          color: v3.heroAccent,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AuroraSpace.sm),
            Text(
              l10n.homeHeadline,
              style: v3.typography.title.copyWith(color: v3.heroText),
            ),
          ],
        ),
      ),
    );

    final formCard = AuroraLearningCard(
      variant: AuroraCardVariant.elevated,
      padding: const EdgeInsets.all(AuroraSpace.lg),
      radius: AuroraRadius.xl,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (gateway == null)
            AuroraV3ErrorState(
              title: l10n.signInTitle,
              message: l10n.signInUnavailable,
            )
          else if (authLoading)
            const AuroraCardSkeleton(lines: 3)
          else if (_resetting) ...[
            Text(l10n.resetBody, style: v3.typography.body),
            const SizedBox(height: AuroraSpace.md),
            AdhyayTextField(
              label: l10n.signInEmail,
              controller: _email,
              enabled: !_busy,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.email],
              onSubmitted: (_) => _sendReset(),
            ),
            if (problemBanner != null) ...[
              const SizedBox(height: AuroraSpace.md),
              problemBanner,
            ],
            if (_resetSentTo case final sentTo?) ...[
              const SizedBox(height: AuroraSpace.md),
              Semantics(
                liveRegion: true,
                child: AuroraLearningCard(
                  variant: AuroraCardVariant.tinted,
                  tone: v3.correct,
                  padding: const EdgeInsets.all(AuroraSpace.md),
                  radius: AuroraRadius.md,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.mark_email_read_outlined,
                            color: v3.correct.foreground,
                            size: 20,
                          ),
                          const SizedBox(width: AuroraSpace.xs),
                          Expanded(
                            child: Text(
                              l10n.resetSent(sentTo),
                              style: v3.typography.body.copyWith(
                                color: v3.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (authEmulator != null) ...[
                        const SizedBox(height: AuroraSpace.xs),
                        Text(
                          l10n.resetEmulatorNote,
                          style: v3.typography.caption,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: AuroraSpace.lg),
            FilledButton.icon(
              onPressed: _busy ? null : _sendReset,
              icon: _busy
                  ? SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        value: auroraLoadingValue(context),
                      ),
                    )
                  : const Icon(Icons.mail_outline_rounded, size: 18),
              label: Text(l10n.resetSend),
            ),
            const SizedBox(height: AuroraSpace.sm),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _showReset(false),
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: Text(l10n.resetBack),
            ),
          ] else ...[
            AuroraSegmentedControl<bool>(
              selected: _creating,
              onChanged: _busy ? (_) {} : _setCreating,
              options: [(false, l10n.signInAction), (true, l10n.signInCreate)],
            ),
            const SizedBox(height: AuroraSpace.lg),
            AutofillGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AdhyayTextField(
                    label: l10n.signInEmail,
                    controller: _email,
                    enabled: !_busy,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.email],
                  ),
                  const SizedBox(height: AuroraSpace.md),
                  AdhyayTextField(
                    label: l10n.signInPassword,
                    controller: _password,
                    enabled: !_busy,
                    obscure: true,
                    textInputAction: TextInputAction.done,
                    autofillHints: _creating
                        ? const [AutofillHints.newPassword]
                        : const [AutofillHints.password],
                    onSubmitted: (_) => _submit(create: _creating),
                  ),
                  if (problemBanner != null) ...[
                    const SizedBox(height: AuroraSpace.md),
                    problemBanner,
                  ],
                  const SizedBox(height: AuroraSpace.lg),
                  FilledButton.icon(
                    onPressed: _busy ? null : () => _submit(create: _creating),
                    icon: _busy
                        ? SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              value: auroraLoadingValue(context),
                            ),
                          )
                        : Icon(
                            _creating
                                ? Icons.person_add_alt_1_rounded
                                : Icons.login_rounded,
                            size: 18,
                          ),
                    label: Text(
                      _creating ? l10n.signInCreate : l10n.signInAction,
                    ),
                  ),
                  if (!_creating) ...[
                    const SizedBox(height: AuroraSpace.sm),
                    Center(
                      child: TextButton(
                        onPressed: _busy ? null : () => _showReset(true),
                        child: Text(l10n.signInForgot),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );

    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: v3.canvas,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide =
                constraints.maxWidth >= 880 && !auroraLargeText(context);
            final measure = wide ? 980.0 : 520.0;
            final side = math.max(
              AuroraSpace.md,
              (constraints.maxWidth - measure) / 2,
            );
            return ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(
                side,
                AuroraSpace.md,
                side,
                bottom + AuroraSpace.xxxl,
              ),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          _resetting ? l10n.resetTitle : l10n.signInTitle,
                          style: v3.typography.titleLarge,
                        ),
                      ),
                    ),
                    ChoiceChip(
                      label: Text(currentLang == 'bn' ? 'English' : 'বাংলা'),
                      selected: false,
                      onSelected: _busy
                          ? null
                          : (_) {
                              AuroraHaptics.trigger(AuroraHapticKind.selection);
                              settingsController.setLocale(
                                currentLang == 'bn'
                                    ? const Locale('en')
                                    : const Locale('bn'),
                              );
                            },
                    ),
                  ],
                ),
                const SizedBox(height: AuroraSpace.md),
                if (authEmulator != null) ...[
                  DemoNotice(l10n.signInEmulatorNotice),
                  const SizedBox(height: AuroraSpace.md),
                ],
                if (wide && !_resetting)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 5, child: brandHero),
                      const SizedBox(width: AuroraSpace.lg),
                      Expanded(flex: 5, child: formCard),
                    ],
                  )
                else ...[
                  if (!_resetting) ...[
                    brandHero,
                    const SizedBox(height: AuroraSpace.md),
                  ],
                  formCard,
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
