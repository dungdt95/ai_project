import 'package:flutter_tts/flutter_tts.dart';

/// Đọc nghĩa tiếng Việt bằng giọng của máy (offline). Tách interface để test dùng bản giả (DEV_RULES §2.5).
abstract interface class TtsService {
  /// Máy có giọng `vi-VN` không. Không ném lỗi: mọi sự cố coi như không có.
  Future<bool> isVietnameseAvailable();

  /// Đọc [text]; hoàn tất khi đọc xong hoặc bị [stop]. [speed] 0.75–1.25 (1.0 = bình thường).
  Future<void> speak(String text, {double speed = 1.0});

  Future<void> stop();

  Future<void> dispose();
}

/// Bản thật dùng `flutter_tts`; engine được tạo lười ở lần dùng đầu.
class FlutterTtsService implements TtsService {
  FlutterTts? _tts;
  bool _ready = false;

  FlutterTts get _engine => _tts ??= FlutterTts();

  @override
  Future<bool> isVietnameseAvailable() async {
    try {
      final r = await _engine.isLanguageAvailable('vi-VN');
      return r == true || r == 1;
    } on Object {
      return false;
    }
  }

  Future<void> _prepare() async {
    if (_ready) return;
    await _engine.awaitSpeakCompletion(true);
    await _engine.setLanguage('vi-VN');
    _ready = true;
  }

  @override
  Future<void> speak(String text, {double speed = 1.0}) async {
    await _prepare();
    // flutter_tts Android: 0.5 là tốc độ bình thường.
    await _engine.setSpeechRate((0.5 * speed).clamp(0.1, 1.0));
    await _engine.speak(text);
  }

  @override
  Future<void> stop() async {
    try {
      await _tts?.stop();
    } on Object {
      // Engine chưa sẵn sàng thì không có gì để dừng.
    }
  }

  @override
  Future<void> dispose() async {
    final t = _tts;
    _tts = null;
    _ready = false;
    await t?.stop();
  }
}
