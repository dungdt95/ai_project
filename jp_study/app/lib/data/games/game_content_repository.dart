import 'package:drift/drift.dart';

import '../content_db/content_database.dart';
import 'boss.dart';
import 'conj_question.dart';

/// Truy vấn `content.db` riêng cho các trò chơi M9 (Kanji Wall, Ghép 60 s, Chia thể, Boss).
/// Chỉ trả nội dung của gói đang bật (`is_enabled = 1`); widget không gọi Drift trực tiếp (DEV_RULES §2.4).
class GameContentRepository {
  GameContentRepository(this._db);

  final ContentDatabase _db;

  Future<List<String>> _enabledPackIds({String? packId}) async {
    final rows = await (_db.select(_db.packs)..where((t) => t.isEnabled.equals(true))).get();
    return [
      for (final p in rows)
        if (packId == null || p.packId == packId) p.packId,
    ];
  }

  /// Thứ tự bài (`lesson_uid -> order_index`) để sắp Kanji theo bài rồi theo uid.
  Future<Map<String, int>> _lessonOrder(List<String> packIds) async {
    final rows = await (_db.select(_db.lessons)..where((t) => t.packId.isIn(packIds))).get();
    return {for (final l in rows) l.uid: l.orderIndex};
  }

  /// Kanji của gói đang bật (hoặc riêng [packId]), sắp theo bài rồi uid.
  Future<List<KanjiRow>> kanjis({String? packId}) async {
    final ids = await _enabledPackIds(packId: packId);
    if (ids.isEmpty) return const [];
    final order = await _lessonOrder(ids);
    final rows = await (_db.select(_db.kanjis)..where((t) => t.packId.isIn(ids))).get();
    int key(KanjiRow r) => order[r.lessonUid] ?? 1 << 30;
    return rows..sort((a, b) {
      final o = key(a).compareTo(key(b));
      return o != 0 ? o : a.uid.compareTo(b.uid);
    });
  }

  /// Các bài của mọi gói đang bật kèm uid mục (từ vựng + Kanji + ngữ pháp), theo `packId`.
  Future<Map<String, List<BossLesson>>> lessonsByPack({String? packId}) async {
    final ids = await _enabledPackIds(packId: packId);
    if (ids.isEmpty) return const {};
    final lessons = await (_db.select(_db.lessons)..where((t) => t.packId.isIn(ids))).get();
    final items = <String, Set<String>>{}; // lesson_uid -> uid mục
    void collect(Iterable<(String?, String)> rows) {
      for (final (lesson, uid) in rows) {
        if (lesson != null) (items[lesson] ??= {}).add(uid);
      }
    }

    collect([
      for (final r in await (_db.select(_db.vocabs)..where((t) => t.packId.isIn(ids))).get()) (r.lessonUid, r.uid),
    ]);
    collect([
      for (final r in await (_db.select(_db.kanjis)..where((t) => t.packId.isIn(ids))).get()) (r.lessonUid, r.uid),
    ]);
    collect([
      for (final r in await (_db.select(_db.grammars)..where((t) => t.packId.isIn(ids))).get()) (r.lessonUid, r.uid),
    ]);
    final out = <String, List<BossLesson>>{for (final id in ids) id: []};
    for (final l in lessons) {
      out[l.packId]?.add(
        BossLesson(uid: l.uid, title: l.title, orderIndex: l.orderIndex, itemUids: items[l.uid] ?? const {}),
      );
    }
    return out;
  }

  /// Từ vựng đủ điều kiện chia thể (động từ/tính từ nhận diện được từ `pos`) của gói đang bật.
  Future<List<ConjWord>> conjWords({String? packId}) async {
    final ids = await _enabledPackIds(packId: packId);
    if (ids.isEmpty) return const [];
    final rows =
        await (_db.select(_db.vocabs)
              ..where((t) => t.packId.isIn(ids) & t.pos.isNotNull())
              ..orderBy([(t) => OrderingTerm.asc(t.uid)]))
            .get();
    return [for (final r in rows) ?ConjWord.tryCreate(vocabUid: r.uid, word: r.word, meaning: r.meaningVi, pos: r.pos)];
  }
}
