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

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _refresh();
        _start();
      },
      onHide: _stop,
    );
    _start();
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
    );
  }
}
