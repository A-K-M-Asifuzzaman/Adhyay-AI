import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/generated/app_localizations.dart';
import '../shared/widgets/states.dart';
import 'theme/theme.dart';

/// Show feedback before native storage and authentication plugins are ready.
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
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Builder(
                      builder: (context) {
                        final l10n = AppLocalizations.of(context);
                        if (failed) {
                          return ErrorState(
                            message: l10n.startupFailed,
                            onRetry: () => setState(() {
                              _slow = false;
                              _app = _start();
                            }),
                          );
                        }
                        return LoadingState(
                          label: _slow ? l10n.startupSlow : l10n.startupLoading,
                          compact: true,
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
