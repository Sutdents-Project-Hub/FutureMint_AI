import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemePreference {
  ThemePreference._(this._store, this.mode);
  static const _key = 'futuremint.themeMode';
  final SharedPreferences? _store;
  ThemeMode mode;
  static Future<ThemePreference> load() async {
    try {
      final store = await SharedPreferences.getInstance();
      return ThemePreference._(
        store,
        ThemeMode.values
                .where((m) => m.name == store.getString(_key))
                .firstOrNull ??
            ThemeMode.system,
      );
    } catch (_) {
      return ThemePreference._(null, ThemeMode.system);
    }
  }

  Future<bool> save(ThemeMode value) async {
    mode = value;
    try {
      return await _store?.setString(_key, value.name) ?? false;
    } catch (_) {
      return false;
    }
  }
}
