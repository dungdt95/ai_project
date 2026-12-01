import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_10y.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../repositories/room_repository.dart';
import '../repositories/settings_repository.dart';
import '../repositories/tenant_repository.dart';
import '../utils/reminder_calc.dart';

/// Lớp bọc plugin thông báo để logic lên lịch test được mà không gọi plugin thật.
abstract class ReminderScheduler {
  /// Nền tảng này có đặt lịch hẹn được không (chỉ Android).
  bool get isSupported;

  Future<void> init();

  /// Xin quyền hiện thông báo (Android 13+). true = đã được cấp.
  Future<bool> requestPermission();

  Future<bool> hasPermission();

  Future<void> cancelAll();

  Future<void> schedule(PlannedReminder r);
}

/// Cài đặt nhắc lịch (khóa trong bảng `settings`).
class ReminderSettings {
  static const String keyEnabled = 'rem_enabled';
  static const String keyMeterOn = 'rem_meter_on';
  static const String keyMeterDay = 'rem_meter_day';
  static const String keyMeterHour = 'rem_meter_hour';
  static const String keyMeterMinute = 'rem_meter_minute';
  static const String keyContractOn = 'rem_contract_on';
  static const String keyBackupOn = 'rem_backup_on';
  static const String keySince = 'rem_since'; // lúc bật nhắc lần đầu
  static const String keyLastBackupAt = 'last_backup_at';

  static const int defaultMeterDay = 25;
  static const int defaultMeterHour = 9;
  static const int defaultMeterMinute = 0;

  final bool enabled;
  final bool meterOn;
  final int meterDay; // 1..28
  final int meterHour;
  final int meterMinute;
  final bool contractOn;
  final bool backupOn;

  const ReminderSettings({
    this.enabled = false,
    this.meterOn = true,
    this.meterDay = defaultMeterDay,
    this.meterHour = defaultMeterHour,
    this.meterMinute = defaultMeterMinute,
    this.contractOn = true,
    this.backupOn = true,
  });

  static Future<ReminderSettings> load(SettingsRepository s) async {
    Future<bool> flag(String k, bool def) async {
      final v = await s.get(k);
      return v == null ? def : v == '1';
    }

    return ReminderSettings(
      enabled: await flag(keyEnabled, false),
      meterOn: await flag(keyMeterOn, true),
      meterDay: (await s.getInt(keyMeterDay, fallback: defaultMeterDay))
          .clamp(1, 28),
      meterHour: (await s.getInt(keyMeterHour, fallback: defaultMeterHour))
          .clamp(0, 23),
      meterMinute:
          (await s.getInt(keyMeterMinute, fallback: defaultMeterMinute))
              .clamp(0, 59),
      contractOn: await flag(keyContractOn, true),
      backupOn: await flag(keyBackupOn, true),
    );
  }
}

/// Lên lịch nhắc dựa trên cài đặt + dữ liệu hiện tại.
class ReminderService {
  final SettingsRepository _settings;
  final ReminderScheduler _scheduler;
  final DateTime Function() _now;
  final TenantRepository _tenants;
  final RoomRepository _rooms;

  ReminderService({
    SettingsRepository? settings,
    required ReminderScheduler scheduler,
    DateTime Function()? now,
    TenantRepository? tenants,
    RoomRepository? rooms,
  })  : _settings = settings ?? SettingsRepository(),
        _scheduler = scheduler,
        _now = now ?? DateTime.now,
        _tenants = tenants ?? TenantRepository(),
        _rooms = rooms ?? RoomRepository();

  bool get isSupported => _scheduler.isSupported;

  /// Danh sách nhắc cần đặt theo cài đặt + dữ liệu hiện tại (không đụng plugin).
  Future<List<PlannedReminder>> buildPlan(ReminderSettings cfg) async {
    if (!cfg.enabled) return const [];
    final now = _now();
    final out = <PlannedReminder>[];
    if (cfg.meterOn) {
      out.addAll(meterReminders(now,
          day: cfg.meterDay, hour: cfg.meterHour, minute: cfg.meterMinute));
    }
    if (cfg.contractOn) {
      final tenants = await _tenants.getAll(currentOnly: true);
      final rooms = {for (final r in await _rooms.getAll()) r.id!: r};
      final infos = <ContractInfo>[];
      for (final t in tenants) {
        final end = t.contractEnd;
        final room = rooms[t.roomId];
        if (end == null || t.id == null || room == null) continue;
        infos.add(ContractInfo(
            tenantId: t.id!,
            roomNumber: room.roomNumber,
            tenantName: t.fullName,
            contractEnd: end));
      }
      out.addAll(contractReminders(infos, now));
    }
    if (cfg.backupOn) {
      final last = DateTime.tryParse(
              await _settings.get(ReminderSettings.keyLastBackupAt) ?? '') ??
          DateTime.tryParse(
              await _settings.get(ReminderSettings.keySince) ?? '');
      out.addAll(backupReminders(last, now));
    }
    return out;
  }

