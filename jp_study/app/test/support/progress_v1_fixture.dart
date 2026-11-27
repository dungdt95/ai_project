import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';

/// DDL NGUYÊN VĂN của `progress.db` schema v1 (trích từ `sqlite_master` của app trước M6).
/// Giữ cố định ở đây để test migration không phụ thuộc định nghĩa bảng hiện hành.
const progressV1Ddl = <String>[
  'CREATE TABLE "app_settings" ("key" TEXT NOT NULL, "value" TEXT NOT NULL, PRIMARY KEY ("key"))',
  'CREATE TABLE "exam_attempts" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "exam_uid" TEXT NOT NULL, "mode" TEXT NOT NULL, "answers_json" TEXT NOT NULL, "group_scores_json" TEXT NOT NULL, "total_score" INTEGER NOT NULL, "is_passed" INTEGER NOT NULL CHECK ("is_passed" IN (0, 1)), "failed_groups_json" TEXT NOT NULL DEFAULT \'[]\', "duration_sec" INTEGER NOT NULL, "taken_at" INTEGER NOT NULL)',
  'CREATE TABLE "exam_sessions" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "exam_uid" TEXT NOT NULL, "mode" TEXT NOT NULL, "current_section_id" TEXT NULL, "section_started_at_json" TEXT NOT NULL DEFAULT \'{}\', "answers_json" TEXT NOT NULL DEFAULT \'{}\', "flags_json" TEXT NOT NULL DEFAULT \'[]\', "status" TEXT NOT NULL DEFAULT \'in_progress\', "updated_at" INTEGER NOT NULL)',
  'CREATE TABLE "mistake_bank" ("question_uid" TEXT NOT NULL, "source" TEXT NOT NULL, "item_uids_json" TEXT NOT NULL DEFAULT \'[]\', "wrong_count" INTEGER NOT NULL DEFAULT 1, "last_wrong_at" INTEGER NOT NULL, "is_resolved" INTEGER NOT NULL DEFAULT 0 CHECK ("is_resolved" IN (0, 1)), PRIMARY KEY ("question_uid"))',
  'CREATE TABLE "personal_notes" ("uid" TEXT NOT NULL, "item_type" TEXT NOT NULL DEFAULT \'note\', "title" TEXT NOT NULL, "reading" TEXT NULL, "meaning_vi" TEXT NULL, "note" TEXT NULL, "created_at" INTEGER NOT NULL, "updated_at" INTEGER NOT NULL, PRIMARY KEY ("uid"))',
  'CREATE TABLE "review_logs" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "item_uid" TEXT NOT NULL, "rating" INTEGER NOT NULL, "reviewed_at" INTEGER NOT NULL, "duration_ms" INTEGER NOT NULL DEFAULT 0, "is_cram" INTEGER NOT NULL DEFAULT 0 CHECK ("is_cram" IN (0, 1)))',
  'CREATE TABLE "srs_cards" ("item_uid" TEXT NOT NULL, "item_type" TEXT NOT NULL, "state" INTEGER NOT NULL DEFAULT 0, "stability" REAL NOT NULL DEFAULT 0.0, "difficulty" REAL NOT NULL DEFAULT 0.0, "step" INTEGER NOT NULL DEFAULT 0, "reps" INTEGER NOT NULL DEFAULT 0, "lapses" INTEGER NOT NULL DEFAULT 0, "due_at" INTEGER NOT NULL, "last_review_at" INTEGER NULL, "created_at" INTEGER NOT NULL, PRIMARY KEY ("item_uid"))',
  'CREATE INDEX idx_exam_attempts_exam ON exam_attempts (exam_uid)',
  'CREATE INDEX idx_review_logs_item ON review_logs (item_uid)',
  'CREATE INDEX idx_srs_due ON srs_cards (due_at)',
];

/// Dữ liệu người dùng "thật" trong DB v1 (thẻ ở nhiều trạng thái, log, thi, lỗi sai, ghi chú, cài đặt).
const progressV1Seed = <String>[
  "INSERT INTO srs_cards VALUES ('n5s_v_0001','vocab',2,12.5,4.2,0,6,1,1800000000000,1790000000000,1780000000000)",
  "INSERT INTO srs_cards VALUES ('n5s_g_0003','grammar',1,0.4,5.0,1,1,0,1790000600000,1790000000000,1780000000000)",
  "INSERT INTO srs_cards VALUES ('note_1','note',0,0.0,0.0,0,0,0,1780000000000,NULL,1780000000000)",
  "INSERT INTO review_logs (item_uid, rating, reviewed_at, duration_ms, is_cram) VALUES ('n5s_v_0001',3,1790000000000,8000,0)",
  "INSERT INTO review_logs (item_uid, rating, reviewed_at, duration_ms, is_cram) VALUES ('n5s_v_0001',1,1789000000000,15000,0)",
  "INSERT INTO review_logs (item_uid, rating, reviewed_at, duration_ms, is_cram) VALUES ('n5s_g_0003',2,1790000000000,0,1)",
  "INSERT INTO exam_attempts (exam_uid, mode, answers_json, group_scores_json, total_score, is_passed, duration_sec, taken_at) VALUES ('n5s_exam_1','real','{}','{\"vocab\":50}',120,1,1800,1791000000000)",
  "INSERT INTO mistake_bank VALUES ('quiz:meaning_word:n5s_v_0001','quiz','[\"n5s_v_0001\"]',2,1792000000000,0)",
  "INSERT INTO personal_notes (uid, title, meaning_vi, created_at, updated_at) VALUES ('note_1','会社','công ty',1,2)",
  "INSERT INTO app_settings VALUES ('daily_new_cards','15')",
  "INSERT INTO app_settings VALUES ('show_furigana','0')",
];

/// Bản "app cũ": schemaVersion 1 và CHỈ tạo 7 bảng v1 (qua DDL thô). Dùng để dựng file DB v1 thật.
class ProgressDatabaseV1 extends ProgressDatabase {
  ProgressDatabaseV1(super.e);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      for (final sql in progressV1Ddl) {
        await customStatement(sql);
      }
    },
  );
}

/// Tạo file `progress.db` schema v1 có dữ liệu thật tại [file] (PRAGMA user_version = 1).
Future<File> createProgressV1File(File file) async {
  file.parent.createSync(recursive: true);
  final db = ProgressDatabaseV1(NativeDatabase(file));
  for (final sql in progressV1Seed) {
    await db.customStatement(sql);
  }
  await db.close();
  return file;
}

/// Đọc toàn bộ 7 bảng v1 bằng SQL thô thành dạng so sánh được (không phụ thuộc lớp drift hiện hành).
Future<Map<String, List<Map<String, Object?>>>> dumpV1Tables(ProgressDatabase db) async {
  final out = <String, List<Map<String, Object?>>>{};
  for (final t in const [
    'srs_cards',
    'review_logs',
    'exam_attempts',
    'exam_sessions',
    'mistake_bank',
    'personal_notes',
    'app_settings',
  ]) {
    final rows = await db.customSelect('SELECT * FROM $t ORDER BY 1').get();
    out[t] = [for (final r in rows) Map<String, Object?>.of(r.data)];
  }
  return out;
}
