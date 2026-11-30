import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/content/access_refresh.dart';
import '../core/settings/settings.dart';
import '../l10n/generated/app_localizations.dart';
import 'router.dart';
import 'theme/theme.dart';

class AdhyayApp extends ConsumerStatefulWidget {
  const AdhyayApp({super.key});

  static final _light = buildTheme(Brightness.light);
  static final _dark = buildTheme(Brightness.dark);

  @override
  ConsumerState<AdhyayApp> createState() => _AdhyayAppState();
}

/// Access to textbook content is checked again when the app returns to the foreground,
/// and at least every [accessFreshness] while it stays there.
class _AdhyayAppState extends ConsumerState<AdhyayApp> {
  late final AppLifecycleListener _lifecycle;
  Timer? _freshness;

  /// App-switcher privacy: textbook content is covered whenever the app is not in the
  /// foreground (the system may snapshot it), and on returning stays covered until the
  /// server has answered for access, or [accessDeadline] has passed.
  bool _covered = false;
  int _resumes = 0;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onInactive: _cover,
      onHide: () {
        _cover();
        _stop();
      },
      onResume: _resumed,
    );
    _start();
  }

  void _cover() {
    if (mounted && !_covered) setState(() => _covered = true);
  }

  Future<void> _resumed() async {
    final resume = ++_resumes;
    _start();
    try {
      await refreshAccess(ref).timeout(accessDeadline);
    } on Object {
      // Unreachable or refused: the screens show that once uncovered.
    }
    // A later lifecycle change owns the cover now.
    if (mounted && resume == _resumes) setState(() => _covered = false);
  }

  void _start() {
    _freshness?.cancel();
    _freshness = Timer.periodic(accessFreshness, (_) => _refresh());
  }

  void _stop() {
    _freshness?.cancel();
    _freshness = null;
  }

  void _refresh() {
    if (mounted) unawaited(refreshAccess(ref));
  }

  @override
  void dispose() {
    _stop();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context).appName,
      debugShowCheckedModeBanner: false,
      theme: AdhyayApp._light,
      darkTheme: AdhyayApp._dark,
      themeMode: settings.themeMode,
      themeAnimationDuration:
          MediaQuery.maybeDisableAnimationsOf(context) == true
          ? Duration.zero
          : const Duration(milliseconds: 200),
      locale: settings.locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) =>
          PrivacyCover(covered: _covered, child: child ?? const SizedBox()),
    );
  }
}

/// Covers every screen with an opaque panel showing only the app's name: nothing of the
/// content underneath is painted, reachable by touch or read by a screen reader.
class PrivacyCover extends StatelessWidget {
  const PrivacyCover({super.key, required this.covered, required this.child});

  final bool covered;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      children: [
        ExcludeSemantics(
          excluding: covered,
          child: AbsorbPointer(absorbing: covered, child: child),
        ),
        if (covered)
          Positioned.fill(
            child: ColoredBox(
              key: const Key('privacy-cover'),
              color: scheme.surface,
              child: Center(
                child: Text(
                  AppLocalizations.of(context).appName,
                  style: Theme.of(
                    context,
                  ).textTheme.headlineMedium?.copyWith(color: scheme.onSurface),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
