import 'package:local_auth/local_auth.dart';

import '../repositories/settings_repository.dart';
import '../utils/app_lock_logic.dart';

/// Lớp bọc plugin xác thực để logic/test không gọi plugin thật.
abstract class Authenticator {
  /// Máy có khóa màn hình/vân tay/khuôn mặt dùng được không.
  Future<bool> isSupported();

  Future<AuthResult> authenticate(String reason);
}

class LocalAuthenticator implements Authenticator {
  final LocalAuthentication _auth = LocalAuthentication();

  @override
  Future<bool> isSupported() async {
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<AuthResult> authenticate(String reason) async {
    try {
      final ok = await _auth.authenticate(
        localizedReason: reason,
        // false: cho phép dùng mã PIN/hình mở khóa của máy khi không có vân tay.
        biometricOnly: false,
      );
      return ok ? AuthResult.success : AuthResult.cancelled;
    } on LocalAuthException catch (e) {
      return classifyAuthException(e.code);
    } catch (_) {
      return AuthResult.systemError;
    }
  }

  /// Người dùng chủ động hủy/hết giờ/bị ngắt (app xuống nền) -> vẫn khóa, cho
  /// thử lại. Mọi lỗi khác (chưa đặt khóa màn hình, lỗi thiết bị...) -> lỗi hệ
  /// thống.
  static AuthResult classifyAuthException(LocalAuthExceptionCode code) {
    switch (code) {
      case LocalAuthExceptionCode.userCanceled:
      case LocalAuthExceptionCode.timeout:
      case LocalAuthExceptionCode.systemCanceled:
      case LocalAuthExceptionCode.userRequestedFallback:
      case LocalAuthExceptionCode.authInProgress:
        return AuthResult.cancelled;
      default:
        return AuthResult.systemError;
    }
  }
}

/// Cài đặt khóa app (khóa trong bảng `settings`, mặc định TẮT).
class AppLockSettings {
  static const String keyEnabled = 'app_lock_on';

  static Future<bool> isEnabled(SettingsRepository s) async =>
      (await s.get(keyEnabled)) == '1';

  static Future<void> setEnabled(SettingsRepository s, bool on) =>
      s.set(keyEnabled, on ? '1' : '0');
}
