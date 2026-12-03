import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

enum TtsAvailability {
  /// Sẵn sàng đọc tiếng Việt.
  ready,

  /// Có engine TTS nhưng chưa cài giọng tiếng Việt.
  noVietnameseVoice,

  /// Không dùng được TTS trên máy này.
  unavailable,
}

abstract class TtsService {
  /// Gọi được nhiều lần; chỉ khởi tạo thật ở lần đầu.
  Future<TtsAvailability> init();
  Future<void> speak(String text);
  Future<void> stop();
}

class FlutterTtsService implements TtsService {
  FlutterTtsService([FlutterTts? tts]) : _tts = tts ?? FlutterTts();

  static const String language = 'vi-VN';

  final FlutterTts _tts;
  TtsAvailability? _availability;

  @override
  Future<TtsAvailability> init() async {
    final cached = _availability;
    if (cached != null) return cached;
    try {
      final available = await _tts.isLanguageAvailable(language);
      if (available != true && available != 1) {
        return _availability = TtsAvailability.noVietnameseVoice;
      }
      await _tts.setLanguage(language);
      await _tts.setSpeechRate(0.45);
      return _availability = TtsAvailability.ready;
    } on Object catch (e) {
      debugPrint('Không khởi tạo được TTS: $e');
      return _availability = TtsAvailability.unavailable;
    }
  }

  @override
  Future<void> speak(String text) async {
    if (await init() != TtsAvailability.ready) return;
    try {
      await _tts.stop();
      await _tts.speak(text);
    } on Object catch (e) {
      debugPrint('TTS lỗi khi đọc: $e');
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _tts.stop();
    } on Object catch (e) {
      debugPrint('TTS lỗi khi dừng: $e');
    }
  }
}