  /// Hủy hết lịch cũ rồi đặt lại theo cài đặt hiện tại. Công tắc tổng tắt ->
  /// chỉ hủy ([skipIfDisabled] = true: không đụng plugin khi đang tắt, dùng
  /// cho lần tự đặt lại lúc mở app). Không ném lỗi ra ngoài (nhắc lịch không
  /// được làm hỏng app).
  Future<void> reschedule({bool skipIfDisabled = false}) async {
    if (!_scheduler.isSupported) return;
    try {
      final cfg = await ReminderSettings.load(_settings);
      if (!cfg.enabled && skipIfDisabled) return;
      await _scheduler.init();
      await _scheduler.cancelAll();
      if (!cfg.enabled) return;
      if (!await _scheduler.hasPermission()) return;
      for (final r in await buildPlan(cfg)) {
        await _scheduler.schedule(r);
      }
    } catch (e) {
      debugPrint('Nhắc lịch: không đặt được lịch ($e)');
    }
  }

  /// Bật/tắt công tắc tổng. Bật: xin quyền thông báo; bị từ chối -> trả false
  /// và giữ TẮT. Tắt: hủy toàn bộ lịch đã đặt.
  Future<bool> setEnabled(bool on) async {
    if (!_scheduler.isSupported) return false;
    if (on) {
      await _scheduler.init();
      final ok = await _scheduler.requestPermission();
      if (!ok) {
        await _settings.set(ReminderSettings.keyEnabled, '0');
        return false;
      }
      if (await _settings.get(ReminderSettings.keySince) == null) {
        await _settings.set(
            ReminderSettings.keySince, _now().toIso8601String());
      }
    }
    await _settings.set(ReminderSettings.keyEnabled, on ? '1' : '0');
    await reschedule();
    return true;
  }

  /// Ghi nhận vừa sao lưu thành công.
  static Future<void> recordBackup(SettingsRepository s, DateTime at) =>
      s.set(ReminderSettings.keyLastBackupAt, at.toIso8601String());
}

/// Bản dùng plugin thật. Chỉ Android: các nền tảng khác không đụng plugin.
class LocalNotificationScheduler implements ReminderScheduler {
  static const String _channelId = 'qlnt_reminders';
  static const String _channelName = 'Nhắc lịch';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _inited = false;

  @override
  bool get isSupported => !kIsWeb && Platform.isAndroid;

  @override
  Future<void> init() async {
    if (_inited || !isSupported) return;
    // Cố định múi giờ Việt Nam (không DST): tránh thêm gói flutter_timezone.
    // Thời điểm nhắc tính theo giờ máy rồi đổi sang tuyệt đối nên vẫn đúng giờ
    // trên máy đặt múi giờ khác.
    tzdata.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    _inited = true;
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  @override
  Future<bool> requestPermission() async {
    if (!isSupported) return false;
    // Android < 13: không cần xin (null/true).
    final granted = await _android?.requestNotificationsPermission();
    return granted ?? true;
  }

  @override
  Future<bool> hasPermission() async {
    if (!isSupported) return false;
    return await _android?.areNotificationsEnabled() ?? true;
  }

  @override
  Future<void> cancelAll() async {
    if (!isSupported) return;
    await _plugin.cancelAllPendingNotifications();
  }

  @override
  Future<void> schedule(PlannedReminder r) async {
    if (!isSupported) return;
    final vn = tz.getLocation('Asia/Ho_Chi_Minh');
    await _plugin.zonedSchedule(
      id: r.id,
      title: r.title,
      body: r.body,
      scheduledDate: tz.TZDateTime.from(r.when, vn),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription:
              'Nhắc chốt số điện nước, hợp đồng sắp hết hạn, sao lưu',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
      ),
      // Lịch không chính xác tuyệt đối: không cần quyền SCHEDULE_EXACT_ALARM.
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }
}
