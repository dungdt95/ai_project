import '../../core/services/tts_service.dart';
import '../../models/recipe.dart';

/// Đọc bước nấu bằng TTS; báo (một lần) nếu máy thiếu giọng tiếng Việt.
class CookingSpeaker {
  CookingSpeaker(this._tts, this._notify);

  final TtsService _tts;
  final void Function(String message) _notify;
  bool _noticeShown = false;

  static String speechText(RecipeStep s) =>
      'Bước ${s.order}. ${s.title.isEmpty ? '' : '${s.title}. '}${s.instruction}';

  /// false nếu máy không đọc được tiếng Việt (đã báo người dùng một lần).
  Future<bool> ensure() async {
    final availability = await _tts.init();
    if (availability == TtsAvailability.ready) return true;
    if (!_noticeShown) {
      _noticeShown = true;
      _notify(
        availability == TtsAvailability.noVietnameseVoice
            ? 'Máy chưa cài giọng đọc tiếng Việt. Hãy cài trong Cài đặt > Chuyển văn bản thành giọng nói.'
            : 'Máy không hỗ trợ đọc thành tiếng.',
      );
    }
    return false;
  }

  Future<void> speak(RecipeStep step) async {
    if (!await ensure()) return;
    await _tts.speak(speechText(step));
  }
}
