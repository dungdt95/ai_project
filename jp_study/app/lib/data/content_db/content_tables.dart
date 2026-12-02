import 'package:drift/drift.dart';

// Mọi bảng nội dung đều có pack_id (FK logic): xoá gói = DELETE ... WHERE pack_id = ? (xem §3.1).

@DataClassName('PackRow')
class Packs extends Table {
  TextColumn get packId => text()();
  TextColumn get name => text()();
  TextColumn get version => text()();
  TextColumn get packType => text()();
  TextColumn get jlptLevel => text().nullable()();

  /// `local` hoặc `drive`.
  TextColumn get source => text()();
  TextColumn get driveFileId => text().nullable()();
  TextColumn get md5 => text().nullable()();
  BoolColumn get isEnabled => boolean().withDefault(const Constant(true))();
  IntColumn get sizeBytes => integer()();

  /// Tên thư mục media tương đối so với thư mục gốc `packs/` (không lưu đường dẫn tuyệt đối).
  TextColumn get mediaDir => text()();

  /// Epoch ms UTC.
  IntColumn get installedAt => integer()();

  @override
  Set<Column> get primaryKey => {packId};
}

@DataClassName('LessonRow')
class Lessons extends Table {
  TextColumn get uid => text()();
  TextColumn get packId => text()();
  TextColumn get title => text()();
  IntColumn get orderIndex => integer()();

  @override
  Set<Column> get primaryKey => {uid};
}

@DataClassName('VocabRow')
@TableIndex(name: 'idx_vocabs_pack_lesson', columns: {#packId, #lessonUid})
class Vocabs extends Table {
  TextColumn get uid => text()();
  TextColumn get packId => text()();
  TextColumn get lessonUid => text().nullable()();
  TextColumn get word => text()();
  TextColumn get reading => text()();
  IntColumn get pitch => integer().nullable()();
  TextColumn get hanViet => text().nullable()();
  TextColumn get meaningVi => text()();
  TextColumn get pos => text().nullable()();

  /// Đường dẫn tương đối trong gói (`media/audio/...`), ghép với thư mục gói khi phát.
  TextColumn get audioPath => text().nullable()();
  TextColumn get examplesJson => text().withDefault(const Constant('[]'))();

  @override
  Set<Column> get primaryKey => {uid};
}

@DataClassName('KanjiRow')
@TableIndex(name: 'idx_kanjis_character', columns: {#character})
@TableIndex(name: 'idx_kanjis_pack_lesson', columns: {#packId, #lessonUid})
class Kanjis extends Table {
  TextColumn get uid => text()();
  TextColumn get packId => text()();
  TextColumn get lessonUid => text().nullable()();
  TextColumn get character => text()();
  TextColumn get hanViet => text().nullable()();
  TextColumn get onyomiJson => text().withDefault(const Constant('[]'))();
  TextColumn get kunyomiJson => text().withDefault(const Constant('[]'))();
  IntColumn get strokes => integer().nullable()();
  TextColumn get radicalsJson => text().withDefault(const Constant('[]'))();
  TextColumn get meaningVi => text()();
  TextColumn get mnemonicVi => text().nullable()();
  TextColumn get svgPath => text().nullable()();

  @override
  Set<Column> get primaryKey => {uid};
}

@DataClassName('GrammarRow')
@TableIndex(name: 'idx_grammars_pack_lesson', columns: {#packId, #lessonUid})
class Grammars extends Table {
  TextColumn get uid => text()();
  TextColumn get packId => text()();
  TextColumn get lessonUid => text().nullable()();
  TextColumn get pattern => text()();
  TextColumn get structure => text().nullable()();
  TextColumn get meaningVi => text()();
  TextColumn get usageNotes => text().nullable()();
  TextColumn get compareNotes => text().nullable()();
  TextColumn get examplesJson => text().withDefault(const Constant('[]'))();

  /// JSON các trường mở rộng M10 (dialogue, morph_steps, common_mistakes, mini_drills); NULL với gói cũ.
  TextColumn get extrasJson => text().nullable()();

  @override
  Set<Column> get primaryKey => {uid};
}

@DataClassName('ExamRow')
class Exams extends Table {
  TextColumn get uid => text()();
  TextColumn get packId => text()();
  TextColumn get title => text()();
  TextColumn get jlptLevel => text().nullable()();
  IntColumn get passTotal => integer()();
  TextColumn get scoreGroupsJson => text()();
  TextColumn get sectionsJson => text()();

  @override
  Set<Column> get primaryKey => {uid};
}

@DataClassName('PassageRow')
class Passages extends Table {
  TextColumn get uid => text()();
  TextColumn get packId => text()();
  TextColumn get examUid => text().nullable()();
  TextColumn get textJp => text()();
  TextColumn get textVi => text().nullable()();

  @override
  Set<Column> get primaryKey => {uid};
}

@DataClassName('QuestionRow')
@TableIndex(name: 'idx_questions_exam_section', columns: {#examUid, #sectionId, #orderIndex})
class Questions extends Table {
  TextColumn get uid => text()();
  TextColumn get packId => text()();
  TextColumn get examUid => text().nullable()();
  TextColumn get sectionId => text().nullable()();
  IntColumn get mondaiIndex => integer()();
  IntColumn get orderIndex => integer()();
  TextColumn get questionType => text()();
  TextColumn get scoreGroup => text().nullable()();
  IntColumn get points => integer().withDefault(const Constant(1))();

  /// JSON đầy đủ của câu hỏi (kể cả đáp án) — dựng lại bằng `Question.fromJson` của jpack_core.
  TextColumn get payloadJson => text()();
  TextColumn get explanationVi => text()();
  TextColumn get linkedUidsJson => text().withDefault(const Constant('[]'))();

  @override
  Set<Column> get primaryKey => {uid};
}

/// Dành cho từ điển (P1). Chưa có bảng ảo FTS5 — sẽ thêm cùng migration ở M5.5.
@DataClassName('DictEntryRow')
class DictEntries extends Table {
  TextColumn get uid => text()();
  TextColumn get packId => text()();
  TextColumn get word => text()();
  TextColumn get reading => text()();
  TextColumn get meaningVi => text()();
  TextColumn get pos => text().nullable()();

  @override
  Set<Column> get primaryKey => {uid};
}
