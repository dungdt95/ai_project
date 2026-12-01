import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/database/database_helper.dart';
import 'package:quanlynhatro/models/room.dart';
import 'package:quanlynhatro/models/tenant.dart';
import 'package:quanlynhatro/repositories/room_repository.dart';
import 'package:quanlynhatro/repositories/settings_repository.dart';
import 'package:quanlynhatro/repositories/tenant_repository.dart';
import 'package:quanlynhatro/services/notification_service.dart';
import 'package:quanlynhatro/utils/reminder_calc.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/test_db.dart';

class FakeScheduler implements ReminderScheduler {
  bool supported = true;
  bool grant = true;
  final List<PlannedReminder> scheduled = [];
  int cancelAllCalls = 0;
  int initCalls = 0;
  int permissionRequests = 0;

  @override
  bool get isSupported => supported;
  @override
  Future<void> init() async => initCalls++;
  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return grant;
  }

  @override
  Future<bool> hasPermission() async => grant;
  @override
  Future<void> cancelAll() async {
    cancelAllCalls++;
    scheduled.clear();
  }

  @override
  Future<void> schedule(PlannedReminder r) async => scheduled.add(r);
}

void main() {
  late Database db;
  late SettingsRepository settings;
  late FakeScheduler fake;
  late ReminderService service;
  final now = DateTime(2026, 12, 1, 8);

  setUpAll(initFfi);

  setUp(() async {
    db = await DatabaseHelper.openWithFactory(
        databaseFactory, inMemoryDatabasePath);
    DatabaseHelper.instance.setDatabaseForTest(db);
    await db.insert('locations', {'name': 'Loc 1'});
    settings = SettingsRepository();
    fake = FakeScheduler();
    service = ReminderService(
        settings: settings, scheduler: fake, now: () => now);
  });

  tearDown(() async {
    DatabaseHelper.instance.setDatabaseForTest(null);
    await db.close();
  });

  Future<void> addTenant(String roomNo, String name, DateTime? end) async {
    final roomId = await RoomRepository().insert(
        Room(locationId: 1, roomNumber: roomNo, baseRent: 3000000));
    await TenantRepository().insert(
        Tenant(roomId: roomId, fullName: name, contractEnd: end));
  }

  test('mặc định TẮT: reschedule(skipIfDisabled) không đụng plugin', () async {
    expect((await ReminderSettings.load(settings)).enabled, isFalse);
    await service.reschedule(skipIfDisabled: true);
    expect(fake.initCalls, 0);
    expect(fake.cancelAllCalls, 0);
    expect(fake.scheduled, isEmpty);
  });

  test('bật: xin quyền, lưu cài đặt, lên lịch cả 3 loại', () async {
    await addTenant('201', 'An', DateTime(2026, 12, 31));
    await addTenant('202', 'Bình', null); // không có hạn HĐ -> bỏ qua
    await settings.set(
        ReminderSettings.keyLastBackupAt, DateTime(2026, 11, 20).toIso8601String());

    expect(await service.setEnabled(true), isTrue);
    expect(fake.permissionRequests, 1);
    expect((await ReminderSettings.load(settings)).enabled, isTrue);

    final ids = fake.scheduled.map((e) => e.id).toList();
    // chốt số: 3 kỳ; HĐ: 2 mốc của khách 201; backup: 2 lần
    expect(ids.where((i) => i >= 1 && i <= 3).length, 3);
    expect(ids.where((i) => i >= kReminderIdContractBase).length, 2);
    expect(ids.where((i) => i == 10 || i == 11).length, 2);
    final contract =
        fake.scheduled.firstWhere((e) => e.id >= kReminderIdContractBase);
    expect(contract.body, contains('Phòng 201 - An'));
  });

  test('bị từ chối quyền thông báo -> giữ TẮT, không đặt lịch', () async {
    fake.grant = false;
    expect(await service.setEnabled(true), isFalse);
    expect((await ReminderSettings.load(settings)).enabled, isFalse);
    expect(fake.scheduled, isEmpty);
  });

  test('tắt công tắc tổng -> hủy toàn bộ lịch đã đặt', () async {
    await addTenant('201', 'An', DateTime(2026, 12, 31));
    await service.setEnabled(true);
    expect(fake.scheduled, isNotEmpty);
    await service.setEnabled(false);
    expect(fake.scheduled, isEmpty);
    expect(fake.cancelAllCalls, greaterThanOrEqualTo(2));
    expect((await ReminderSettings.load(settings)).enabled, isFalse);
  });

  test('từng loại có công tắc riêng', () async {
    await addTenant('201', 'An', DateTime(2026, 12, 31));
    await service.setEnabled(true);
    await settings.set(ReminderSettings.keyContractOn, '0');
    await settings.set(ReminderSettings.keyBackupOn, '0');
    await service.reschedule();
    expect(fake.scheduled.every((e) => e.id <= 3), isTrue);
    expect(fake.scheduled.length, 3);

    await settings.set(ReminderSettings.keyMeterOn, '0');
    await settings.set(ReminderSettings.keyContractOn, '1');
    await service.reschedule();
    expect(fake.scheduled.every((e) => e.id >= kReminderIdContractBase), isTrue);
  });

  test('lên lịch lại khi dữ liệu đổi: khách đổi hạn HĐ -> lịch mới thay lịch cũ',
      () async {
    await addTenant('201', 'An', DateTime(2026, 12, 31));
    await service.setEnabled(true);
    final before = fake.scheduled
        .where((e) => e.id >= kReminderIdContractBase)
        .map((e) => e.when)
        .toList();
    expect(before.first, DateTime(2026, 12, 16, 9));

    final t = (await TenantRepository().getAll(currentOnly: true)).single;
    await TenantRepository()
        .update(t.copyWith(contractEnd: DateTime(2027, 6, 30)));
    await service.reschedule();
    final after = fake.scheduled
        .where((e) => e.id >= kReminderIdContractBase)
        .map((e) => e.when)
        .toList();
    expect(after.first, DateTime(2027, 6, 15, 9));
  });

  test('chưa từng backup: dùng mốc bật nhắc; quá 30 ngày kể từ đó mới nhắc',
      () async {
    await service.setEnabled(true);
    // since = now (1/12) -> hạn 31/12 9:00
    final backup = fake.scheduled.where((e) => e.id == 10).single;
    expect(backup.when, DateTime(2026, 12, 31, 9));
  });

  test('nền tảng không hỗ trợ (Windows) -> không làm gì, không bật được', () async {
    fake.supported = false;
    expect(await service.setEnabled(true), isFalse);
    await service.reschedule();
    expect(fake.initCalls, 0);
    expect(fake.scheduled, isEmpty);
    expect((await ReminderSettings.load(settings)).enabled, isFalse);
  });

  test('recordBackup lưu last_backup_at', () async {
    await ReminderService.recordBackup(settings, DateTime(2026, 12, 1, 7));
    expect(await settings.get('last_backup_at'),
        DateTime(2026, 12, 1, 7).toIso8601String());
  });
}
