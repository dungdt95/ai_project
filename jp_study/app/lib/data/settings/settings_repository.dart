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

  // M6: thói quen hằng ngày, phản hồi, chia phiên.
  static const dailyCardGoal = 'daily_card_goal';
  static const streakFreezesCount = 'streak_freezes_count';
  static const lastFreezeAwardDay = 'last_freeze_award_day';

  /// Lịch sử đổi mục tiêu ngày (xem `encodeGoalHistory`) để đổi mục tiêu không áp ngược lên ngày đã qua.
  static const dailyGoalHistory = 'daily_goal_history';
  static const soundEnabled = 'sound_enabled';
  static const hapticEnabled = 'haptic_enabled';
  static const sessionChunkSize = 'session_chunk_size';

  // M7: chế độ ôn đa dạng.
  static const reviewModesEnabled = 'review_modes_enabled';
  static const typingModeEnabled = 'typing_mode_enabled';

  // M12: AI Sensei. API key KHÔNG nằm ở đây (progress.db đi vào sao lưu) mà ở flutter_secure_storage.
  static const chatModel = 'chat_model';
  static const chatSendContext = 'chat_send_context';
  static const chatMaxOutputTokens = 'chat_max_output_tokens';
}

const defaultDailyNewCards = 20;
const defaultTargetRetention = 0.9;

const defaultDailyCardGoal = 30;
const dailyCardGoalChoices = [15, 30, 60];
const defaultSessionChunkSize = 20;
const sessionChunkChoices = [10, 20, 30];

/// Model Gemini mặc định cho chat (Stable, có free tier). Chỉ khai báo ở đây; nơi khác đọc từ cài đặt.
const defaultChatModel = 'gemini-3.8-flash';

/// Lựa chọn thứ hai (nhanh, rẻ); người dùng còn nhập được ID tuỳ chỉnh.
const liteChatModel = 'gemini-3.5-flash-lite';
// Gemini 3.x tính cả token "suy nghĩ" vào giới hạn này → 1024 dễ cắt ngang câu giải thích.
const defaultChatMaxOutputTokens = 4096;

/// ID model hợp lệ: chữ, số, `.`, `-`, `_` (đi vào đường dẫn URL nên không cho ký tự khác).
final _modelIdPattern = RegExp(r'^[A-Za-z0-9._-]{1,80}$');

bool isValidChatModel(String id) => _modelIdPattern.hasMatch(id);

int clampChatMaxOutputTokens(int v) => v.clamp(64, 8192);

int clampDailyNewCards(int v) => v.clamp(0, 200);

