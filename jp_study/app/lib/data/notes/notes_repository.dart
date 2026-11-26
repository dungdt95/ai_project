import 'package:drift/drift.dart';

import '../../core/clock.dart';
import '../progress_db/progress_database.dart';

/// Loại thẻ SRS của sổ tay (`srs_cards.item_type`); `personal_notes.item_type` là `vocab` | `grammar`.
const noteCardType = 'note';

const noteKinds = ['vocab', 'grammar'];

/// Sổ tay cá nhân (Quick Add): ghi/sửa/xoá `personal_notes` và bật/tắt thẻ ôn tập cho từng ghi chú.
class NotesRepository {
  NotesRepository({required this.progress, required this.clock});

  final ProgressDatabase progress;
  final Clock clock;

  Stream<List<PersonalNoteRow>> watchAll() =>
      (progress.select(progress.personalNotes)..orderBy([(t) => OrderingTerm.desc(t.updatedAt)])).watch();

  Future<PersonalNoteRow?> get(String uid) =>
      (progress.select(progress.personalNotes)..where((t) => t.uid.equals(uid))).getSingleOrNull();

  /// Thêm ghi chú; trả `uid` (`note_<epoch ms>`, tăng dần nếu trùng). [addToReview] tạo luôn thẻ SRS.
  Future<String> add({
    required String itemType,
    required String title,
    String? reading,
    String? meaningVi,
    String? note,
    bool addToReview = false,
  }) {
    final t = _checkedTitle(title);
    return progress.transaction(() async {
      final now = clock.nowMs();
      var stamp = now;
      while (await get('note_$stamp') != null) {
        stamp++;
      }
      final uid = 'note_$stamp';
      await progress
          .into(progress.personalNotes)
          .insert(
            PersonalNotesCompanion.insert(
              uid: uid,
              itemType: Value(_checkedKind(itemType)),
              title: t,
              reading: Value(_blankToNull(reading)),
              meaningVi: Value(_blankToNull(meaningVi)),
              note: Value(_blankToNull(note)),
              createdAt: now,
              updatedAt: now,
            ),
          );
      if (addToReview) await _addCard(uid, now);
      return uid;
    });
  }

  /// Sửa ghi chú; [inReview] (nếu khác null) bật/tắt thẻ ôn tập. Trả `false` nếu ghi chú không tồn tại.
  Future<bool> update(
    String uid, {
    required String itemType,
    required String title,
    String? reading,
    String? meaningVi,
    String? note,
    bool? inReview,
  }) {
    final t = _checkedTitle(title);
    return progress.transaction(() async {
      if (await get(uid) == null) return false;
      await (progress.update(progress.personalNotes)..where((x) => x.uid.equals(uid))).write(
        PersonalNotesCompanion(
          itemType: Value(_checkedKind(itemType)),
          title: Value(t),
          reading: Value(_blankToNull(reading)),
          meaningVi: Value(_blankToNull(meaningVi)),
          note: Value(_blankToNull(note)),
          updatedAt: Value(clock.nowMs()),
        ),
      );
      if (inReview != null) await setInReview(uid, inReview);
      return true;
    });
  }

  /// Xoá ghi chú; [deleteCard] = xoá luôn thẻ SRS. Nếu giữ thẻ, thẻ trở thành "mồ côi" và không còn xuất hiện khi ôn
  /// (lịch sử `review_logs` luôn được giữ).
  Future<void> delete(String uid, {required bool deleteCard}) => progress.transaction(() async {
    await (progress.delete(progress.personalNotes)..where((t) => t.uid.equals(uid))).go();
    if (deleteCard) await (progress.delete(progress.srsCards)..where((t) => t.itemUid.equals(uid))).go();
  });

  Future<bool> isInReview(String uid) async => await progress.getSrsCard(uid) != null;

  /// Bật/tắt thẻ ôn tập của ghi chú (bật: không trùng nếu đã có; tắt: xoá thẻ, giữ log).
  Future<void> setInReview(String uid, bool value) async {
    if (value) {
      await _addCard(uid, clock.nowMs());
    } else {
      await (progress.delete(progress.srsCards)..where((t) => t.itemUid.equals(uid))).go();
    }
  }

  Future<void> _addCard(String uid, int now) => progress.addSrsCardIfAbsent(
    SrsCardsCompanion.insert(itemUid: uid, itemType: noteCardType, dueAt: now, createdAt: now),
  );

  static String _checkedTitle(String title) {
    final t = title.trim();
    if (t.isEmpty) throw ArgumentError.value(title, 'title', 'không được để trống');
    return t;
  }

  static String _checkedKind(String kind) {
    if (!noteKinds.contains(kind)) throw ArgumentError.value(kind, 'itemType', 'phải là vocab hoặc grammar');
    return kind;
  }

  static String? _blankToNull(String? s) {
    final t = s?.trim();
    return t == null || t.isEmpty ? null : t;
  }
}
