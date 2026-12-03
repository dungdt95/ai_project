import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/data_providers.dart';
import '../../services/gemini_story_service.dart';

class AiSettings {
  const AiSettings({
    this.apiKey = '',
    this.model = GeminiStoryService.defaultModel,
    this.targetWords = 1500,
    this.autoSummarize = true,
  });

  final String apiKey;
  final String model;
  final int targetWords;

  /// Tự động tóm tắt chương mới lưu vào Hồ sơ truyện để AI nhớ mạch truyện.
  final bool autoSummarize;

  bool get hasApiKey => apiKey.trim().isNotEmpty;

  AiSettings copyWith({
    String? apiKey,
    String? model,
    int? targetWords,
    bool? autoSummarize,
  }) => AiSettings(
    apiKey: apiKey ?? this.apiKey,
    model: model ?? this.model,
    targetWords: targetWords ?? this.targetWords,
    autoSummarize: autoSummarize ?? this.autoSummarize,
  );
}

class AiSettingsNotifier extends Notifier<AiSettings> {
  static const _kApiKey = 'geminiApiKey';
  static const _kModel = 'geminiModel';
  static const _kTargetWords = 'aiTargetWords';
  static const _kAutoSummarize = 'aiAutoSummarize';

  static const _deprecatedModels = {
    'gemini-2.5-flash',
    'gemini-2.5-pro',
    'gemini-2.0-flash',
  };

  @override
  AiSettings build() {
    final p = ref.watch(sharedPreferencesProvider);
    final rawModel = (p.getString(_kModel) ?? '').trim();
    final model = (rawModel.isEmpty || _deprecatedModels.contains(rawModel))
        ? GeminiStoryService.defaultModel
        : rawModel;
    return AiSettings(
      apiKey: p.getString(_kApiKey) ?? '',
      model: model,
      targetWords: p.getInt(_kTargetWords) ?? 1500,
      autoSummarize: p.getBool(_kAutoSummarize) ?? true,
    );
  }

  Future<void> save(AiSettings next) async {
    state = next;
    final p = ref.read(sharedPreferencesProvider);
    await Future.wait([
      p.setString(_kApiKey, next.apiKey.trim()),
      p.setString(
        _kModel,
        next.model.trim().isEmpty
            ? GeminiStoryService.defaultModel
            : next.model.trim(),
      ),
      p.setInt(_kTargetWords, next.targetWords),
      p.setBool(_kAutoSummarize, next.autoSummarize),
    ]);
  }
}

final aiSettingsProvider = NotifierProvider<AiSettingsNotifier, AiSettings>(
  AiSettingsNotifier.new,
);

final geminiStoryServiceProvider = Provider<GeminiStoryService>((ref) {
  final svc = GeminiStoryService();
  ref.onDispose(svc.close);
  return svc;
});
