import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

enum ScheduleOutcome {
  /// Báo đúng giờ kể cả khi máy ở chế độ chờ.
  exact,

  /// Chưa có quyền báo thức chính xác: có thể trễ vài phút.
  inexact,

  /// Không đặt được thông báo (hẹn giờ trong app vẫn chạy).
  failed,
}

/// Kênh thông báo: hẹn giờ nấu (kiểu báo thức), nhắc hạn dùng hoặc nhắc nấu ăn
/// hằng ngày (thông báo thường; `dailyReminder` lặp lại mỗi ngày vào giờ đã đặt).
enum NotificationChannelKind { timer, pantryExpiry, dailyReminder }

abstract class TimerNotificationService {
  Future<void> init();

  /// Xin POST_NOTIFICATIONS (Android 13+). true nếu đã được cấp.
  Future<bool> requestPermission();

  Future<ScheduleOutcome> schedule({
    required int id,
    required String title,
    required String body,
    required int atMs,
    NotificationChannelKind channel = NotificationChannelKind.timer,
  });

  Future<void> cancel(int id);

  /// Mở màn hình cấp quyền báo thức chính xác trong Cài đặt hệ thống.
  Future<void> openExactAlarmSettings();
}

class LocalTimerNotificationService implements TimerNotificationService {
  LocalTimerNotificationService([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const String channelId = 'cooking_timer';
  static const String channelName = 'Hẹn giờ nấu ăn';
  static const String pantryChannelId = 'pantry_expiry';
  static const String pantryChannelName = 'Nhắc hạn dùng thực phẩm';
  static const String dailyChannelId = 'daily_reminder';
  static const String dailyChannelName = 'Nhắc nấu ăn hằng ngày';

  final FlutterLocalNotificationsPlugin _plugin;
  bool _ready = false;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Future<void> init() async {
    try {
      tzdata.initializeTimeZones();
      try {
        final info = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(info.identifier));
      } on Object catch (e) {
        // Không biết múi giờ: dùng UTC; mốc tuyệt đối (epoch) vẫn đúng.
        debugPrint('Không đọc được múi giờ, dùng UTC: $e');
        tz.setLocalLocation(tz.UTC);
      }
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
      );
      await _android?.createNotificationChannel(
        const AndroidNotificationChannel(
          channelId,
          channelName,
          description: 'Báo khi hết giờ hẹn trong lúc nấu',
          importance: Importance.max,
          // Phát theo âm lượng báo thức: vẫn kêu khi máy để chế độ thông báo nhỏ.
          audioAttributesUsage: AudioAttributesUsage.alarm,
        ),
      );
      await _android?.createNotificationChannel(
        const AndroidNotificationChannel(
          pantryChannelId,
          pantryChannelName,
          description: 'Nhắc các món trong tủ lạnh sắp hết hạn',
          // Thông báo thường: không dùng kênh báo thức.
          importance: Importance.defaultImportance,
        ),
      );
      await _android?.createNotificationChannel(
        const AndroidNotificationChannel(
          dailyChannelId,
          dailyChannelName,
          description: 'Nhắc vào bếp mỗi ngày vào giờ bạn chọn',
          importance: Importance.defaultImportance,
        ),
      );
      _ready = true;
    } on Object catch (e) {
      debugPrint('Không khởi tạo được thông báo: $e');
    }
  }

  @override
  Future<bool> requestPermission() async {
    if (!_ready) return false;
    try {
      return await _android?.requestNotificationsPermission() ?? true;
    } on Object catch (e) {
      debugPrint('Xin quyền thông báo lỗi: $e');
      return false;
    }
  }

  @override
  Future<ScheduleOutcome> schedule({
    required int id,
    required String title,
    required String body,
    required int atMs,
    NotificationChannelKind channel = NotificationChannelKind.timer,
  }) async {
    if (!_ready) return ScheduleOutcome.failed;
    final when = tz.TZDateTime.fromMillisecondsSinceEpoch(tz.local, atMs);
    if (channel == NotificationChannelKind.pantryExpiry) {
      return _schedulePantry(id, title, body, when);
    }
    if (channel == NotificationChannelKind.dailyReminder) {
      return _scheduleDaily(id, title, body, when);
    }
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: 'Báo khi hết giờ hẹn trong lúc nấu',
        importance: Importance.max,
        priority: Priority.high,
        category: AndroidNotificationCategory.alarm,
        playSound: true,
        audioAttributesUsage: AudioAttributesUsage.alarm,
      ),
    );
    Future<void> doSchedule(AndroidScheduleMode mode) => _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: when,
      notificationDetails: details,
      androidScheduleMode: mode,
    );
    try {
      final canExact = await _android?.canScheduleExactNotifications() ?? false;
      if (canExact) {
        try {
          await doSchedule(AndroidScheduleMode.exactAllowWhileIdle);
          return ScheduleOutcome.exact;
        } on Object catch (e) {
          debugPrint('Đặt thông báo chính xác lỗi, chuyển sang gần đúng: $e');
        }
      }
      await doSchedule(AndroidScheduleMode.inexactAllowWhileIdle);
      return ScheduleOutcome.inexact;
    } on Object catch (e) {
      debugPrint('Không đặt được thông báo hẹn giờ: $e');
      return ScheduleOutcome.failed;
    }
  }

  /// Nhắc hạn dùng: không cần báo thức chính xác nên luôn dùng chế độ gần đúng.
  Future<ScheduleOutcome> _schedulePantry(
    int id,
    String title,
    String body,
    tz.TZDateTime when,
  ) async {
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: when,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            pantryChannelId,
            pantryChannelName,
            channelDescription: 'Nhắc các món trong tủ lạnh sắp hết hạn',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
      return ScheduleOutcome.inexact;
    } on Object catch (e) {
      debugPrint('Không đặt được nhắc hạn dùng: $e');
      return ScheduleOutcome.failed;
    }
  }

  /// Nhắc hằng ngày: lặp lại mỗi ngày vào đúng giờ:phút của [when]; thông báo
  /// thường nên không cần báo thức chính xác.
  Future<ScheduleOutcome> _scheduleDaily(
    int id,
    String title,
    String body,
    tz.TZDateTime when,
  ) async {
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: when,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            dailyChannelId,
            dailyChannelName,
            channelDescription: 'Nhắc vào bếp mỗi ngày vào giờ bạn chọn',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
      return ScheduleOutcome.inexact;
    } on Object catch (e) {
      debugPrint('Không đặt được nhắc nấu ăn hằng ngày: $e');
      return ScheduleOutcome.failed;
    }
  }

  @override
  Future<void> cancel(int id) async {
    if (!_ready) return;
    try {
      await _plugin.cancel(id: id);
    } on Object catch (e) {
      debugPrint('Huỷ thông báo lỗi: $e');
    }
  }

  @override
  Future<void> openExactAlarmSettings() async {
    try {
      await _android?.requestExactAlarmsPermission();
    } on Object catch (e) {
      debugPrint('Mở cài đặt báo thức lỗi: $e');
    }
  }
}
