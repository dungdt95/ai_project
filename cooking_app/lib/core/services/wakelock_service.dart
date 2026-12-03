import 'package:flutter/foundation.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Giữ màn hình sáng khi nấu.
abstract class WakelockService {
  Future<void> enable();
  Future<void> disable();
}

class PlusWakelockService implements WakelockService {
  const PlusWakelockService();

  @override
  Future<void> enable() => _safe(() => WakelockPlus.enable());

  @override
  Future<void> disable() => _safe(() => WakelockPlus.disable());

  Future<void> _safe(Future<void> Function() action) async {
    try {
      await action();
    } on Object catch (e) {
      debugPrint('Wakelock lỗi: $e');
    }
  }
}
