import 'dart:async';

import 'package:flutter/material.dart';

import '../design/aurora/aurora_v3_components.dart';
import '../design/aurora/aurora_v3_motion.dart';
import '../design/aurora/aurora_v3_tokens.dart';
import '../l10n/generated/app_localizations.dart';
import 'theme/theme.dart';

/// Aurora 3.0 launch screen shown only while native storage and authentication plugins
/// initialize. Hands off immediately with zero artificial delay once [initialize] resolves.
class AppStartup extends StatefulWidget {
  const AppStartup({super.key, required this.initialize});

  final Future<Widget> Function() initialize;

  @override
  State<AppStartup> createState() => _AppStartupState();
}

class _AppStartupState extends State<AppStartup> {
  late Future<Widget> _app;
  Timer? _delay;
  bool _slow = false;

  @override
  void initState() {
    super.initState();
    _app = _start();
  }

  Future<Widget> _start() async {
    _delay = Timer(const Duration(seconds: 10), () {
      if (mounted) setState(() => _slow = true);
    });
    try {
      return await widget.initialize();
    } finally {
      _delay?.cancel();
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Widget>(
      future: _app,
      builder: (context, snapshot) {
        if (snapshot.hasData) return snapshot.requireData;
        final failed =
            snapshot.connectionState == ConnectionState.done &&
            snapshot.hasError;
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: _StartupView(
            failed: failed,
            slow: _slow,
            onRetry: () => setState(() {
              _slow = false;
              _app = _start();
            }),
          ),
        );
      },
    );
  }
}

class _StartupView extends StatelessWidget {
  const _StartupView({
    required this.failed,
    required this.slow,
    required this.onRetry,
  });

  final bool failed;
  final bool slow;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return Scaffold(
      backgroundColor: v3.canvas,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AuroraSpace.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: AuroraStaggeredEntrance(
                index: 0,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AuroraLearningCard(
                      variant: AuroraCardVariant.hero,
                      padding: const EdgeInsets.all(AuroraSpace.xl),
                      radius: AuroraRadius.xl,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              color: v3.heroAccent.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(
                                AuroraRadius.md,
                              ),
                              border: Border.all(
                                color: v3.heroAccent.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Icon(
                              Icons.auto_stories_rounded,
                              color: v3.heroAccent,
                              size: 28,
                            ),
                          ),
                          const SizedBox(height: AuroraSpace.lg),
                          Text(
                            'অধ্যায়',
                            style: v3.typography.display.copyWith(
                              color: v3.heroText,
                              fontFamily: 'HindSiliguri',
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'ADHYAY AI',
                            style: v3.typography.labelLarge.copyWith(
                              color: v3.heroAccent,
                              letterSpacing: 1.2,
                            ),
                          ),
                          const SizedBox(height: AuroraSpace.sm),
                          Text(
                            l10n.homeHeadline,
                            style: v3.typography.body.copyWith(
                              color: v3.heroMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AuroraSpace.lg),
                    if (failed)
                      AuroraV3ErrorState(
                        title: l10n.errorTitle,
                        message: l10n.startupFailed,
                        retryLabel: l10n.retry,
                        onRetry: onRetry,
                      )
                    else
                      Semantics(
                        liveRegion: true,
                        child: AuroraLearningCard(
                          variant: AuroraCardVariant.outlined,
                          padding: const EdgeInsets.all(AuroraSpace.md),
                          radius: AuroraRadius.lg,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      color: v3.learningProgress.accent,
                                      value: reduced ? 0.65 : null,
                                    ),
                                  ),
                                  const SizedBox(width: AuroraSpace.sm),
                                  Expanded(
                                    child: Text(
                                      slow
                                          ? l10n.startupSlow
                                          : l10n.startupLoading,
                                      style: v3.typography.body.copyWith(
                                        color: v3.textPrimary,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: AuroraSpace.sm),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(
                                  AuroraRadius.pill,
                                ),
                                child: LinearProgressIndicator(
                                  minHeight: 4,
                                  value: reduced ? 0.65 : null,
                                  backgroundColor: v3.learningProgress.surface,
                                  color: v3.learningProgress.accent,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
