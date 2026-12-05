import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Cài đặt AI không nhạy cảm (model). API key nằm ở `SecureKeyStore`.
class AiSettings {
  const AiSettings({this.model = defaultModel});

  /// Bản lite ổn định nhất khi chạy thử (các model lớn hay 503/timeout,
  /// xem docs/SPIKE.md). Alias "latest" do Google tự trỏ sang bản mới nhất.
  static const String defaultModel = 'gemini-flash-lite-latest';
  static const List<String> availableModels = [
    'gemini-flash-lite-latest',
    'gemini-flash-latest',
    'gemini-4-hydrogen',
    'gemini-4-neon',
    'gemini-3.8-flash',
    'gemini-3.6-flash',
    'gemini-2.5-flash',
  ];

  final String model;

  AiSettings copyWith({String? model}) =>
      AiSettings(model: model ?? this.model);

  Map<String, Object?> toJson() => {'model': model};

  /// Dữ liệu hỏng/thiếu → mặc định.
  factory AiSettings.fromJson(Object? json) {
    if (json is! Map) return const AiSettings();
    final m = json['model'];
    return AiSettings(
      model: m is String && m.trim().isNotEmpty ? m.trim() : defaultModel,
    );
  }
}

class AiSettingsStore {
  AiSettingsStore(this._prefs);

  static const String prefsKey = 'ai_settings';

  final SharedPreferences _prefs;

  AiSettings load() {
    final raw = _prefs.getString(prefsKey);
    if (raw == null) return const AiSettings();
    try {
      return AiSettings.fromJson(jsonDecode(raw));
    } on FormatException {
      return const AiSettings();
    }
  }

  Future<void> save(AiSettings settings) =>
      _prefs.setString(prefsKey, jsonEncode(settings.toJson()));
}
