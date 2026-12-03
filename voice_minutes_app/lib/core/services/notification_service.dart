import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../models/action_item.dart';

/// Dịch vụ đặt & hủy thông báo nhắc việc cục bộ cho Action Items.
class NotificationService {
  NotificationService({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;
  bool _tzInitialized = false;

  static const String _channelId = 'voice_minutes_action_reminders';
  static const String _channelName = 'Nhắc việc cuộc họp';
  static const String _channelDesc =
      'Thông báo nhắc thời hạn đầu việc (Action Items) từ biên bản cuộc họp.';

  /// Tạo ID số nguyên dương 31-bit ổn định từ `actionItemId` (không dùng hashCode ngẫu nhiên).
  static int notificationIdFor(String actionItemId) {
    var hash = 0x811c9dc5;
    for (final codeUnit in actionItemId.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash == 0 ? 1 : hash;
  }

  void _ensureTimeZoneInit() {
    if (_tzInitialized) return;
    tzdata.initializeTimeZones();
    _tzInitialized = true;
  }

  Future<void> init() async {
    if (_initialized) return;
    try {
      _ensureTimeZoneInit();

      const androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      const linuxSettings = LinuxInitializationSettings(
        defaultActionName: 'Mở ứng dụng',
      );
      const windowsSettings = WindowsInitializationSettings(
        appName: 'AI Voice Minutes',
        appUserModelId: 'com.voiceminutes.voice_minutes_app',
        guid: 'a8d4e9b2-6f3c-4d21-9c8a-2f0f5c31e801',
      );

      await _plugin.initialize(
        settings: const InitializationSettings(
          android: androidSettings,
          iOS: darwinSettings,
          macOS: darwinSettings,
          linux: linuxSettings,
          windows: windowsSettings,
        ),
      );
      _initialized = true;
    } catch (e) {
      debugPrint('Khởi tạo NotificationService bỏ qua trên môi trường này: $e');
    }
  }

  Future<bool> requestPermissions() async {
    try {
      await init();
      if (kIsWeb) return false;
      if (defaultTargetPlatform == TargetPlatform.android) {
        final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        final granted = await androidPlugin?.requestNotificationsPermission();
        return granted ?? true;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final iosPlugin = _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        final granted = await iosPlugin?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return granted ?? true;
      }
      return true;
    } catch (e) {
      debugPrint('Lỗi xin quyền thông báo: $e');
      return false;
    }
  }

  /// Đặt lịch nhắc việc cho 1 `ActionItem` tại thời điểm `scheduledAt`.
  Future<void> scheduleActionItemReminder({
    required ActionItem item,
    required String meetingTitle,
    required DateTime scheduledAt,
  }) async {
    if (!scheduledAt.isAfter(DateTime.now())) {
      throw ArgumentError('Thời gian nhắc phải ở tương lai.');
    }

    await init();
    await requestPermissions();

    final id = notificationIdFor(item.id);
    final tzDate = tz.TZDateTime.from(scheduledAt, tz.local);

    try {
      await _plugin.zonedSchedule(
        id: id,
        title: 'Nhắc việc: ${item.assignee}',
        body: '${item.task} • $meetingTitle',
        scheduledDate: tzDate,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: _channelDesc,
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(),
          macOS: DarwinNotificationDetails(),
          windows: WindowsNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: item.meetingId,
      );
    } catch (e) {
      debugPrint('Không đặt được thông báo hệ điều hành (vẫn lưu lịch DB): $e');
    }
  }

  Future<void> cancelActionItemReminder(String actionItemId) async {
    try {
      await init();
      await _plugin.cancel(id: notificationIdFor(actionItemId));
    } catch (e) {
      debugPrint('Lỗi hủy thông báo: $e');
    }
  }
}
