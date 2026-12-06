import 'package:flutter/foundation.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Giữ màn hình sáng khi bé xem video; UI không gọi plugin trực tiếp.
abstract class ScreenAwake {
  Future<void> enable();
  Future<void> disable();
}

/// Cài đặt thật dùng `wakelock_plus`; lỗi chỉ ghi log, không làm hỏng màn hình.
class WakelockScreenAwake implements ScreenAwake {
  const WakelockScreenAwake();

  @override
  Future<void> enable() async {
    try {
      await WakelockPlus.enable();
    } catch (e) {
      debugPrint('Không bật được giữ sáng màn hình: $e');
    }
  }

  @override
  Future<void> disable() async {
    try {
      await WakelockPlus.disable();
    } catch (e) {
      debugPrint('Không tắt được giữ sáng màn hình: $e');
    }
  }
}
