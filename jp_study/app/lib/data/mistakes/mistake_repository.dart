import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/clock.dart';
import '../content/content_repository.dart';
import '../progress_db/progress_database.dart';
import '../srs/srs_repository.dart';

/// Nguồn của câu sai (cột `mistake_bank.source`).
abstract final class MistakeSource {
  static const exam = 'exam';
  static const quiz = 'quiz';
  static const drill = 'drill';
}

/// Sổ lỗi sai. API ghi dùng chung cho bài tập ngữ pháp (`drill`), Quick Quiz (`quiz`)
/// và phòng thi M4 (`exam`): chỉ cần gọi [recordWrong] mỗi khi một câu bị sai.
class MistakeRepository {
  MistakeRepository({required this.progress, required this.clock, required this.content, required this.srs});

  final ProgressDatabase progress;
  final Clock clock;
  final ContentRepository content;
  final SrsRepository srs;

  /// Ghi một lần trả lời sai: tạo mới (wrong_count = 1) hoặc tăng wrong_count, cập nhật
  /// last_wrong_at và đặt lại is_resolved = false. [itemUids] rỗng thì giữ danh sách cũ.
  Future<void> recordWrong({
    required String questionUid,
    required String source,
    Iterable<String> itemUids = const [],
  }) => progress.transaction(() async {
    final now = clock.nowMs();
    final existing = await get(questionUid);
    final uids = itemUids.toSet().toList();
    if (existing == null) {
      await progress
          .into(progress.mistakeBank)
          .insert(
            MistakeBankCompanion.insert(
              questionUid: questionUid,
              source: source,
              itemUidsJson: Value(jsonEncode(uids)),
              lastWrongAt: now,
            ),
          );
      return;
    }
    await (progress.update(progress.mistakeBank)..where((t) => t.questionUid.equals(questionUid))).write(
      MistakeBankCompanion(
        wrongCount: Value(existing.wrongCount + 1),
        lastWrongAt: Value(now),
        isResolved: const Value(false),
        itemUidsJson: uids.isEmpty ? const Value.absent() : Value(jsonEncode(uids)),
      ),
    );
  });

  /// Ghi nhận kết quả một câu: sai -> [recordWrong]; đúng -> không đổi sổ
  /// (làm đúng ở bài thường không tự "giải quyết" lỗi; chỉ làm lại đúng trong Sổ lỗi sai mới giải quyết).
  Future<void> recordAnswer({
    required String questionUid,
    required String source,
    required bool correct,
    Iterable<String> itemUids = const [],
  }) async {
    if (!correct) await recordWrong(questionUid: questionUid, source: source, itemUids: itemUids);
  }

  Future<void> markResolved(String questionUid) => (progress.update(
    progress.mistakeBank,
  )..where((t) => t.questionUid.equals(questionUid))).write(const MistakeBankCompanion(isResolved: Value(true)));

  Future<void> delete(String questionUid) =>
      (progress.delete(progress.mistakeBank)..where((t) => t.questionUid.equals(questionUid))).go();

  Future<MistakeRow?> get(String questionUid) =>
      (progress.select(progress.mistakeBank)..where((t) => t.questionUid.equals(questionUid))).getSingleOrNull();

  /// Câu chưa giải quyết, mới sai nhất trước.
  Future<List<MistakeRow>> unresolved() =>
      (progress.select(progress.mistakeBank)
            ..where((t) => t.isResolved.equals(false))
            ..orderBy([(t) => OrderingTerm.desc(t.lastWrongAt)]))
          .get();

  Stream<int> watchUnresolvedCount() {
    final c = progress.mistakeBank.questionUid.count();
    final q = progress.selectOnly(progress.mistakeBank)
      ..addColumns([c])
      ..where(progress.mistakeBank.isResolved.equals(false));
    return q.watchSingle().map((r) => r.read(c) ?? 0);
  }

  static List<String> itemUidsOf(MistakeRow row) {
    try {
      final v = jsonDecode(row.itemUidsJson);
      return v is List
          ? [
              for (final e in v)
                if (e is String) e,
            ]
          : const [];
    } on FormatException {
      return const [];
    }
  }

  /// 1 chạm "Đưa vào ôn tập": tạo thẻ SRS cho các mục của câu sai (không trùng, bỏ qua mục không còn).
  /// Trả số thẻ thực sự được thêm mới.
  Future<int> addToReview(MistakeRow row) async {
    final types = await content.itemTypesOf(itemUidsOf(row));
    return srs.addCards([for (final e in types.entries) (uid: e.key, type: e.value)]);
  }
}
