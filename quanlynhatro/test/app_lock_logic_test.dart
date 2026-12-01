import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:quanlynhatro/services/app_lock_service.dart';
import 'package:quanlynhatro/utils/app_lock_logic.dart';

void main() {
  final t0 = DateTime(2026, 12, 1, 10);

  group('shouldLockOnResume', () {
    test('công tắc tắt -> không bao giờ khóa', () {
      expect(
          shouldLockOnResume(
              enabled: false,
              alreadyLocked: true,
              backgroundedAt: t0,
              now: t0.add(const Duration(hours: 5))),
          isFalse);
      expect(shouldLockOnStart(enabled: false), isFalse);
    });

    test('ở nền <= 1 phút -> không khóa; > 1 phút -> khóa', () {
      bool lock(Duration d) => shouldLockOnResume(
          enabled: true,
          alreadyLocked: false,
          backgroundedAt: t0,
          now: t0.add(d));
      expect(lock(const Duration(seconds: 30)), isFalse);
      expect(lock(const Duration(minutes: 1)), isFalse);
      expect(lock(const Duration(minutes: 1, seconds: 1)), isTrue);
    });

    test('đang khóa thì giữ khóa; chưa từng rời nền thì không khóa', () {
      expect(
          shouldLockOnResume(
              enabled: true,
              alreadyLocked: true,
              backgroundedAt: null,
              now: t0),
          isTrue);
      expect(
          shouldLockOnResume(
              enabled: true,
              alreadyLocked: false,
              backgroundedAt: null,
              now: t0),
          isFalse);
      expect(shouldLockOnStart(enabled: true), isTrue);
    });
  });

  group('afterAuth: không bao giờ khóa cứng', () {
    test('thành công -> mở khóa', () {
      final r = afterAuth(AuthResult.success);
      expect(r.locked, isFalse);
      expect(r.disableLock, isFalse);
    });
    test('người dùng hủy -> vẫn khóa, KHÔNG tắt tính năng', () {
      final r = afterAuth(AuthResult.cancelled);
      expect(r.locked, isTrue);
      expect(r.disableLock, isFalse);
    });
    test('lỗi hệ thống -> cho vào và tắt khóa', () {
      final r = afterAuth(AuthResult.systemError);
      expect(r.locked, isFalse);
      expect(r.disableLock, isTrue);
    });
  });

  group('classifyAuthException', () {
    test('hủy/hết giờ/bị ngắt -> cancelled', () {
      for (final c in [
        LocalAuthExceptionCode.userCanceled,
        LocalAuthExceptionCode.timeout,
        LocalAuthExceptionCode.systemCanceled,
        LocalAuthExceptionCode.userRequestedFallback,
      ]) {
        expect(LocalAuthenticator.classifyAuthException(c),
            AuthResult.cancelled,
            reason: '$c');
      }
    });
    test('lỗi khác (chưa đặt khóa màn hình, lỗi thiết bị...) -> systemError', () {
      for (final c in [
        LocalAuthExceptionCode.noCredentialsSet,
        LocalAuthExceptionCode.deviceError,
        LocalAuthExceptionCode.unknownError,
        LocalAuthExceptionCode.uiUnavailable,
      ]) {
        expect(LocalAuthenticator.classifyAuthException(c),
            AuthResult.systemError,
            reason: '$c');
      }
    });
  });
}
