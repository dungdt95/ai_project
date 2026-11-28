import 'package:drift/drift.dart';

import 'progress_tables.dart';

part 'progress_database.g.dart';

/// `progress.db` — dữ liệu cá nhân của người dùng (§3.2).
///
/// Migration CHỈ cộng dồn (thêm bảng/cột); không drop cột/bảng chứa dữ liệu người dùng.
/// Khi tăng [schemaVersion] phải viết nhánh `onUpgrade` tương ứng và test migration.
@DriftDatabase(
  tables: [
    SrsCards,
    ReviewLogs,
    ExamSessions,
    ExamAttempts,
    MistakeBank,
    PersonalNotes,
    AppSettings,
    StreakFreezeDays,
    ActivityRecords,
    Achievements,
    ChatSessions,
    ChatMessages,
  ],
)
class ProgressDatabase extends _$ProgressDatabase {
  ProgressDatabase(super.e);

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      // v1 -> v2 (M6): chỉ thêm 3 bảng mới, không đụng bảng cũ.
      if (from < 2) {
        await m.createTable(streakFreezeDays);
        await m.createTable(activityRecords);
        await m.createIndex(idxActivityKindScope);
        await m.createTable(achievements);
      }
      // v2 -> v3 (M12): chỉ thêm 2 bảng chat, không đụng bảng cũ.
      if (from < 3) {
        await m.createTable(chatSessions);
        await m.createTable(chatMessages);
        await m.createIndex(idxChatMessagesSession);
      }
    },
  );

  Future<String?> getSetting(String key) async {
    final row = await (select(appSettings)..where((t) => t.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<Map<String, String>> allSettings() async {
    final rows = await select(appSettings).get();
    return {for (final r in rows) r.key: r.value};
  }

  Future<void> setSetting(String key, String value) =>
      into(appSettings).insertOnConflictUpdate(AppSettingsCompanion.insert(key: key, value: value));

  Future<void> deleteSetting(String key) => (delete(appSettings)..where((t) => t.key.equals(key))).go();

  Stream<String?> watchSetting(String key) =>
      (select(appSettings)..where((t) => t.key.equals(key))).watchSingleOrNull().map((r) => r?.value);

  Future<SrsCardRow?> getSrsCard(String itemUid) =>
      (select(srsCards)..where((t) => t.itemUid.equals(itemUid))).getSingleOrNull();

  /// Thêm thẻ nếu chưa có (không trùng khi thêm 2 lần). Trả `true` nếu thêm mới.
  Future<bool> addSrsCardIfAbsent(SrsCardsCompanion card) => transaction(() async {
    if (await getSrsCard(card.itemUid.value) != null) return false;
    await into(srsCards).insert(card);
    return true;
  });

  /// `item_uid` của mọi thẻ SRS, phát lại mỗi khi bảng đổi.
  Stream<Set<String>> watchSrsItemUids() {
    final q = selectOnly(srsCards)..addColumns([srsCards.itemUid]);
    return q.watch().map((rows) => {for (final r in rows) r.read(srsCards.itemUid)!});
  }

  Future<int> countSrsCards() async => (await select(srsCards).get()).length;
}
