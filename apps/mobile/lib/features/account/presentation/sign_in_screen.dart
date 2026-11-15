import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/auth/auth.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/widgets/adhyay_button.dart';
import '../../../shared/widgets/adhyay_text_field.dart';
import '../../../shared/widgets/jamdani.dart';
import '../../../shared/widgets/notices.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/tab_page.dart';

/// Email and password sign-in through Firebase. The router leaves this screen by itself
/// once a learner is signed in.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  late final TextEditingController _email;
  late final TextEditingController _password;
  bool _busy = false;
  SignInError? _error;
  bool _missing = false;

  /// Showing the password-reset form instead of sign-in.
  bool _resetting = false;

  /// The email a reset link was last requested for.
  String? _resetSentTo;

  @override
  void initState() {
    super.initState();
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
      setState(() => _missing = true);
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
      setState(() => _missing = true);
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
    final text = Theme.of(context).textTheme;
    final gateway = ref.watch(authGatewayProvider);
    final problem = _missing
        ? (_resetting ? l10n.signInErrorInvalidEmail : l10n.signInRequired)
        : (_error == null ? null : _message(l10n, _error!));
    final problemText = problem == null
        ? null
        : Semantics(
            liveRegion: true,
            child: Text(
              problem,
              style: text.bodyMedium!.copyWith(color: context.palette.danger),
            ),
          );
    return TabPage(
      title: _resetting ? l10n.resetTitle : l10n.signInTitle,
      showProfile: false,
      children: [
        const SizedBox(height: Space.lg),
        if (!_resetting) ...[
          HeroPanel(
            child: Semantics(
              container: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'অধ্যায়',
                    style: text.displaySmall!.copyWith(
                      color: context.palette.onHero,
                    ),
                    textScaler: headingScaler(context),
                  ),
                  Text(
                    'Adhyay',
                    style: text.labelLarge!.copyWith(
                      color: context.palette.accent,
                    ),
                  ),
                  const SizedBox(height: Space.md),
                  Text(
                    l10n.homeHeadline,
                    style: text.titleLarge!.copyWith(
                      color: context.palette.onHero,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Space.lg),
        ],
        Text(
          _resetting ? l10n.resetBody : l10n.signInBody,
          style: text.bodyLarge!.copyWith(color: context.palette.textSecondary),
        ),
        if (authEmulator != null) ...[
          const SizedBox(height: Space.lg),
          DemoNotice(l10n.signInEmulatorNotice),
        ],
        const SizedBox(height: Space.xl),
        if (gateway == null)
          ErrorState(message: l10n.signInUnavailable)
        else if (ref.watch(authUserProvider).isLoading)
          const LoadingState()
        else if (_resetting)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AdhyayTextField(
                label: l10n.signInEmail,
                controller: _email,
                enabled: !_busy,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.email],
                onSubmitted: (_) => _sendReset(),
              ),
              if (problemText != null) ...[
                const SizedBox(height: Space.md),
                problemText,
              ],
              if (_resetSentTo case final sentTo?) ...[
                const SizedBox(height: Space.md),
                Semantics(
                  liveRegion: true,
                  child: Text(l10n.resetSent(sentTo), style: text.bodyMedium),
                ),
                if (authEmulator != null)
                  Text(l10n.resetEmulatorNote, style: text.bodySmall),
              ],
              const SizedBox(height: Space.lg),
              AdhyayButton(
                label: l10n.resetSend,
                loading: _busy,
                expand: true,
                onPressed: _sendReset,
              ),
              const SizedBox(height: Space.sm),
              AdhyayButton(
                label: l10n.resetBack,
                variant: AdhyayButtonVariant.secondary,
                expand: true,
                onPressed: _busy ? null : () => _showReset(false),
              ),
            ],
          )
        else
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
                const SizedBox(height: Space.md),
                AdhyayTextField(
                  label: l10n.signInPassword,
                  controller: _password,
                  enabled: !_busy,
                  obscure: true,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.password],
                  onSubmitted: (_) => _submit(create: false),
                ),
                if (problemText != null) ...[
                  const SizedBox(height: Space.md),
                  problemText,
                ],
                const SizedBox(height: Space.lg),
                AdhyayButton(
                  label: l10n.signInAction,
                  loading: _busy,
                  expand: true,
                  onPressed: () => _submit(create: false),
                ),
                const SizedBox(height: Space.sm),
                AdhyayButton(
                  label: l10n.signInCreate,
                  variant: AdhyayButtonVariant.secondary,
                  expand: true,
                  onPressed: _busy ? null : () => _submit(create: true),
                ),
                const SizedBox(height: Space.sm),
                Center(
                  child: TextButton(
                    onPressed: _busy ? null : () => _showReset(true),
                    child: Text(l10n.signInForgot),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: Space.xxl),
      ],
    );
  }
}
