import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/content/access_refresh.dart';
import '../core/settings/settings.dart';
import '../design/aurora/aurora_motion.dart';
import '../l10n/generated/app_localizations.dart';
import 'router.dart';
import 'theme/theme.dart';

class AdhyayApp extends ConsumerStatefulWidget {
  const AdhyayApp({super.key});

  static final _light = buildTheme(Brightness.light);
  static final _dark = buildTheme(Brightness.dark);
  static final _lightweightDay = buildTheme(
    Brightness.light,
    lightweight: true,
  );
  static final _lightweightNight = buildTheme(
    Brightness.dark,
    lightweight: true,
  );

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
  bool _platformReduceTransparency = false;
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
    unawaited(_updateTransparency());
  }

  Future<void> _updateTransparency() async {
    if (!Platform.isIOS) return;
    try {
      final enabled =
          await const MethodChannel(
            'adhyay/appearance',
          ).invokeMethod<bool>('reduceTransparency') ??
          false;
      if (mounted && enabled != _platformReduceTransparency) {
        setState(() => _platformReduceTransparency = enabled);
      }
    } on PlatformException {
      // The in-app lightweight setting remains available.
    } on MissingPluginException {
      // Non-production runners may not register this bridge.
    }
  }

  void _cover() {
    _resumes++;
    if (mounted && !_covered) setState(() => _covered = true);
  }

  Future<void> _resumed() async {
    final resume = ++_resumes;
    unawaited(_updateTransparency());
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
    final lightweight =
        settings.lightweight ||
        _platformReduceTransparency ||
        MediaQuery.highContrastOf(context);
    final reduceMotion =
        settings.reduceMotion ||
        lightweight ||
        MediaQuery.maybeDisableAnimationsOf(context) == true;
    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context).appName,
      debugShowCheckedModeBanner: false,
      theme: lightweight ? AdhyayApp._lightweightDay : AdhyayApp._light,
      darkTheme: lightweight ? AdhyayApp._lightweightNight : AdhyayApp._dark,
      themeMode: settings.themeMode,
      themeAnimationDuration: reduceMotion || _covered
          ? Duration.zero
          : AuroraMotion.themeChange,
      locale: settings.locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations:
              _covered ||
              reduceMotion ||
              MediaQuery.disableAnimationsOf(context),
        ),
        // The status bar follows the app's own appearance on every screen without an app bar
        // of its own (QA-01 L08). Without this fallback the last app bar's request stayed in
        // force: after the reader's light "Warm paper" bar, the dark Teacher and Home screens
        // kept dark status icons. A screen's own app bar is found first, so it still decides.
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: appStatusBarStyle(Theme.of(context).brightness),
          child: PrivacyCover(
            covered: _covered,
            child: child ?? const SizedBox(),
          ),
        ),
      ),
    );
  }
}

/// Status-bar content readable over the app's [brightness]: light icons over the dark
/// theme, dark icons over the light one. Only status-bar fields are set; the navigation
/// bar is left as the platform has it.
SystemUiOverlayStyle appStatusBarStyle(Brightness brightness) =>
    brightness == Brightness.dark
    ? const SystemUiOverlayStyle(
        statusBarBrightness: Brightness.dark,
        statusBarIconBrightness: Brightness.light,
      )
    : const SystemUiOverlayStyle(
        statusBarBrightness: Brightness.light,
        statusBarIconBrightness: Brightness.dark,
      );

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
      fit: StackFit.expand,
      children: [
        // Keep authorization listeners running without painting or focusing the
        // navigator behind the cover. TickerMode would pause Riverpod consumers.
        Offstage(
          offstage: covered,
          child: ExcludeSemantics(
            excluding: covered,
            child: ExcludeFocus(
              excluding: covered,
              child: AbsorbPointer(absorbing: covered, child: child),
            ),
          ),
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
