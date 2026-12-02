import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart';

enum SpeechInitResult {
  ready,

  /// Người dùng chưa/không cấp quyền micro.
  noPermission,

  /// Máy không có bộ nhận dạng giọng nói (hoặc khởi tạo lỗi) → nên ẩn nút mic.
  unavailable,
}

/// Bọc `speech_to_text` để UI không phụ thuộc trực tiếp vào plugin.
/// Nhận dạng dùng bộ của hệ thống (locale `vi_VN`), có thể cần mạng tùy máy.
class SpeechInputService {
  final SpeechToText _stt = SpeechToText();
  bool _ready = false;
  String? _localeId;

  bool get isListening => _stt.isListening;

  /// Đã được cấp quyền micro chưa (không hiện hộp thoại xin quyền).
  Future<bool> hasPermission() async {
    try {
      return await _stt.hasPermission;
    } catch (e) {
      debugPrint('Kiểm tra quyền micro lỗi: ${e.runtimeType}');
      return false;
    }
  }

  /// Khởi tạo (lần đầu sẽ xin quyền micro). [onStatus]/[onError] báo trạng thái nghe.
  Future<SpeechInitResult> init({
    required void Function(String status) onStatus,
    required void Function(String errorMsg) onError,
  }) async {
    if (_ready) return SpeechInitResult.ready;
    bool ok;
    try {
      ok = await _stt.initialize(
        onStatus: onStatus,
        onError: (e) => onError(e.errorMsg),
      );
    } catch (e) {
      debugPrint('Khởi tạo nhận dạng giọng nói lỗi: ${e.runtimeType}');
      ok = false;
    }
    if (!ok) {
      return await hasPermission() ? SpeechInitResult.unavailable : SpeechInitResult.noPermission;
    }
    _ready = true;
    _localeId = await _pickLocale();
    return SpeechInitResult.ready;
  }

  /// `vi_VN` nếu có; không thì locale bất kỳ có tiền tố `vi`; không có nữa → null
  /// (dùng ngôn ngữ mặc định của hệ thống).
  Future<String?> _pickLocale() async {
    try {
      final locales = await _stt.locales();
      String norm(String id) => id.replaceAll('-', '_').toLowerCase();
      for (final l in locales) {
        if (norm(l.localeId) == 'vi_vn') return l.localeId;
      }
      for (final l in locales) {
        if (norm(l.localeId).startsWith('vi')) return l.localeId;
      }
    } catch (e) {
      debugPrint('Lấy danh sách locale lỗi: ${e.runtimeType}');
    }
    return null;
  }

  Future<void> listen(void Function(String words, bool isFinal) onResult) async {
    await _stt.listen(
      onResult: (r) => onResult(r.recognizedWords, r.finalResult),
      listenOptions: SpeechListenOptions(
        localeId: _localeId,
        partialResults: true,
        listenMode: ListenMode.dictation,
        pauseFor: const Duration(seconds: 3),
        listenFor: const Duration(seconds: 30),
      ),
    );
  }

  Future<void> stop() => _stt.stop();

  Future<void> cancel() => _stt.cancel();
}
