import 'package:cooking_app/core/database/app_database.dart';
import 'package:cooking_app/core/services/timer_notification_service.dart';
import 'package:cooking_app/core/utils/grocery_category.dart';
import 'package:cooking_app/core/utils/pantry_logic.dart';
import 'package:cooking_app/data/pantry_repository.dart';
import 'package:cooking_app/data/pantry_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';

void main() {
  sqfliteFfiInit();
  late AppDatabase db;
  late FakeNotifications notif;
  late FakeClock clock;
  late SharedPreferences prefs;
  late PantryService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    notif = FakeNotifications();
    clock = FakeClock(DateTime(2026, 12, 3, 9));
    service = PantryService(
      repo: PantryRepository(db),
      notifications: notif,
      prefs: prefs,
      clock: clock,
    );
  });

  tearDown(() => db.close());

  int inDays(int d) => expiryMsFromDays(d, clock.now());

  test(
    'thêm món có hạn: đặt nhắc 08:00 ngày trước hạn, kênh hạn dùng, id 2001+',
    () async {
      final item = await service.add(name: 'Cá lóc', expiresAtMs: inDays(3));
      expect(item, isNotNull);
      expect(item!.category, GroceryCategory.thitCa);
      expect(item.notificationId, 2001);
      expect(notif.scheduled.keys, [2001]);
      final n = notif.scheduled[2001]!;
      expect(n.channel, NotificationChannelKind.pantryExpiry);
      expect(n.atMs, DateTime(2026, 12, 5, 8).millisecondsSinceEpoch);
      expect(n.title, contains('Cá lóc'));
      // Lưu vào DB.
      final stored = (await service.list()).single;
      expect(stored.notificationId, 2001);
    },
  );

  test('id mỗi món khác nhau và đều ≥ 2001', () async {
    final a = await service.add(name: 'Trứng', expiresAtMs: inDays(5));
    final b = await service.add(name: 'Rau muống', expiresAtMs: inDays(5));
    expect({a!.notificationId, b!.notificationId}, {2001, 2002});
    expect(notif.scheduled.keys.every((id) => id >= 2001), isTrue);
  });

  test('mốc nhắc đã qua (hạn ngày mai, đã 09:00) -> không đặt', () async {
    final item = await service.add(name: 'Sữa', expiresAtMs: inDays(1));
    expect(item!.notificationId, isNull);
    expect(notif.scheduled, isEmpty);
  });

  test('không rõ hạn / tên rỗng', () async {
    final noExpiry = await service.add(name: 'Gạo');
    expect(noExpiry!.notificationId, isNull);
    expect(notif.scheduled, isEmpty);
    expect(await service.add(name: '   '), isNull);
    expect(await service.list(), hasLength(1));
  });

  test('sửa hạn: huỷ nhắc cũ, đặt nhắc mới cùng id', () async {
    final item = (await service.add(name: 'Trứng', expiresAtMs: inDays(4)))!;
    notif.cancelled.clear();
    final edited = await service.update(item.copyWith(expiresAtMs: inDays(6)));
    expect(notif.cancelled, [2001]);
    expect(
      notif.scheduled[2001]!.atMs,
      DateTime(2026, 12, 8, 8).millisecondsSinceEpoch,
    );
    expect(edited.notificationId, 2001);
  });

  test('sửa thành không hạn -> huỷ nhắc, xoá notification_id', () async {
    final item = (await service.add(name: 'Trứng', expiresAtMs: inDays(4)))!;
    final edited = await service.update(item.copyWith(expiresAtMs: null));
    expect(notif.scheduled, isEmpty);
    expect(edited.notificationId, isNull);
    expect((await service.list()).single.notificationId, isNull);
  });

  test('sửa tên cập nhật name_key', () async {
    final item = (await service.add(name: 'Trứng'))!;
    await service.update(item.copyWith(name: 'Đậu Hũ'));
    expect((await service.list()).single.nameKey, 'dau hu');
  });

  test('xoá / đã dùng hết huỷ nhắc', () async {
    final item = (await service.add(name: 'Trứng', expiresAtMs: inDays(4)))!;
    await service.remove(item.id);
    expect(notif.scheduled, isEmpty);
    expect(await service.list(), isEmpty);
    // Xoá id không tồn tại không lỗi.
    await service.remove('khong-co');
  });

  test('tắt công tắc huỷ toàn bộ nhắc; bật lại đặt lại', () async {
    await service.add(name: 'Trứng', expiresAtMs: inDays(4));
    await service.add(name: 'Rau', expiresAtMs: inDays(5));
    expect(notif.scheduled, hasLength(2));

    await service.setRemindersEnabled(false);
    expect(service.remindersEnabled, isFalse);
    expect(notif.scheduled, isEmpty);
    expect(
      (await service.list()).every((i) => i.notificationId == null),
      isTrue,
    );

    // Thêm khi đang tắt: không đặt nhắc.
    await service.add(name: 'Thịt', expiresAtMs: inDays(5));
    expect(notif.scheduled, isEmpty);

    await service.setRemindersEnabled(true);
    expect(notif.scheduled, hasLength(3));
    expect(
      notif.scheduled.values.every(
        (n) => n.channel == NotificationChannelKind.pantryExpiry,
      ),
      isTrue,
    );
  });

  test('mặc định công tắc bật', () {
    expect(service.remindersEnabled, isTrue);
  });

  test('addNames: bỏ trùng name_key, hạn mặc định theo nhóm', () async {
    await service.add(name: 'Trứng');
    final r = await service.addNames([
      'trứng', // trùng với món có sẵn (không dấu/hoa thường)
      'Cà chua',
      'Cà Chua', // trùng trong chính danh sách
      'Gạo',
      '  ',
    ]);
    expect(r.added, 2);
    expect(r.skipped, 2);
    final items = {for (final i in await service.list()) i.name: i};
    expect(items.keys, containsAll(['Trứng', 'Cà chua', 'Gạo']));
    expect(items['Cà chua']!.expiresAtMs, expiryMsFromDays(4, clock.now()));
    expect(items['Gạo']!.expiresAtMs, isNull);
  });

  test('thông báo lỗi khi đặt -> không lưu notification_id', () async {
    notif.outcome = ScheduleOutcome.failed;
    final item = await service.add(name: 'Trứng', expiresAtMs: inDays(4));
    expect(item!.notificationId, isNull);
  });
}
