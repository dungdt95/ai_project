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

/// Ngày đã dùng băng bảo vệ chuỗi (M6). Số ngày/lượt ôn KHÔNG lưu ở đây — suy ra từ `review_logs` (DEV_RULES §8.2).
@DataClassName('StreakFreezeDayRow')
class StreakFreezeDays extends Table {
  /// Ngày địa phương `YYYY-MM-DD`.
  TextColumn get day => text()();
  IntColumn get usedAt => integer()();

  @override
  Set<Column> get primaryKey => {day};
}

/// Kết quả các hoạt động có điểm/kỷ lục (`speed_match` | `conj_blitz` | `boss` | `quick_session`).
@DataClassName('ActivityRecordRow')
@TableIndex(name: 'idx_activity_kind_scope', columns: {#kind, #scopeKey})
class ActivityRecords extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get kind => text()();

  /// Vd `pack:n5_sample`, `boss:n5_sample:1`, `all`.
  TextColumn get scopeKey => text()();
  IntColumn get score => integer()();
  IntColumn get maxScore => integer()();
  IntColumn get durationMs => integer()();
  IntColumn get at => integer()();
}

/// Huy hiệu đã mở khoá (dùng ở M11, tạo sẵn ở v2).
@DataClassName('AchievementRow')
class Achievements extends Table {
  TextColumn get achievementId => text()();
  IntColumn get unlockedAt => integer()();

  @override
  Set<Column> get primaryKey => {achievementId};
}

/// Phiên chat ôn tập (M12). `mode`: `sensei` | `free` | `mistake_drill` | `sentence_coach` | `kaiwa`.
@DataClassName('ChatSessionRow')
class ChatSessions extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get mode => text()();

  /// Ngữ cảnh gắn với phiên (vd `grammar:<uid>`); không bao giờ gửi nguyên uid lên API.
  TextColumn get contextUid => text().nullable()();
  TextColumn get title => text()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
}

/// Tin nhắn của phiên chat. `role`: `user` | `assistant` | `system_note` (không gửi lên API).
/// `status`: `done` | `error` | `partial` (stream bị ngắt/dừng).
@DataClassName('ChatMessageRow')
@TableIndex(name: 'idx_chat_messages_session', columns: {#sessionId})
class ChatMessages extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get sessionId => integer()();
  TextColumn get role => text()();
  TextColumn get content => text()();
  IntColumn get createdAt => integer()();
  TextColumn get status => text().withDefault(const Constant('done'))();
}
