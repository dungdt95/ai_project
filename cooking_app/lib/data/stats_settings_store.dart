import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/stats_settings.dart';

/// Lưu giá ước tính tiết kiệm (không nhạy cảm) trong SharedPreferences.
class StatsSettingsStore {
  StatsSettingsStore(this._prefs);

  static const String prefsKey = 'stats_settings';

  final SharedPreferences _prefs;

  StatsSettings load() {
    final raw = _prefs.getString(prefsKey);
    if (raw == null) return const StatsSettings();
    try {
      return StatsSettings.fromJson(jsonDecode(raw));
    } on FormatException {
      return const StatsSettings();
    }
  }

  Future<void> save(StatsSettings settings) =>
      _prefs.setString(prefsKey, jsonEncode(settings.toJson()));
}
