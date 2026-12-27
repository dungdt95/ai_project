import 'package:sqflite/sqflite.dart';
import '../database/app_database.dart';
import '../models/battle_report.dart';
import '../models/meta_team.dart';
import '../models/tactical_note.dart';

class IntelRepository {
  static const int maxPvpMetaTeams = 8;
  final AppDatabase _appDb;

  IntelRepository({AppDatabase? appDb}) : _appDb = appDb ?? AppDatabase();

  // --- Ghi chú chiến thuật ---
  Future<List<TacticalNote>> getNotes() async {
    final db = await _appDb.database;
    final rows = await db.query(
      'tactical_notes',
      orderBy: 'is_pinned DESC, id DESC',
    );
    return rows.map((r) => TacticalNote.fromJson(r)).toList();
  }

  Future<void> saveNote(TacticalNote note) async {
    final db = await _appDb.database;
    if (note.id != null) {
      await db.update(
        'tactical_notes',
        note.toMap(),
        where: 'id = ?',
        whereArgs: [note.id],
      );
    } else {
      await db.insert('tactical_notes', note.toMap());
    }
  }

  Future<void> deleteNote(int id) async {
    final db = await _appDb.database;
    await db.delete('tactical_notes', where: 'id = ?', whereArgs: [id]);
  }

  // --- Đội Meta Server (≤8 PVP) & NPC ---
  Future<List<MetaTeam>> getMetaTeams({String? category}) async {
    final db = await _appDb.database;
    final rows = await db.query(
      'meta_teams',
      where: category == null ? null : 'category = ?',
      whereArgs: category == null ? null : [category],
      orderBy: 'id ASC',
    );
    return rows.map((r) => MetaTeam.fromJson(r)).toList();
  }

  Future<void> saveMetaTeam(MetaTeam team) async {
    final db = await _appDb.database;
    if (team.category == 'PVP' && team.id == null) {
      final existing = await getMetaTeams(category: 'PVP');
      final isUpdateByName = existing.any((e) => e.name == team.name);
      if (!isUpdateByName && existing.length >= maxPvpMetaTeams) {
        throw const FormatException(
          'Đã đủ tối đa 8 đội Meta PVP. Hãy xóa hoặc thay thế 1 đội cũ trước khi thêm.',
        );
      }
    }
    await db.insert(
      'meta_teams',
      team.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteMetaTeam(int id) async {
    final db = await _appDb.database;
    await db.delete('meta_teams', where: 'id = ?', whereArgs: [id]);
  }

  // --- Nhật ký Chiến báo ---
  Future<List<BattleReport>> getBattleReports() async {
    final db = await _appDb.database;
    final rows = await db.query('battle_reports', orderBy: 'id DESC');
    return rows.map((r) => BattleReport.fromJson(r)).toList();
  }

  Future<void> addBattleReport(BattleReport report) async {
    final db = await _appDb.database;
    await db.insert('battle_reports', report.toMap());
  }

  Future<void> deleteBattleReport(int id) async {
    final db = await _appDb.database;
    await db.delete('battle_reports', where: 'id = ?', whereArgs: [id]);
  }
}
