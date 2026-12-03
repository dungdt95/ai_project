import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../utils/formatters.dart';

/// Dịch vụ đọc to bản dịch (`vi`, `ja`, `en`) dùng `flutter_tts`.
class TtsService {
  TtsService() : _tts = FlutterTts();

  final FlutterTts _tts;
  bool _initialized = false;

  Future<void> _ensureInit() async {
    if (_initialized) return;
    try {
      await _tts.setSpeechRate(0.48);
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);
      _initialized = true;
    } catch (e) {
      debugPrint('Khởi tạo TTS không khả dụng: $e');
    }
  }

  Future<void> speak(String text, String languageCode) async {
    final clean = text.trim();
    if (clean.isEmpty) return;
    try {
      await _ensureInit();
      await _tts.stop();
      await _tts.setLanguage(_localeForLang(languageCode));
      await _tts.speak(clean);
    } catch (e) {
      debugPrint('Không thể đọc TTS: $e');
    }
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (e) {
      debugPrint('Lỗi dừng TTS: $e');
    }
  }

  String _localeForLang(String code) {
    switch (AppFormatters.normalizeLangCode(code)) {
      case 'ja':
        return 'ja-JP';
      case 'en':
        return 'en-US';
      case 'vi':
      default:
        return 'vi-VN';
    }
  }
}
