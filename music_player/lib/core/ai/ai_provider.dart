import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/hive_boxes.dart';
import 'ai_settings.dart';
import 'gemini_client.dart';

const _keyAiSettings = 'ai_settings';

final geminiClientProvider = Provider<GeminiClient>((_) => GeminiClient());

class AiSettingsNotifier extends StateNotifier<AiSettings> {
  AiSettingsNotifier()
      : super(AiSettings.fromMap(HiveBoxes.settings.get(_keyAiSettings)));

  Future<void> update(AiSettings next) async {
    await HiveBoxes.settings.put(_keyAiSettings, next.toMap());
    state = next;
  }

  Future<void> setApiKey(String apiKey) =>
      update(state.copyWith(apiKey: apiKey.trim()));

  Future<void> setModel(String model) => update(state.copyWith(model: model));

  Future<void> setAutoCleanOnDownload(bool value) =>
      update(state.copyWith(autoCleanOnDownload: value));

  Future<void> setVerifyWithAudio(bool value) =>
      update(state.copyWith(verifyWithAudio: value));

  /// Nạp lại từ Hive (dùng sau khi phục hồi bản sao lưu).
  void reloadFromHive() {
    state = AiSettings.fromMap(HiveBoxes.settings.get(_keyAiSettings));
  }
}

final aiSettingsProvider =
    StateNotifierProvider<AiSettingsNotifier, AiSettings>(
  (_) => AiSettingsNotifier(),
);
