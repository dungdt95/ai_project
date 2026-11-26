import 'package:flutter/material.dart' show ThemeMode;

import '../progress_db/progress_database.dart';

/// Folder ID Drive mặc định khi người dùng chưa nhập: `--dart-define=DRIVE_FOLDER_ID=...`
/// (hoặc trong `dart_defines.json`). Rỗng nếu không truyền.
const defaultDriveFolderId = String.fromEnvironment('DRIVE_FOLDER_ID');

/// Khoá trong bảng `app_settings`.
abstract final class SettingKeys {
  static const showFurigana = 'show_furigana';
  static const autoPlayAudio = 'auto_play_audio';
  static const themeMode = 'theme_mode';
  static const driveFolderId = 'drive_folder_id';
  static const googleServerClientId = 'google_server_client_id';
  static const dailyNewCards = 'daily_new_cards';
  static const targetRetention = 'target_retention';

  /// Epoch ms UTC của lần sao lưu gần nhất (M5.1); nhắc sao lưu nếu quá 7 ngày.
  static const lastBackupAt = 'last_backup_at';
}

const defaultDailyNewCards = 20;
const defaultTargetRetention = 0.9;

int clampDailyNewCards(int v) => v.clamp(0, 200);

double clampRetention(double v) => v.clamp(0.7, 0.99);

class AppSettingsData {
  const AppSettingsData({
    this.showFurigana = true,
    this.autoPlayAudio = true,
    this.themeMode = ThemeMode.system,
    this.driveFolderId = '',
    this.googleServerClientId = '',
    this.dailyNewCards = defaultDailyNewCards,
    this.targetRetention = defaultTargetRetention,
  });

  final bool showFurigana;

  /// Tự phát âm khi hiện thẻ flashcard.
  final bool autoPlayAudio;
  final ThemeMode themeMode;
  final String driveFolderId;

  /// Web client ID (OAuth) dùng cho google_sign_in v7; rỗng = dùng giá trị `--dart-define`.
  final String googleServerClientId;

  /// Số thẻ mới tối đa mỗi ngày (ngày địa phương).
  final int dailyNewCards;

  /// Mức nhớ mong muốn của FSRS (0,7–0,99).
  final double targetRetention;

  AppSettingsData copyWith({
    bool? showFurigana,
    bool? autoPlayAudio,
    ThemeMode? themeMode,
    String? driveFolderId,
    String? googleServerClientId,
    int? dailyNewCards,
    double? targetRetention,
  }) => AppSettingsData(
    showFurigana: showFurigana ?? this.showFurigana,
    autoPlayAudio: autoPlayAudio ?? this.autoPlayAudio,
    themeMode: themeMode ?? this.themeMode,
    driveFolderId: driveFolderId ?? this.driveFolderId,
    googleServerClientId: googleServerClientId ?? this.googleServerClientId,
    dailyNewCards: dailyNewCards ?? this.dailyNewCards,
    targetRetention: targetRetention ?? this.targetRetention,
  );
}

/// Lưu cài đặt người dùng trong `progress.db` (bảng `app_settings`).
class SettingsRepository {
  SettingsRepository(this._db);

  final ProgressDatabase _db;

  Future<AppSettingsData> load() async {
    final m = await _db.allSettings();
    return AppSettingsData(
      showFurigana: m[SettingKeys.showFurigana] != '0',
      autoPlayAudio: m[SettingKeys.autoPlayAudio] != '0',
      themeMode: _parseTheme(m[SettingKeys.themeMode]),
      driveFolderId: m[SettingKeys.driveFolderId] ?? defaultDriveFolderId,
      googleServerClientId: m[SettingKeys.googleServerClientId] ?? '',
      dailyNewCards: clampDailyNewCards(int.tryParse(m[SettingKeys.dailyNewCards] ?? '') ?? defaultDailyNewCards),
      targetRetention: clampRetention(double.tryParse(m[SettingKeys.targetRetention] ?? '') ?? defaultTargetRetention),
    );
  }

  Future<void> setShowFurigana(bool v) => _db.setSetting(SettingKeys.showFurigana, v ? '1' : '0');

  Future<void> setAutoPlayAudio(bool v) => _db.setSetting(SettingKeys.autoPlayAudio, v ? '1' : '0');

  Future<void> setThemeMode(ThemeMode m) => _db.setSetting(SettingKeys.themeMode, m.name);

  Future<void> setDriveFolderId(String id) => _db.setSetting(SettingKeys.driveFolderId, id);

  Future<void> setGoogleServerClientId(String id) => _db.setSetting(SettingKeys.googleServerClientId, id);

  Future<void> setDailyNewCards(int v) => _db.setSetting(SettingKeys.dailyNewCards, clampDailyNewCards(v).toString());

  Future<void> setTargetRetention(double v) =>
      _db.setSetting(SettingKeys.targetRetention, clampRetention(v).toStringAsFixed(2));

  static ThemeMode _parseTheme(String? s) =>
      ThemeMode.values.firstWhere((m) => m.name == s, orElse: () => ThemeMode.system);
}
