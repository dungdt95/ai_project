/// Cấu hình ứng dụng & hằng số hệ thống.
abstract final class AppConfig {
  /// API Key mặc định được truyền qua `--dart-define=GEMINI_API_KEY=...`.
  /// Tuyệt đối không hardcode API Key trong mã nguồn.
  static const String envGeminiApiKey = String.fromEnvironment(
    'GEMINI_API_KEY',
  );

  static const String geminiBaseUrl =
      'https://generativelanguage.googleapis.com';
  static const String geminiModel = 'gemini-2.5-flash';

  /// Endpoint & model cho Gemini Multimodal Live API (WebSocket).
  static const String geminiLiveWebSocketBaseUrl =
      'wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent';
  static const String geminiLiveModel =
      'gemini-2.5-flash-native-audio-latest';
  static const List<String> geminiLiveFallbackModels = [
    'gemini-2.5-flash-native-audio-latest',
    'gemini-2.5-flash-native-audio-preview-12-2025',
  ];

  static const Duration uploadTimeout = Duration(minutes: 5);
  static const Duration analyzeTimeout = Duration(minutes: 3);
  static const Duration liveTranslateTimeout = Duration(seconds: 25);
  static const Duration connectionTestTimeout = Duration(seconds: 15);
  static const Duration liveWebSocketConnectTimeout = Duration(seconds: 10);

  /// Ngưỡng chia block tự động cho cuộc họp siêu dài (> 45 phút -> block 25 phút).
  static const int longMeetingThresholdMs = 45 * 60 * 1000;
  static const int chunkBlockDurationMs = 25 * 60 * 1000;

  /// Cấu hình ghi âm chuẩn tiết kiệm dung lượng: AAC/M4A 16kHz mono ~40kbps.
  static const int recordSampleRate = 16000;
  static const int recordBitRate = 40000;
  static const int recordChannels = 1;

  static const List<String> defaultTags = [
    'Công việc',
    'Đối tác',
    'Gia đình',
    'Cá nhân',
  ];

  static const List<String> supportedAudioExtensions = ['m4a', 'mp3', 'wav'];

  static String mimeTypeForPath(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.mp3')) return 'audio/mpeg';
    if (lower.endsWith('.wav')) return 'audio/wav';
    if (lower.endsWith('.ogg')) return 'audio/ogg';
    if (lower.endsWith('.flac')) return 'audio/flac';
    return 'audio/mp4';
  }
}
