import 'dart:convert';
import 'dart:io';

import 'package:cooking_app/core/ai/ai_settings.dart';
import 'package:cooking_app/core/database/app_database.dart';
import 'package:cooking_app/core/services/journal_photo_store.dart';
import 'package:cooking_app/core/services/timer_notification_service.dart';
import 'package:cooking_app/core/utils/daily_reminder.dart';
import 'package:cooking_app/data/backup_service.dart';
import 'package:cooking_app/data/daily_reminder_service.dart';
import 'package:cooking_app/data/journal_repository.dart';
import 'package:cooking_app/data/meal_plan_repository.dart';
import 'package:cooking_app/data/pantry_repository.dart';
import 'package:cooking_app/data/pantry_service.dart';
import 'package:cooking_app/data/profile_repository.dart';
import 'package:cooking_app/data/recipe_repository.dart';
import 'package:cooking_app/data/stats_settings_store.dart';
import 'package:cooking_app/models/backup_data.dart';
import 'package:cooking_app/models/meal_plan_entry.dart';
import 'package:cooking_app/core/utils/meal_time.dart';
import 'package:cooking_app/models/stats_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';

void main() {
  sqfliteFfiInit();

  late Directory dir;
  late AppDatabase db;
  late SharedPreferences prefs;
  late FakeClock clock;
  late RecipeRepository recipes;
  late JournalRepository journal;
  late MealPlanRepository plan;
  late FakeNotifications notifications;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('bepnha_stats');
    SharedPreferences.resetStatic();
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    clock = FakeClock(DateTime(2026, 12, 3, 10));
    db = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: p.join(dir.path, 'test.db'),
    );
    recipes = RecipeRepository(db, clock);
    journal = JournalRepository(db);
    plan = MealPlanRepository(db);
    notifications = FakeNotifications();
    await recipes.syncBuiltin([
      testRecipe(id: 'builtin-a', title: 'Cá kho tộ'),
      testRecipe(id: 'builtin-b', title: 'Canh chua'),
    ]);
  });

  tearDown(() async {
    await db.close();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  Future<void> logAt(String id, DateTime at, {int servings = 4}) =>
      db.db.insert('cooking_logs', {
        'recipe_id': id,
        'cooked_at_ms': at.millisecondsSinceEpoch,
        'servings': servings,
      });

  group('JournalRepository / MealPlanRepository cho thống kê', () {
    test('cookLogs đọc đủ, bỏ dòng hỏng; log của món đã xoá vẫn có', () async {
      await logAt('builtin-a', DateTime(2026, 12, 1), servings: 3);
      await logAt('da-xoa', DateTime(2026, 12, 2));
      await db.db.insert('cooking_logs', {
        'recipe_id': '',
        'cooked_at_ms': 5,
        'servings': 1,
      });
      final logs = await journal.cookLogs();
      expect(logs.map((l) => l.recipeId).toSet(), {'builtin-a', 'da-xoa'});
      expect(logs.firstWhere((l) => l.recipeId == 'builtin-a').servings, 3);
    });

    test(
      'countWithPhotoOrNote: chỉ tính nhật ký có ảnh hoặc ghi chú',
      () async {
        await logAt('builtin-a', DateTime(2026, 12, 1));
        final id1 = await recipes.logCooked(recipeId: 'builtin-a', servings: 2);
        final id2 = await recipes.logCooked(recipeId: 'builtin-b', servings: 2);
        final id3 = await recipes.logCooked(recipeId: 'builtin-b', servings: 2);
        await journal.saveDetails(
          id1,
          photoPath: 'journal/1.jpg',
          rating: null,
          note: '',
          aiFeedback: null,
        );
        await journal.saveDetails(
          id2,
          photoPath: null,
          rating: 5,
          note: '  ghi chú ',
          aiFeedback: null,
        );
        await journal.saveDetails(
          id3,
          photoPath: null,
          rating: 4,
          note: '   ',
          aiFeedback: 'ok',
        ); // chỉ sao + nhận xét AI: không tính
        expect(await journal.countWithPhotoOrNote(), 2);
      },
    );

    test('allDates trả ngày mọi ô thực đơn', () async {
      for (final d in ['2026-12-01', '2026-12-01', '2026-12-02']) {
        await plan.insert(
          MealPlanEntry(
            id: '$d-${DateTime.now().microsecondsSinceEpoch}',
            date: d,
            meal: MealType.lunch,
            recipeId: 'builtin-a',
            servings: 4,
            createdAtMs: 0,
          ),
        );
      }
      expect(await plan.allDates(), hasLength(3));
    });
  });

  group('DailyReminderService (FakeNotifications)', () {
    DailyReminderService make() => DailyReminderService(
      prefs: prefs,
      notifications: notifications,
      clock: clock,
      plan: plan,
      recipes: recipes,
      journal: journal,
    );

    test('mặc định TẮT, giờ 17:00; refresh khi tắt không đặt gì', () async {
      final s = make();
      expect(s.enabled, isFalse);
      expect(s.minutes, 17 * 60);
      await s.refresh();
      expect(notifications.scheduled, isEmpty);
    });

    test('bật: xin quyền, đặt id 3001, kênh daily, đúng giờ kế tiếp', () async {
      final s = make();
      expect(await s.setEnabled(true), isTrue);
      expect(notifications.permissionRequests, 1);
      final n = notifications.scheduled[3001]!;
      expect(n.channel, NotificationChannelKind.dailyReminder);
      expect(n.atMs, DateTime(2026, 12, 3, 17).millisecondsSinceEpoch);
      expect(notifications.scheduled.keys, [3001]);
    });

    test('bật mà bị từ chối quyền: trả false nhưng vẫn lưu công tắc', () async {
      notifications.permissionResult = false;
      final s = make();
      expect(await s.setEnabled(true), isFalse);
      expect(s.enabled, isTrue);
    });

    test('đổi giờ khi đang bật → đặt lại; khi đang tắt → chỉ lưu', () async {
      final s = make();
      await s.setMinutes(8 * 60 + 30);
      expect(notifications.scheduled, isEmpty);
      expect(s.minutes, 8 * 60 + 30);
      await s.setEnabled(true);
      expect(
        notifications.scheduled[3001]!.atMs,
        DateTime(2026, 12, 4, 8, 30).millisecondsSinceEpoch,
      ); // 8:30 đã qua lúc 10:00 → ngày mai
      await s.setMinutes(20 * 60);
      expect(
        notifications.scheduled[3001]!.atMs,
        DateTime(2026, 12, 3, 20).millisecondsSinceEpoch,
      );
    });

    test('tắt → huỷ id 3001', () async {
      final s = make();
      await s.setEnabled(true);
      await s.setEnabled(false);
      expect(notifications.scheduled, isEmpty);
      expect(notifications.cancelled, contains(3001));
      expect(s.enabled, isFalse);
    });

    test(
      'nội dung: có thực đơn hôm nay thì liệt kê món (bỏ món đã xoá)',
      () async {
        for (final r in ['builtin-a', 'builtin-a', 'da-xoa', 'builtin-b']) {
          await plan.insert(
            MealPlanEntry(
              id: '$r-${DateTime.now().microsecondsSinceEpoch}-${r.length}',
              date: '2026-12-03',
              meal: MealType.dinner,
              recipeId: r,
              servings: 4,
              createdAtMs: 0,
            ),
          );
        }
        final s = make();
        await s.setEnabled(true);
        expect(
          notifications.scheduled[3001]!.body,
          'Hôm nay thực đơn có: Cá kho tộ, Canh chua.',
        );
      },
    );

    test('nội dung: không thực đơn thì nhắc giữ chuỗi', () async {
      await logAt('builtin-a', DateTime(2026, 12, 2));
      await logAt('builtin-a', DateTime(2026, 12, 1));
      final s = make();
      await s.setEnabled(true);
      expect(
        notifications.scheduled[3001]!.body,
        'Giữ chuỗi 🔥 2 ngày — hôm nay nấu gì?',
      );
    });

    test('đặt lại nội dung khi mở app (refresh) nếu đang bật', () async {
      final s = make();
      await s.setEnabled(true);
      expect(notifications.scheduled[3001]!.body, isNot(contains('🔥')));
      await logAt('builtin-a', DateTime(2026, 12, 3, 8));
      await s.refresh();
      expect(
        notifications.scheduled[3001]!.body,
        'Giữ chuỗi 🔥 1 ngày — hôm nay nấu gì?',
      );
    });

    test(
      'nhắc rơi vào ngày mai và hôm nay chưa nấu: không hứa chuỗi cũ',
      () async {
        clock = FakeClock(DateTime(2026, 12, 3, 18));
        await logAt('builtin-a', DateTime(2026, 12, 2));
        final s = make();
        await s.setEnabled(true);
        final body = notifications.scheduled[3001]!.body;
        expect(body, isNot(contains('🔥')));
      },
    );

    test('thực đơn của NGÀY MAI khi nhắc rơi vào ngày mai', () async {
      clock = FakeClock(DateTime(2026, 12, 3, 18));
      await plan.insert(
        MealPlanEntry(
          id: 'm1',
          date: '2026-12-04',
          meal: MealType.dinner,
          recipeId: 'builtin-b',
          servings: 4,
          createdAtMs: 0,
        ),
      );
      final s = make();
      await s.setEnabled(true);
      expect(
        notifications.scheduled[3001]!.body,
        'Hôm nay thực đơn có: Canh chua.',
      );
    });

    test(
      'id 3001 nằm ngoài dải timer (1001–1999) và hạn dùng (2001+, < 3000)',
      () {
        expect(dailyReminderNotificationId, greaterThan(2999));
      },
    );
  });

  group('sao lưu statsSettings', () {
    BackupService backup({StatsSettingsStore? store}) => BackupService(
      db: db,
      recipes: recipes,
      profile: ProfileRepository(prefs),
      settings: AiSettingsStore(prefs),
      pantry: PantryService(
        repo: PantryRepository(db),
        notifications: notifications,
        prefs: prefs,
        clock: clock,
      ),
      photos: FileJournalPhotoStore(dir, compress: (b) async => b),
      clock: clock,
      statsSettings: store,
    );

    test('xuất có statsSettings; khôi phục (Thay thế) ghi lại giá', () async {
      final store = StatsSettingsStore(prefs);
      await store.save(
        const StatsSettings(outsideMealPrice: 55000, homeMealPrice: 15000),
      );
      final exported = await backup(store: store).export();
      final m = jsonDecode(exported.content) as Map<String, Object?>;
      expect(m['statsSettings'], {
        'outsideMealPrice': 55000,
        'homeMealPrice': 15000,
      });
      // Không có khoá bí mật nào trong file.
      expect(exported.content.toLowerCase(), isNot(contains('apikey')));

      await store.save(const StatsSettings());
      final data = BackupData.decode(exported.content);
      expect(data.statsSettings?.outsideMealPrice, 55000);
      await backup(store: store).restore(data, RestoreMode.replace);
      expect(store.load().outsideMealPrice, 55000);
      expect(store.load().homeMealPrice, 15000);
    });

    test(
      'file formatVersion 1 / 2 không có statsSettings: khôi phục bình thường',
      () async {
        final store = StatsSettingsStore(prefs);
        await store.save(const StatsSettings(outsideMealPrice: 70000));
        for (final v in [1, 2]) {
          final raw = jsonEncode({'formatVersion': v, 'exportedAtMs': 1});
          final data = BackupData.decode(raw);
          expect(data.statsSettings, isNull);
          await backup(store: store).restore(data, RestoreMode.replace);
          // Không có trong file thì giữ giá hiện tại.
          expect(store.load().outsideMealPrice, 70000);
        }
      },
    );

    test(
      'statsSettings hỏng trong file: dùng mặc định/kẹp, không làm hỏng file',
      () {
        final raw = jsonEncode({
          'formatVersion': 2,
          'statsSettings': {
            'outsideMealPrice': 'abc',
            'homeMealPrice': 99999999,
          },
        });
        final data = BackupData.decode(raw);
        expect(data.statsSettings!.outsideMealPrice, 40000);
        expect(data.statsSettings!.homeMealPrice, 1000000);
      },
    );
  });
}
