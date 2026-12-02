import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz_data;
import '../core/utils/date_utils.dart';

class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _initialized = false;

  /// ID thông báo: sổ tiết kiệm = id; khoản vay = [loanIdOffset] + id (tránh đụng nhau).
  static const int loanIdOffset = 1000000;
  static int depositNotificationId(int depositId) => depositId;
  static int loanNotificationId(int loanId) => loanIdOffset + loanId;

  /// Nội dung nhắc hạn: cho vay → người kia cần trả mình; đi vay → mình sắp phải trả.
  static ({String title, String body}) loanReminderText(String borrowerName, bool isBorrow) =>
      isBorrow
          ? (title: 'Sắp đến hạn trả nợ', body: 'Sắp đến hạn trả cho $borrowerName')
          : (title: 'Khoản vay sắp đến hạn trả', body: '$borrowerName cần trả ngày mai');

  static Future<void> init() async {
    if (_initialized) return;
    tz_data.initializeTimeZones();

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidSettings);
    await _plugin.initialize(initSettings);
    _initialized = true;
  }

  static Future<void> requestPermission() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      await Permission.notification.request();
    }
  }

  static Future<void> scheduleDepositReminder({
    required int id,
    required String bankName,
    required double amount,
    required DateTime dueDate,
    required int reminderDays,
  }) async {
    final notifyDate = reminderDateTime(dueDate, reminderDays);
    if (notifyDate.isBefore(DateTime.now())) return;

    await _plugin.zonedSchedule(
      depositNotificationId(id),
      'Sổ tiết kiệm sắp đáo hạn',
      '$bankName - Đáo hạn sau $reminderDays ngày',
      tz.TZDateTime.from(notifyDate, tz.local),
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'deposit_channel',
          'Nhắc đáo hạn sổ tiết kiệm',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  static Future<void> scheduleLoanReminder({
    required int id,
    required String borrowerName,
    required double amount,
    required DateTime returnDate,
    bool isBorrow = false,
  }) async {
    final notifyDate = reminderDateTime(returnDate, 1);
    if (notifyDate.isBefore(DateTime.now())) return;

    final text = loanReminderText(borrowerName, isBorrow);
    await _plugin.zonedSchedule(
      loanNotificationId(id),
      text.title,
      text.body,
      tz.TZDateTime.from(notifyDate, tz.local),
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'loan_channel',
          'Nhắc đến hạn trả nợ',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  static Future<void> cancel(int id) => _plugin.cancel(depositNotificationId(id));
  static Future<void> cancelLoan(int id) => _plugin.cancel(loanNotificationId(id));
  static Future<void> cancelAll() => _plugin.cancelAll();
}