/// Về giá trị gần nhất trong [choices] (dữ liệu lạ/cũ không làm hỏng UI).
int snapToChoice(int v, List<int> choices, int fallback) => choices.contains(v) ? v : fallback;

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
    this.dailyCardGoal = defaultDailyCardGoal,
    this.soundEnabled = true,
    this.hapticEnabled = true,
    this.sessionChunkSize = defaultSessionChunkSize,
    this.reviewModesEnabled = true,
    this.typingModeEnabled = false,
    this.chatModel = defaultChatModel,
    this.chatSendContext = true,
    this.chatMaxOutputTokens = defaultChatMaxOutputTokens,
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

  /// Mục tiêu số lượt ôn mỗi ngày (15/30/60).
  final int dailyCardGoal;
  final bool soundEnabled, hapticEnabled;

  /// Số thẻ tối đa mỗi phiên ôn (10/20/30).
  final int sessionChunkSize;

  /// Xoay vòng chế độ hỏi khi ôn (điền khuyết, nghe); tắt = luôn lật thẻ.
  final bool reviewModesEnabled;

  /// Cho phép chế độ gõ kana (mặc định tắt vì cần bàn phím).
  final bool typingModeEnabled;

  /// ID model Gemini dùng cho chat.
  final String chatModel;

  /// Gửi ngữ cảnh học (thẻ hay quên, lỗi gần đây) kèm câu hỏi chat.
  final bool chatSendContext;
  final int chatMaxOutputTokens;

  AppSettingsData copyWith({
    bool? showFurigana,
    bool? autoPlayAudio,
    ThemeMode? themeMode,
    String? driveFolderId,
    String? googleServerClientId,
    int? dailyNewCards,
    double? targetRetention,
    int? dailyCardGoal,
    bool? soundEnabled,
    bool? hapticEnabled,
    int? sessionChunkSize,
    bool? reviewModesEnabled,
    bool? typingModeEnabled,
    String? chatModel,
    bool? chatSendContext,
    int? chatMaxOutputTokens,
  }) => AppSettingsData(
    showFurigana: showFurigana ?? this.showFurigana,
    autoPlayAudio: autoPlayAudio ?? this.autoPlayAudio,
    themeMode: themeMode ?? this.themeMode,
    driveFolderId: driveFolderId ?? this.driveFolderId,
    googleServerClientId: googleServerClientId ?? this.googleServerClientId,
    dailyNewCards: dailyNewCards ?? this.dailyNewCards,
    targetRetention: targetRetention ?? this.targetRetention,
    dailyCardGoal: dailyCardGoal ?? this.dailyCardGoal,
    soundEnabled: soundEnabled ?? this.soundEnabled,
    hapticEnabled: hapticEnabled ?? this.hapticEnabled,
    sessionChunkSize: sessionChunkSize ?? this.sessionChunkSize,
    reviewModesEnabled: reviewModesEnabled ?? this.reviewModesEnabled,
    typingModeEnabled: typingModeEnabled ?? this.typingModeEnabled,
    chatModel: chatModel ?? this.chatModel,
    chatSendContext: chatSendContext ?? this.chatSendContext,
    chatMaxOutputTokens: chatMaxOutputTokens ?? this.chatMaxOutputTokens,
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
      dailyCardGoal: snapToChoice(
        int.tryParse(m[SettingKeys.dailyCardGoal] ?? '') ?? 0,
        dailyCardGoalChoices,
        defaultDailyCardGoal,
      ),
      soundEnabled: m[SettingKeys.soundEnabled] != '0',
      hapticEnabled: m[SettingKeys.hapticEnabled] != '0',
      sessionChunkSize: snapToChoice(
        int.tryParse(m[SettingKeys.sessionChunkSize] ?? '') ?? 0,
        sessionChunkChoices,
        defaultSessionChunkSize,
      ),
      reviewModesEnabled: m[SettingKeys.reviewModesEnabled] != '0',
      typingModeEnabled: m[SettingKeys.typingModeEnabled] == '1',
      chatModel: isValidChatModel(m[SettingKeys.chatModel] ?? '') ? m[SettingKeys.chatModel]! : defaultChatModel,
      chatSendContext: m[SettingKeys.chatSendContext] != '0',
      chatMaxOutputTokens: clampChatMaxOutputTokens(
        int.tryParse(m[SettingKeys.chatMaxOutputTokens] ?? '') ?? defaultChatMaxOutputTokens,
      ),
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

  Future<void> setDailyCardGoal(int v) =>
      _db.setSetting(SettingKeys.dailyCardGoal, snapToChoice(v, dailyCardGoalChoices, defaultDailyCardGoal).toString());

  Future<void> setSoundEnabled(bool v) => _db.setSetting(SettingKeys.soundEnabled, v ? '1' : '0');

  Future<void> setHapticEnabled(bool v) => _db.setSetting(SettingKeys.hapticEnabled, v ? '1' : '0');

  Future<void> setSessionChunkSize(int v) => _db.setSetting(
    SettingKeys.sessionChunkSize,
    snapToChoice(v, sessionChunkChoices, defaultSessionChunkSize).toString(),
  );

  Future<void> setReviewModesEnabled(bool v) => _db.setSetting(SettingKeys.reviewModesEnabled, v ? '1' : '0');

  Future<void> setTypingModeEnabled(bool v) => _db.setSetting(SettingKeys.typingModeEnabled, v ? '1' : '0');

  /// Model không hợp lệ (rỗng/ký tự lạ) bị bỏ qua, giữ giá trị hiện tại.
  Future<void> setChatModel(String id) async {
    if (isValidChatModel(id)) await _db.setSetting(SettingKeys.chatModel, id);
  }

  Future<void> setChatSendContext(bool v) => _db.setSetting(SettingKeys.chatSendContext, v ? '1' : '0');

  static ThemeMode _parseTheme(String? s) =>
      ThemeMode.values.firstWhere((m) => m.name == s, orElse: () => ThemeMode.system);
}
