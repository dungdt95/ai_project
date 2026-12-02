/// Cài đặt trợ lý AI (BYOK – Gemini API Key cá nhân), lưu trong `HiveBoxes.settings`.
class AiSettings {
  const AiSettings({
    this.apiKey = '',
    this.model = defaultModel,
    this.autoCleanOnDownload = false,
  });

  static const defaultModel = 'gemini-4-hydrogen';
  static const availableModels = [
    'gemini-4-hydrogen',
    'gemini-4-neon',
    'gemini-3.8-flash',
    'gemini-3.6-flash',
    'gemini-2.5-flash',
  ];

  final String apiKey;
  final String model;
  final bool autoCleanOnDownload;

  bool get hasApiKey => apiKey.trim().isNotEmpty;

  AiSettings copyWith({
    String? apiKey,
    String? model,
    bool? autoCleanOnDownload,
  }) =>
      AiSettings(
        apiKey: apiKey ?? this.apiKey,
        model: model ?? this.model,
        autoCleanOnDownload: autoCleanOnDownload ?? this.autoCleanOnDownload,
      );

  Map<String, dynamic> toMap({bool includeApiKey = true}) => {
        if (includeApiKey) 'apiKey': apiKey,
        'model': model,
        'autoCleanOnDownload': autoCleanOnDownload,
      };

  static AiSettings fromMap(Object? raw) {
    if (raw is! Map) return const AiSettings();
    final key = raw['apiKey'];
    final model = raw['model'];
    final autoClean = raw['autoCleanOnDownload'];
    return AiSettings(
      apiKey: key is String ? key.trim() : '',
      model: model is String && model.trim().isNotEmpty
          ? model.trim()
          : defaultModel,
      autoCleanOnDownload: autoClean is bool ? autoClean : false,
    );
  }
}
