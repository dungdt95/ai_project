import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../models/app_settings.dart';
import '../config/app_config.dart';

/// Lưu và đọc cấu hình cá nhân từ SharedPreferences (không hardcode secret).
class SettingsService {
  static const String _prefsKey = 'voice_minutes_app_settings_v1';

  Future<AppSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    AppSettings settings;
    if (raw == null || raw.trim().isEmpty) {
      settings = const AppSettings();
    } else {
      try {
        final decoded = jsonDecode(raw);
        settings = decoded is Map
            ? AppSettings.fromJson(Map<String, dynamic>.from(decoded))
            : const AppSettings();
      } catch (_) {
        settings = const AppSettings();
      }
    }

    // Fallback từ --dart-define nếu người dùng chưa lưu API Key trong máy.
    if (settings.geminiApiKey.trim().isEmpty &&
        AppConfig.envGeminiApiKey.trim().isNotEmpty) {
      settings = settings.copyWith(geminiApiKey: AppConfig.envGeminiApiKey);
    }

    return settings;
  }

  Future<void> save(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(settings.toJson()));
  }
}
