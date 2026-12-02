import 'package:flutter/foundation.dart';
import '../data/repositories/deposit_repository.dart';
import '../data/repositories/loan_repository.dart';
import '../data/repositories/settings_repository.dart';
import 'notification_service.dart';

/// Đồng bộ thông báo với trạng thái sổ tiết kiệm / khoản vay trong DB.
/// Lỗi thông báo không được làm hỏng thao tác chính nên mọi hàm đều nuốt lỗi (chỉ log).
class ReminderScheduler {
  static final _deposits = DepositRepository();
  static final _loans = LoanRepository();
  static final _settings = SettingsRepository();

  /// Hủy hết rồi lên lịch lại cho mọi sổ đang hiệu lực và khoản vay chưa trả đủ.
  static Future<void> rescheduleAll() async {
    try {
      await NotificationService.cancelAll();
      final days = await _settings.getReminderDays();
      for (final d in await _deposits.getAll(status: 'active')) {
        await _scheduleDeposit(d.id!, d.bank?.name ?? '', d.amount, d.dueDate, days);
      }
      for (final l in await _loans.getAll()) {
        if (l.status == 'paid') continue;
        await NotificationService.scheduleLoanReminder(
          id: l.id!,
          borrowerName: l.borrower?.name ?? '',
          amount: l.remaining,
          returnDate: DateTime.parse(l.expectedReturnDate),
          isBorrow: l.isBorrow,
        );
      }
    } catch (e) {
      debugPrint('rescheduleAll thất bại: ${e.runtimeType}');
    }
  }

  /// Gọi sau khi thêm/sửa/tất toán sổ: hủy thông báo cũ, lên lịch lại nếu sổ còn hiệu lực.
  static Future<void> syncDeposit(int id) async {
    try {
      await NotificationService.cancel(id);
      final d = await _deposits.getById(id);
      if (d == null || d.status != 'active') return;
      final days = await _settings.getReminderDays();
      await _scheduleDeposit(id, d.bank?.name ?? '', d.amount, d.dueDate, days);
    } catch (e) {
      debugPrint('syncDeposit thất bại: ${e.runtimeType}');
    }
  }

  /// Gọi sau khi thêm/sửa khoản vay hoặc thêm/xóa lần trả.
  static Future<void> syncLoan(int id) async {
    try {
      await NotificationService.cancelLoan(id);
      final l = await _loans.getById(id);
      if (l == null || l.status == 'paid') return;
      await NotificationService.scheduleLoanReminder(
        id: id,
        borrowerName: l.borrower?.name ?? '',
        amount: l.remaining,
        returnDate: DateTime.parse(l.expectedReturnDate),
        isBorrow: l.isBorrow,
      );
    } catch (e) {
      debugPrint('syncLoan thất bại: ${e.runtimeType}');
    }
  }

  static Future<void> cancelDeposit(int id) async {
    try {
      await NotificationService.cancel(id);
    } catch (e) {
      debugPrint('cancelDeposit thất bại: ${e.runtimeType}');
    }
  }

  static Future<void> cancelLoan(int id) async {
    try {
      await NotificationService.cancelLoan(id);
    } catch (e) {
      debugPrint('cancelLoan thất bại: ${e.runtimeType}');
    }
  }

  static Future<void> _scheduleDeposit(
      int id, String bankName, double amount, String dueDate, int days) {
    return NotificationService.scheduleDepositReminder(
      id: id,
      bankName: bankName,
      amount: amount,
      dueDate: DateTime.parse(dueDate),
      reminderDays: days,
    );
  }
}
