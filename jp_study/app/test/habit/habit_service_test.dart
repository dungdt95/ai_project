import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/core/clock.dart';
import 'package:jpstudy/data/habit/habit_service.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';
import 'package:jpstudy/data/settings/settings_repository.dart';

import '../support/pack_fixtures.dart';

void main() {
  late ProgressDatabase db;
  late FixedClock clock;
  const goal = 15;

  // Ngày 1..30/11/2026, giờ 12:00 UTC (offset 0 nên trùng ngày địa phương).
  DateTime at(int day, [int hour = 12]) => DateTime.utc(2026, 11, day, hour);

  HabitService svc({Duration? offset = Duration.zero}) => HabitService(progress: db, clock: clock, utcOffset: offset);

  Future<void> logs(int day, int n, {bool cram = false, int hour = 12}) async {
    for (var i = 0; i < n; i++) {
      await db
          .into(db.reviewLogs)
          .insert(
            ReviewLogsCompanion.insert(
              itemUid: 'u$i',
              rating: 3,
              reviewedAt: at(day, hour).millisecondsSinceEpoch + i,
              isCram: Value(cram),
            ),
          );
    }
  }

  Future<void> setFreezes(int n) => db.setSetting(SettingKeys.streakFreezesCount, '$n');
  Future<List<String>> freezeDays() async => [
    for (final r in await (db.select(db.streakFreezeDays)..orderBy([(t) => OrderingTerm.asc(t.day)])).get()) r.day,
  ];

  setUp(() async {
    db = ProgressDatabase(NativeDatabase.memory());
    clock = FixedClock(at(13));
    await db.setSetting(SettingKeys.dailyCardGoal, '$goal');
  });
  tearDown(() => db.close());

  test('mặc định: mục tiêu 30, 0 băng, snapshot rỗng', () async {
    await db.deleteSetting(SettingKeys.dailyCardGoal);
    final s = await svc().snapshot();
    expect((s.goal, s.todayCount, s.currentStreak, s.freezes), (30, 0, 0, 0));
    expect(s.goalReached, isFalse);
  });

  test('mục tiêu lạ trong DB (không phải 15/30/60) → về 30', () async {
    await db.setSetting(SettingKeys.dailyCardGoal, '7');
    expect(await svc().goal(), 30);
  });

  test('số lượt hôm nay tính từ review_logs, gồm cả cram', () async {
    await logs(13, 5);
    await logs(13, 3, cram: true);
    await logs(12, 9);
    expect(await svc().todayActivity(), 8);
    final s = await svc().snapshot();
    expect((s.todayCount, s.progress), (8, 8 / 15));
  });

  test('chuỗi: mỗi ngày đạt mục tiêu liên tiếp; ngày chưa đạt thì đứt', () async {
    await logs(10, 15);
    await logs(11, 15);
    await logs(12, 14); // chưa đạt
    final s = await svc().snapshot();
    expect(s.currentStreak, 0, reason: 'hôm qua (12) không đạt, hôm nay chưa đạt');
    expect(s.longestStreak, 2);
  });

  test('hôm nay chưa đạt nhưng hôm qua đạt → chuỗi vẫn còn', () async {
    await logs(11, 15);
    await logs(12, 15);
    expect((await svc().snapshot()).currentStreak, 2);
  });

  group('reconcile — dùng băng', () {
    test('lỡ 1 ngày, có băng → dùng 1 băng, chuỗi liền mạch', () async {
      await logs(10, 15);
      await logs(11, 15);
      // 12 bị lỡ, hôm nay = 13.
      await setFreezes(1);
      await svc().reconcile();
      expect(await freezeDays(), ['2026-11-12']);
      final s = await svc().snapshot();
      expect((s.freezes, s.currentStreak), (0, 3));
    });

    test('lỡ 1 ngày, không băng → không ghi gì, chuỗi đứt', () async {
      await logs(10, 15);
      await logs(11, 15);
      await svc().reconcile();
      expect(await freezeDays(), isEmpty);
      final s = await svc().snapshot();
      expect((s.freezes, s.currentStreak), (0, 0));
    });

    test('lỡ 2 ngày, chỉ 1 băng → không tiêu băng (chuỗi đứt dù sao), băng được giữ', () async {
      clock.value = at(14);
      await logs(10, 15);
      await logs(11, 15);
      // 12, 13 bị lỡ.
      await setFreezes(1);
      await svc().reconcile();
      expect(await freezeDays(), isEmpty);
      final s = await svc().snapshot();
      expect((s.freezes, s.currentStreak), (1, 0));
    });

    test('nâng mục tiêu 15 → 60 hôm nay không làm đứt chuỗi các ngày đã đạt 15', () async {
      await logs(10, 15);
      await logs(11, 15);
      await logs(12, 15);
      await svc().setGoal(60);
      await svc().reconcile();
      final s = await svc().snapshot();
      expect((s.goal, s.currentStreak, s.freezes), (60, 3, 0));
      expect(await freezeDays(), isEmpty);
      expect(await db.getSetting(SettingKeys.dailyCardGoal), '60');
    });

    test('từ ngày đổi mục tiêu trở đi mới áp mục tiêu mới', () async {
      clock.value = at(11);
      await logs(10, 15);
      await svc().setGoal(60);
      await logs(11, 15); // 11: chỉ 15/60 → chưa đạt
      clock.value = at(13);
      await logs(12, 60);
      await logs(13, 60);
      expect((await svc().snapshot()).currentStreak, 2);
    });

    test('lỡ 2 ngày, 2 băng → cả hai được dùng', () async {
      clock.value = at(14);
      await logs(10, 15);
      await logs(11, 15);
      await setFreezes(2);
      await svc().reconcile();
      expect(await freezeDays(), ['2026-11-12', '2026-11-13']);
      expect((await svc().snapshot()).currentStreak, 4);
    });

    test('chạy reconcile 2 lần không trừ thêm băng', () async {
      await logs(10, 15);
      await logs(11, 15);
      await setFreezes(2);
      await svc().reconcile();
      await svc().reconcile();
      await svc().reconcile();
      expect(await freezeDays(), ['2026-11-12']);
      expect(await svc().freezes(), 1);
    });

    test('chưa từng có chuỗi thì không đốt băng', () async {
      await setFreezes(3);
      await svc().reconcile();
      expect(await freezeDays(), isEmpty);
      expect(await svc().freezes(), 3);
    });

    test('ngày đã băng không bị băng lần nữa khi lỡ tiếp ngày sau', () async {
      await logs(10, 15);
      await logs(11, 15);
      await setFreezes(3);
      await svc().reconcile(); // băng 12
      clock.value = at(14); // 13 cũng lỡ
      await svc().reconcile();
      expect(await freezeDays(), ['2026-11-12', '2026-11-13']);
      expect(await svc().freezes(), 1);
    });
  });

  group('reconcile — tặng băng', () {
    Future<void> streakEndingToday(int length) async {
      // Hôm nay = 13; đạt `length` ngày liên tiếp tính cả hôm nay.
      for (var i = 0; i < length; i++) {
        await logs(13 - i, 15);
      }
    }

    test('chuỗi 6 ngày → chưa tặng', () async {
      await streakEndingToday(6);
      await svc().reconcile();
      expect(await svc().freezes(), 0);
    });

    test('chuỗi 7 ngày (hôm nay đạt) → +1 băng; chạy lại không tặng thêm', () async {
      await streakEndingToday(7);
      await svc().reconcile();
      await svc().reconcile();
      expect(await svc().freezes(), 1);
      expect(await db.getSetting(SettingKeys.lastFreezeAwardDay), '2026-11-13');
    });

    test('hôm nay chưa đạt thì chưa tặng dù hôm qua là ngày thứ 7', () async {
      for (var i = 1; i <= 7; i++) {
        await logs(13 - i, 15);
      }
      await svc().reconcile();
      expect(await svc().freezes(), 0);
    });

    test('mốc 14 tặng thêm 1 (cộng dồn qua 2 ngày khác nhau)', () async {
      clock.value = at(13);
      await streakEndingToday(7);
      await svc().reconcile();
      expect(await svc().freezes(), 1);
      clock.value = at(20);
      for (var day = 14; day <= 20; day++) {
        await logs(day, 15);
      }
      await svc().reconcile();
      expect(await svc().freezes(), 2);
      expect(await db.getSetting(SettingKeys.lastFreezeAwardDay), '2026-11-20');
    });

    test('trần 3 băng: đã đủ thì không tặng nữa', () async {
      await setFreezes(3);
      await streakEndingToday(7);
      await svc().reconcile();
      expect(await svc().freezes(), 3);
    });
  });

  group('múi giờ', () {
    test('cùng một lượt ôn thuộc ngày khác nhau theo offset; hôm nay cũng tính theo offset', () async {
      // 16:00 UTC ngày 10 = 23:00 ngày 10 ở +7; đồng hồ 18:00 UTC ngày 10 = 01:00 ngày 11 ở +7.
      await db
          .into(db.reviewLogs)
          .insert(ReviewLogsCompanion.insert(itemUid: 'x', rating: 3, reviewedAt: at(10, 16).millisecondsSinceEpoch));
      clock.value = at(10, 18);
      expect(await svc(offset: Duration.zero).todayActivity(), 1, reason: 'UTC: cùng ngày 10');
      expect(
        await svc(offset: const Duration(hours: 7)).todayActivity(),
        0,
        reason: '+7: log ở ngày 10, hôm nay là 11',
      );
    });

    test('đổi múi giờ làm chuỗi tính lại theo ngày địa phương mới', () async {
      // 15 lượt lúc 20:00 UTC ngày 11 và 15 lượt lúc 20:00 UTC ngày 12.
      await logs(11, 15, hour: 20);
      await logs(12, 15, hour: 20);
      clock.value = at(13, 1); // 01:00 UTC ngày 13
      // UTC: hôm nay 13, hôm qua 12 đạt → chuỗi 2.
      expect((await svc(offset: Duration.zero).snapshot()).currentStreak, 2);
      // +7: log 20:00 UTC = 03:00 ngày hôm sau → rơi vào ngày 12 và 13; hôm nay (08:00 ngày 13) đạt, hôm qua đạt.
      final s = await svc(offset: const Duration(hours: 7)).snapshot();
      expect((s.todayCount, s.currentStreak), (15, 2));
    });
  });

  test('recordActivity ghi activity_records với giờ từ Clock', () async {
    await svc().recordActivity(kind: 'quick_session', scopeKey: 'all', score: 6, maxScore: 8, durationMs: 90000);
    final r = await db.select(db.activityRecords).getSingle();
    expect(
      (r.kind, r.scopeKey, r.score, r.maxScore, r.durationMs, r.at),
      ('quick_session', 'all', 6, 8, 90000, clock.nowMs()),
    );
  });
}
