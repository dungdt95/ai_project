import 'package:flutter/material.dart';

import '../core/utils/json_utils.dart';

enum LanguagePair {
  viJa('vi_ja', 'Việt ↔ Nhật', 'vi', 'ja'),
  viEn('vi_en', 'Việt ↔ Anh', 'vi', 'en'),
  jaEn('ja_en', 'Nhật ↔ Anh', 'ja', 'en'),
  auto('auto', 'Tự động (Việt / Nhật / Anh)', 'auto', 'vi');

  const LanguagePair(this.id, this.labelVi, this.langA, this.langB);

  final String id;
  final String labelVi;
  final String langA;
  final String langB;

  static LanguagePair fromId(String? id) {
    return LanguagePair.values.firstWhere(
      (e) => e.id == id,
      orElse: () => LanguagePair.viJa,
    );
  }
}

enum JapanesePoliteness {
  keigo('keigo', 'Công sở (Keigo / Desu-Masu)'),
  casual('casual', 'Thân mật (Casual)');

  const JapanesePoliteness(this.id, this.labelVi);

  final String id;
  final String labelVi;

  static JapanesePoliteness fromId(String? id) {
    return JapanesePoliteness.values.firstWhere(
      (e) => e.id == id,
      orElse: () => JapanesePoliteness.keigo,
    );
  }
}

enum AppThemePreference {
  system('system', 'Theo hệ thống', ThemeMode.system),
  light('light', 'Sáng', ThemeMode.light),
  dark('dark', 'Tối', ThemeMode.dark);

  const AppThemePreference(this.id, this.labelVi, this.themeMode);

  final String id;
  final String labelVi;
  final ThemeMode themeMode;

  static AppThemePreference fromId(String? id) {
    return AppThemePreference.values.firstWhere(
      (e) => e.id == id,
      orElse: () => AppThemePreference.system,
    );
  }
}

/// Cài đặt cá nhân hóa ứng dụng lưu trong SharedPreferences.
class AppSettings {
  const AppSettings({
    this.geminiApiKey = '',
    this.defaultLanguagePair = LanguagePair.viJa,
    this.japanesePoliteness = JapanesePoliteness.keigo,
    this.showJapaneseReading = true,
    this.autoPlayTts = false,
    this.customGlossary = const [],
    this.themePreference = AppThemePreference.system,
  });

  final String geminiApiKey;
  final LanguagePair defaultLanguagePair;
  final JapanesePoliteness japanesePoliteness;
  final bool showJapaneseReading;
  final bool autoPlayTts;
  final List<String> customGlossary;
  final AppThemePreference themePreference;

  bool get hasApiKey => geminiApiKey.trim().isNotEmpty;

  AppSettings copyWith({
    String? geminiApiKey,
    LanguagePair? defaultLanguagePair,
    JapanesePoliteness? japanesePoliteness,
    bool? showJapaneseReading,
    bool? autoPlayTts,
    List<String>? customGlossary,
    AppThemePreference? themePreference,
  }) {
    return AppSettings(
      geminiApiKey: geminiApiKey ?? this.geminiApiKey,
      defaultLanguagePair: defaultLanguagePair ?? this.defaultLanguagePair,
      japanesePoliteness: japanesePoliteness ?? this.japanesePoliteness,
      showJapaneseReading: showJapaneseReading ?? this.showJapaneseReading,
      autoPlayTts: autoPlayTts ?? this.autoPlayTts,
      customGlossary: customGlossary ?? this.customGlossary,
      themePreference: themePreference ?? this.themePreference,
    );
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      geminiApiKey: (json['geminiApiKey'] ?? '').toString(),
      defaultLanguagePair: LanguagePair.fromId(
        json['defaultLanguagePair']?.toString(),
      ),
      japanesePoliteness: JapanesePoliteness.fromId(
        json['japanesePoliteness']?.toString(),
      ),
      showJapaneseReading: JsonUtils.parseBool(
        json['showJapaneseReading'],
        fallback: true,
      ),
      autoPlayTts: JsonUtils.parseBool(json['autoPlayTts'], fallback: false),
      customGlossary: JsonUtils.stringList(json['customGlossary']),
      themePreference: AppThemePreference.fromId(
        json['themePreference']?.toString(),
      ),
    );
  }

  Map<String, dynamic> toJson() => {
        'geminiApiKey': geminiApiKey,
        'defaultLanguagePair': defaultLanguagePair.id,
        'japanesePoliteness': japanesePoliteness.id,
        'showJapaneseReading': showJapaneseReading,
        'autoPlayTts': autoPlayTts,
        'customGlossary': customGlossary,
        'themePreference': themePreference.id,
      };
}
