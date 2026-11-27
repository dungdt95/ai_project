import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:jpstudy/data/content_db/content_database.dart';

/// DDL NGUYÊN VĂN bảng `grammars` của `content.db` schema v1 (trước cột `extras_json` của M10).
const contentV1GrammarsDdl =
    'CREATE TABLE "grammars" ("uid" TEXT NOT NULL, "pack_id" TEXT NOT NULL, "lesson_uid" TEXT NULL, '
    '"pattern" TEXT NOT NULL, "structure" TEXT NULL, "meaning_vi" TEXT NOT NULL, "usage_notes" TEXT NULL, '
    '"compare_notes" TEXT NULL, "examples_json" TEXT NOT NULL DEFAULT \'[]\', PRIMARY KEY ("uid"))';

/// Dữ liệu "thật" trong DB v1: một gói đang bật, 1 bài, 2 mẫu ngữ pháp (1 mẫu có ví dụ).
const contentV1Seed = <String>[
  "INSERT INTO packs (pack_id, name, version, pack_type, jlpt_level, source, is_enabled, size_bytes, media_dir, installed_at) "
      "VALUES ('n5_sample','JLPT N5 – Gói mẫu','1.0.0','course_pack','N5','local',1,1000,'n5_sample',1780000000000)",
  "INSERT INTO lessons (uid, pack_id, title, order_index) VALUES ('n5s_l_01','n5_sample','Bài 1',1)",
  "INSERT INTO grammars (uid, pack_id, lesson_uid, pattern, structure, meaning_vi, usage_notes, compare_notes, examples_json) "
      "VALUES ('n5s_g_0001','n5_sample','n5s_l_01','～は～です','N1 は N2 です','N1 là N2','Dùng để giới thiệu.',NULL,"
      "'[{\"jp\":\"{私|わたし}は{学生|がくせい}です。\",\"vi\":\"Tôi là sinh viên.\"}]')",
  "INSERT INTO grammars (uid, pack_id, lesson_uid, pattern, structure, meaning_vi, usage_notes, compare_notes, examples_json) "
      "VALUES ('n5s_g_0002','n5_sample','n5s_l_01','～の～',NULL,'N2 của N1',NULL,'so sánh','[]')",
];

/// Bản "app cũ": schemaVersion 1, bảng `grammars` không có `extras_json`.
class ContentDatabaseV1 extends ContentDatabase {
  ContentDatabaseV1(super.e);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await customStatement('DROP TABLE grammars');
      await customStatement(contentV1GrammarsDdl);
    },
  );
}

/// Tạo file `content.db` schema v1 có dữ liệu thật (PRAGMA user_version = 1).
Future<File> createContentV1File(File file) async {
  file.parent.createSync(recursive: true);
  final db = ContentDatabaseV1(NativeDatabase(file));
  for (final sql in contentV1Seed) {
    await db.customStatement(sql);
  }
  await db.close();
  return file;
}
