import 'package:drift/drift.dart';

// progress.db: dữ liệu cá nhân, KHÔNG bao giờ bị đụng tới khi cài/cập nhật/xoá gói (§3.2).
// Tham chiếu nội dung chỉ bằng `uid` (chuỗi), không dùng id tự tăng của content.db.
// Thời gian: epoch ms UTC.

@DataClassName('SrsCardRow')
@TableIndex(name: 'idx_srs_due', columns: {#dueAt})
class SrsCards extends Table {
  TextColumn get itemUid => text()();

  /// `vocab` | `kanji` | `grammar` | `note`.
  TextColumn get itemType => text()();
  IntColumn get state => integer().withDefault(const Constant(0))();
  RealColumn get stability => real().withDefault(const Constant(0))();
  RealColumn get difficulty => real().withDefault(const Constant(0))();
  IntColumn get step => integer().withDefault(const Constant(0))();
  IntColumn get reps => integer().withDefault(const Constant(0))();
  IntColumn get lapses => integer().withDefault(const Constant(0))();
  IntColumn get dueAt => integer()();
  IntColumn get lastReviewAt => integer().nullable()();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {itemUid};
}

@DataClassName('ReviewLogRow')
@TableIndex(name: 'idx_review_logs_item', columns: {#itemUid})
class ReviewLogs extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get itemUid => text()();

  /// 1 = Again, 2 = Hard, 3 = Good, 4 = Easy.
  IntColumn get rating => integer()();
  IntColumn get reviewedAt => integer()();
  IntColumn get durationMs => integer().withDefault(const Constant(0))();
  BoolColumn get isCram => boolean().withDefault(const Constant(false))();
}

/// Nháp bài thi đang làm (M4).
@DataClassName('ExamSessionRow')
class ExamSessions extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get examUid => text()();
  TextColumn get mode => text()();
  TextColumn get currentSectionId => text().nullable()();
  TextColumn get sectionStartedAtJson => text().withDefault(const Constant('{}'))();
  TextColumn get answersJson => text().withDefault(const Constant('{}'))();
  TextColumn get flagsJson => text().withDefault(const Constant('[]'))();

  /// `in_progress` | `submitted` | `abandoned`.
  TextColumn get status => text().withDefault(const Constant('in_progress'))();
  IntColumn get updatedAt => integer()();
}

@DataClassName('ExamAttemptRow')
@TableIndex(name: 'idx_exam_attempts_exam', columns: {#examUid})
class ExamAttempts extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get examUid => text()();
  TextColumn get mode => text()();
  TextColumn get answersJson => text()();
  TextColumn get groupScoresJson => text()();
  IntColumn get totalScore => integer()();
  BoolColumn get isPassed => boolean()();
  TextColumn get failedGroupsJson => text().withDefault(const Constant('[]'))();
  IntColumn get durationSec => integer()();
  IntColumn get takenAt => integer()();
}

@DataClassName('MistakeRow')
class MistakeBank extends Table {
  TextColumn get questionUid => text()();

  /// `exam` | `quiz` | `drill`.
  TextColumn get source => text()();
  TextColumn get itemUidsJson => text().withDefault(const Constant('[]'))();
  IntColumn get wrongCount => integer().withDefault(const Constant(1))();
  IntColumn get lastWrongAt => integer()();
  BoolColumn get isResolved => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {questionUid};
}

@DataClassName('PersonalNoteRow')
class PersonalNotes extends Table {
  /// Dạng `note_<timestamp>`.
  TextColumn get uid => text()();
  TextColumn get itemType => text().withDefault(const Constant('note'))();
  TextColumn get title => text()();
  TextColumn get reading => text().nullable()();
  TextColumn get meaningVi => text().nullable()();
  TextColumn get note => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {uid};
}

@DataClassName('AppSettingRow')
class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}
