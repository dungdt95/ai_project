import 'package:drift/drift.dart';

import 'content_tables.dart';

part 'content_database.g.dart';

/// Tên các bảng nội dung (đều có cột `pack_id` và `uid` PK toàn cục).
const contentTablesWithPack = [
  'lessons',
  'vocabs',
  'kanjis',
  'grammars',
  'exams',
  'passages',
  'questions',
  'dict_entries',
];

/// `content.db` — dữ liệu gói, có thể dựng lại từ file `.jpack` (§3.1).
@DriftDatabase(tables: [Packs, Lessons, Vocabs, Kanjis, Grammars, Exams, Passages, Questions, DictEntries])
class ContentDatabase extends _$ContentDatabase {
  ContentDatabase(super.e);

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
        onUpgrade: (m, from, to) async {
          // v1 -> v2 (M10): chỉ thêm cột extras_json (NULL với gói đã cài trước đó, dữ liệu cũ nguyên vẹn).
          if (from < 2) await m.addColumn(grammars, grammars.extrasJson);
        },
      );

  Stream<List<PackRow>> watchPacks() => (select(packs)..orderBy([(t) => OrderingTerm.asc(t.name)])).watch();

  Future<List<PackRow>> allPacks() => (select(packs)..orderBy([(t) => OrderingTerm.asc(t.name)])).get();

  Future<PackRow?> getPack(String packId) =>
      (select(packs)..where((t) => t.packId.equals(packId))).getSingleOrNull();

  /// Danh sách pack_id đang bật — nguồn lọc nội dung cho các màn học (M2+).
  Future<List<String>> enabledPackIds() async {
    final rows = await (select(packs)..where((t) => t.isEnabled.equals(true))).get();
    return [for (final r in rows) r.packId];
  }

  Future<void> setPackEnabled(String packId, bool enabled) =>
      (update(packs)..where((t) => t.packId.equals(packId))).write(PacksCompanion(isEnabled: Value(enabled)));

  /// Xoá MỌI dữ liệu của gói (kể cả dòng `packs`). Gọi trong transaction.
  Future<void> deletePackData(String packId) async {
    for (final t in contentTablesWithPack) {
      await customStatement('DELETE FROM $t WHERE pack_id = ?', [packId]);
    }
    await (delete(packs)..where((t) => t.packId.equals(packId))).go();
  }

  /// Trả về map `uid -> pack_id` của các uid (trong [uids]) đang thuộc gói KHÁC [packId],
  /// xét xuyên mọi loại nội dung (uid duy nhất toàn cục).
  Future<Map<String, String>> uidsOwnedByOtherPacks(String packId, Iterable<String> uids) async {
    final out = <String, String>{};
    final list = uids.toList();
    for (var i = 0; i < list.length; i += 500) {
      final chunk = list.sublist(i, i + 500 > list.length ? list.length : i + 500);
      final marks = List.filled(chunk.length, '?').join(',');
      for (final t in contentTablesWithPack) {
        final rows = await customSelect(
          'SELECT uid, pack_id FROM $t WHERE pack_id <> ? AND uid IN ($marks)',
          variables: [Variable<String>(packId), for (final u in chunk) Variable<String>(u)],
        ).get();
        for (final r in rows) {
          out[r.read<String>('uid')] = r.read<String>('pack_id');
        }
      }
    }
    return out;
  }
}
