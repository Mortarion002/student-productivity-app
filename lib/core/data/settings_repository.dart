import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsRepository {
  SettingsRepository(this._prefs);

  final SharedPreferences _prefs;

  static const _themeKey = 'theme_mode';
  static const _legacyKey = 'legacy_import_done';

  ThemeMode get themeMode => switch (_prefs.getString(_themeKey)) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  Future<void> setThemeMode(ThemeMode m) =>
      _prefs.setString(_themeKey, m.name);

  bool get legacyImportDone => _prefs.getBool(_legacyKey) ?? false;
  Future<void> setLegacyImportDone() => _prefs.setBool(_legacyKey, true);
}
