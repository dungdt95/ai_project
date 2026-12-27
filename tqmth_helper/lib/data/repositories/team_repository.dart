import 'package:sqflite/sqflite.dart';
import '../database/app_database.dart';
import '../models/team_lineup.dart';

class TeamRepository {
  final AppDatabase _appDb;

  TeamRepository({AppDatabase? appDb}) : _appDb = appDb ?? AppDatabase();

  Future<List<TeamLineup>> getAllTeams() async {
    final db = await _appDb.database;
    final rows = await db.query('teams', orderBy: 'slot_index ASC, id ASC');
    return rows.map((r) => TeamLineup.fromJson(r)).toList();
  }

  Future<void> saveTeam(TeamLineup team) async {
    final db = await _appDb.database;
    if (team.id != null) {
      await db.update(
        'teams',
        team.toMap(),
        where: 'id = ?',
        whereArgs: [team.id],
      );
    } else {
      await db.insert(
        'teams',
        team.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }

  Future<void> toggleLock(int id, bool isLocked) async {
    final db = await _appDb.database;
    await db.update(
      'teams',
      {'is_locked': isLocked ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> replaceAllTeams(List<TeamLineup> teams) async {
    final db = await _appDb.database;
    await db.transaction((txn) async {
      await txn.delete('teams');
      for (var i = 0; i < teams.length; i++) {
        final t = teams[i].copyWith(id: null, slotIndex: i + 1);
        await txn.insert('teams', t.toMap());
      }
    });
  }
}
