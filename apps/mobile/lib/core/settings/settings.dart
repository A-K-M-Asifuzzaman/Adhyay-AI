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
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.locale,
    this.lightweight = false,
    this.reduceMotion = false,
  });

  final ThemeMode themeMode;

  /// Null follows the device language.
  final Locale? locale;
  final bool lightweight;
  final bool reduceMotion;
}

class SettingsController extends Notifier<AppSettings> {
  static const _themeKey = 'settings.theme_mode';
  static const _localeKey = 'settings.locale';
  static const _lightweightKey = 'settings.lightweight';
  static const _motionKey = 'settings.reduce_motion';

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  AppSettings build() {
    final theme = ThemeMode.values.asNameMap()[_prefs.getString(_themeKey)];
    final language = _prefs.getString(_localeKey);
    return AppSettings(
      themeMode: theme ?? ThemeMode.system,
      locale: language == null ? null : Locale(language),
      lightweight: _prefs.getBool(_lightweightKey) ?? false,
      reduceMotion: _prefs.getBool(_motionKey) ?? false,
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = AppSettings(
      themeMode: mode,
      locale: state.locale,
      lightweight: state.lightweight,
      reduceMotion: state.reduceMotion,
    );
    await _prefs.setString(_themeKey, mode.name);
  }

  Future<void> setLocale(Locale? locale) async {
    state = AppSettings(
      themeMode: state.themeMode,
      locale: locale,
      lightweight: state.lightweight,
      reduceMotion: state.reduceMotion,
    );
    if (locale == null) {
      await _prefs.remove(_localeKey);
    } else {
      await _prefs.setString(_localeKey, locale.languageCode);
    }
  }

  Future<void> setLightweight(bool enabled) async {
    state = AppSettings(
      themeMode: state.themeMode,
      locale: state.locale,
      lightweight: enabled,
      reduceMotion: state.reduceMotion,
    );
    await _prefs.setBool(_lightweightKey, enabled);
  }

  Future<void> setReduceMotion(bool enabled) async {
    state = AppSettings(
      themeMode: state.themeMode,
      locale: state.locale,
      lightweight: state.lightweight,
      reduceMotion: enabled,
    );
    await _prefs.setBool(_motionKey, enabled);
  }
}

final settingsProvider = NotifierProvider<SettingsController, AppSettings>(
  SettingsController.new,
);
