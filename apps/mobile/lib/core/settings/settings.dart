import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Phase 0C kept one device-wide draft question and reading place; they are deleted so no
/// account can inherit another's. Learner state now lives under `private.<owner>.`.
Future<void> forgetDeviceWideState(SharedPreferences prefs) async {
  for (final legacy in ['teacher.draft', 'reader.position']) {
    await prefs.remove(legacy);
  }
}

/// Overridden in `main` (and tests) with a loaded instance.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) =>
      throw UnimplementedError('sharedPreferencesProvider must be overridden'),
);

@immutable
class AppSettings {
  const AppSettings({this.themeMode = ThemeMode.system, this.locale});

  final ThemeMode themeMode;

  /// Null follows the device language.
  final Locale? locale;
}

class SettingsController extends Notifier<AppSettings> {
  static const _themeKey = 'settings.theme_mode';
  static const _localeKey = 'settings.locale';

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  AppSettings build() {
    final theme = ThemeMode.values.asNameMap()[_prefs.getString(_themeKey)];
    final language = _prefs.getString(_localeKey);
    return AppSettings(
      themeMode: theme ?? ThemeMode.system,
      locale: language == null ? null : Locale(language),
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = AppSettings(themeMode: mode, locale: state.locale);
    await _prefs.setString(_themeKey, mode.name);
  }

  Future<void> setLocale(Locale? locale) async {
    state = AppSettings(themeMode: state.themeMode, locale: locale);
    if (locale == null) {
      await _prefs.remove(_localeKey);
    } else {
      await _prefs.setString(_localeKey, locale.languageCode);
    }
  }
}

final settingsProvider = NotifierProvider<SettingsController, AppSettings>(
  SettingsController.new,
);
