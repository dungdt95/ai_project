import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';

/// Xác thực bằng sinh trắc học hoặc khóa màn hình (mẫu hình/PIN) của máy.
/// App không tự lưu PIN riêng.
class AuthService {
  AuthService._();

  static final _auth = LocalAuthentication();

  /// true khi hộp thoại xác thực đang mở. Hộp thoại đẩy app vào trạng thái
  /// inactive/paused nên [AppLockGate] phải bỏ qua lifecycle lúc này, nếu không
  /// sẽ khóa lại ngay sau khi mở khóa (vòng lặp).
  static bool inProgress = false;

  static Future<bool> isAvailable() async {
    try {
      return await _auth.isDeviceSupported();
    } catch (e) {
      debugPrint('Kiểm tra hỗ trợ khóa máy lỗi: ${e.runtimeType}');
      return false;
    }
  }

  static Future<bool> authenticate(String reason) async {
    if (inProgress) return false;
    inProgress = true;
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: false,
      );
    } catch (e) {
      // local_auth 3.x ném LocalAuthException (người dùng hủy, chưa cài khóa máy...).
      debugPrint('Xác thực lỗi: ${e.runtimeType}');
      return false;
    } finally {
      inProgress = false;
    }
  }
}
