import 'package:flutter_tts/flutter_tts.dart';

/// Ngôn ngữ mặc định của [TtsService.speak] (Nghe rảnh tay đọc nghĩa tiếng Việt).
const ttsLangVietnamese = 'vi-VN';

/// Ngôn ngữ đọc tiếng Nhật trong chat (M13.3).
const ttsLangJapanese = 'ja-JP';

/// Đọc văn bản bằng giọng của máy (offline). Tách interface để test dùng bản giả (DEV_RULES §2.5).
abstract interface class TtsService {
  /// Máy có giọng `vi-VN` không. Không ném lỗi: mọi sự cố coi như không có.
  Future<bool> isVietnameseAvailable();

  /// Máy có giọng cho [lang] (vd `ja-JP`) không. Không ném lỗi: mọi sự cố coi như không có.
  Future<bool> isLanguageAvailable(String lang);

  /// Đọc [text] bằng giọng [lang] (mặc định `vi-VN`); hoàn tất khi đọc xong hoặc bị [stop].
  /// [speed] 0.75–1.25 (1.0 = bình thường).
  Future<void> speak(String text, {double speed = 1.0, String lang = ttsLangVietnamese});

  Future<void> stop();

  Future<void> dispose();
}

/// Bản thật dùng `flutter_tts`; engine được tạo lười ở lần dùng đầu.
class FlutterTtsService implements TtsService {
  FlutterTts? _tts;
  bool _ready = false;
  String? _lang;

  FlutterTts get _engine => _tts ??= FlutterTts();

  @override
  Future<bool> isVietnameseAvailable() => isLanguageAvailable(ttsLangVietnamese);

  @override
  Future<bool> isLanguageAvailable(String lang) async {
    try {
      final r = await _engine.isLanguageAvailable(lang);
      return r == true || r == 1;
    } on Object {
      return false;
    }
  }

  Future<void> _prepare(String lang) async {
    if (!_ready) {
      await _engine.awaitSpeakCompletion(true);
      _ready = true;
    }
    if (_lang != lang) {
      await _engine.setLanguage(lang);
      _lang = lang;
    }
  }

  @override
  Future<void> speak(String text, {double speed = 1.0, String lang = ttsLangVietnamese}) async {
    await _prepare(lang);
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
    _lang = null;
    await t?.stop();
  }
}
