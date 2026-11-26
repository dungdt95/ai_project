import 'package:wakelock_plus/wakelock_plus.dart';

/// Giữ màn hình sáng trong phòng thi. Tách interface để test (DEV_RULES §2.5).
abstract interface class WakelockService {
  Future<void> enable();
  Future<void> disable();
}

class WakelockPlusService implements WakelockService {
  const WakelockPlusService();

  @override
  Future<void> enable() async {
    try {
      await WakelockPlus.enable();
    } on Object {
      // Không giữ được màn hình sáng không được làm hỏng bài thi.
    }
  }

  @override
  Future<void> disable() async {
    try {
      await WakelockPlus.disable();
    } on Object {
      // như trên
    }
  }
}
