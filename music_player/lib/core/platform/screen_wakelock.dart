import 'dart:io';
import 'package:flutter/services.dart';

/// Giữ sáng màn hình qua cờ `FLAG_KEEP_SCREEN_ON` của Android (không cần plugin ngoài).
/// Dùng bộ đếm tham chiếu để chuyển từ `LyricsView` -> `TapSyncScreen` -> quay lại
/// không bị tắt nhầm giữ sáng.
class ScreenWakelock {
  ScreenWakelock._();

  static const _channel = MethodChannel('com.daotrongdung.music_player/screen');
  static int _refs = 0;

  static Future<void> acquire() async {
    _refs++;
    if (_refs == 1) await _apply(true);
  }

  static Future<void> release() async {
    if (_refs <= 0) return;
    _refs--;
    if (_refs == 0) await _apply(false);
  }

  static Future<void> _apply(bool enabled) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('setKeepScreenOn', {'enabled': enabled});
    } catch (_) {
      // Bỏ qua trong môi trường test hoặc khi chưa có Activity.
    }
  }
}
