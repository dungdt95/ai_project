import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';

import 'progress_v1_fixture.dart';

/// DDL NGUYÊN VĂN của 3 bảng + 1 index thêm ở schema v2 (M6), trích từ `sqlite_master` của app trước M12.
const progressV2ExtraDdl = <String>[
  'CREATE TABLE "achievements" ("achievement_id" TEXT NOT NULL, "unlocked_at" INTEGER NOT NULL, PRIMARY KEY ("achievement_id"))',
  'CREATE TABLE "activity_records" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "kind" TEXT NOT NULL, "scope_key" TEXT NOT NULL, "score" INTEGER NOT NULL, "max_score" INTEGER NOT NULL, "duration_ms" INTEGER NOT NULL, "at" INTEGER NOT NULL)',
  'CREATE TABLE "streak_freeze_days" ("day" TEXT NOT NULL, "used_at" INTEGER NOT NULL, PRIMARY KEY ("day"))',
  'CREATE INDEX idx_activity_kind_scope ON activity_records (kind, scope_key)',
];

/// Dữ liệu người dùng thật của DB v2: toàn bộ seed v1 + 3 bảng của M6.
const progressV2Seed = <String>[
  ...progressV1Seed,
  "INSERT INTO streak_freeze_days VALUES ('2026-11-20', 1790000000000)",
  "INSERT INTO activity_records (kind, scope_key, score, max_score, duration_ms, at) VALUES ('speed_match','pack:n5_sample',12,0,60000,1791000000000)",
  "INSERT INTO activity_records (kind, scope_key, score, max_score, duration_ms, at) VALUES ('boss','boss:n5_sample:1',13,15,90000,1791100000000)",
  "INSERT INTO achievements VALUES ('streak_7', 1792000000000)",
  "INSERT INTO app_settings VALUES ('daily_card_goal','60')",
];

/// Bản "app cũ" schema v2 (trước M12): 7 bảng v1 + 3 bảng v2, KHÔNG có bảng chat.
class ProgressDatabaseV2 extends ProgressDatabase {
  ProgressDatabaseV2(super.e);

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      for (final sql in [...progressV1Ddl, ...progressV2ExtraDdl]) {
        await customStatement(sql);
      }
    },
  );
}

/// Tạo file `progress.db` schema v2 có dữ liệu thật tại [file] (PRAGMA user_version = 2).
Future<File> createProgressV2File(File file) async {
  file.parent.createSync(recursive: true);
  final db = ProgressDatabaseV2(NativeDatabase(file));
  for (final sql in progressV2Seed) {
    await db.customStatement(sql);
  }
  await db.close();
  return file;
}

/// Đọc toàn bộ 10 bảng của v2 bằng SQL thô thành dạng so sánh được.
Future<Map<String, List<Map<String, Object?>>>> dumpV2Tables(ProgressDatabase db) async {
  final out = await dumpV1Tables(db);
  for (final t in const ['streak_freeze_days', 'activity_records', 'achievements']) {
    final rows = await db.customSelect('SELECT * FROM $t ORDER BY 1').get();
    out[t] = [for (final r in rows) Map<String, Object?>.of(r.data)];
  }
  return out;
}
